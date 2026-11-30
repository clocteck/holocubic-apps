/* H.264 in ordinary (non-fragmented) MP4. Unsupported layouts use the video-element path. */
(function(global){
  "use strict";
  async function movieBox(file){
    for(var offset = 0; offset + 8 <= file.size;){
      var head = new DataView(await file.slice(offset, offset + 16).arrayBuffer());
      var size = head.getUint32(0), type = head.getUint32(4);
      var headerSize = size === 1 ? 16 : 8;
      if(size === 1) size = Number(head.getBigUint64(8));
      if(size === 0) size = file.size - offset;
      if(!Number.isSafeInteger(size) || size < headerSize || size > file.size - offset) return null;
      if(type === 0x6d6f6f76) return file.slice(offset, offset + size).arrayBuffer();
      offset += size;
    }
    return null;
  }

  global.cubicDecodeAvc = async function(file, job){
    var buffer = await movieBox(file);
    if(!buffer) return null;
    var mp4 = global.MP4Box.createFile();
    buffer.fileStart = 0;
    mp4.appendBuffer(buffer);
    if(!mp4.moov || mp4.moov.mvex) return null;
    var tracks = mp4.moov.traks.filter(function(trak){ return trak.mdia.hdlr.handler === "vide"; });
    if(tracks.length !== 1) return null;
    var track = tracks[0];
    var entries = track.mdia.minf.stbl.stsd.entries;
    var edits = track.edts && track.edts.elst && track.edts.elst.entries || [];
    var matrix = track.tkhd.matrix;
    if(entries.length !== 1 || !entries[0].avcC || edits.length > 1 ||
       (edits.length && (edits[0].media_rate_integer !== 1 || edits[0].media_rate_fraction || edits[0].media_time < 0)) ||
       matrix[0] !== 65536 || matrix[4] !== 65536 || matrix[1] || matrix[3] ||
       entries[0].clap || (entries[0].pasp && entries[0].pasp.hSpacing !== entries[0].pasp.vSpacing)) return null;
    var box = entries[0].avcC;
    var config = { codec: entries[0].getCodec(), description: buffer.slice(box.start + box.hdr_size, box.start + box.size) };
    if(!(await global.VideoDecoder.isConfigSupported(config)).supported) return null;
    var samples = track.samples;
    if(!samples || !samples.length) return null;
    var timescale = track.mdia.mdhd.timescale;
    var origin = edits.length ? edits[0].media_time : 0;
    var period = 1000000 / job.fps;
    var frames = new Array(job.total), next = 0, bytes = 0, finished = 0;
    var pending = new Set(), previous = null, failure = null;
    // A source frame covers [PTS, next PTS). Encode it once when that interval
    // contains output timestamps. Multiple output timestamps can reuse the JPEG.
    function takeUntil(until){
      var first = next;
      while(next < frames.length && Math.round(next * period) < until) next++;
      if(next === first) return;
      var end = next;
      var jpeg = job.encode(previous).then(function(blob){
        for(var i = first; i < end; i++) frames[i] = blob;
        finished += end - first;
        bytes += (end - first) * blob.size;
        job.progress(finished, bytes);
      }).catch(function(e){ failure = e; });
      pending.add(jpeg);
      jpeg.then(function(){ pending.delete(jpeg); });
    }
    var decoder = new global.VideoDecoder({
      output: function(frame){
        try{
          if(previous) takeUntil(frame.timestamp);
        }catch(e){ failure = e; }
        if(previous) previous.close();
        previous = frame;
      },
      error: function(e){ failure = e; }
    });
    var windowStart = -1, windowData = new Uint8Array(0);
    try{
      decoder.configure(config);
      for(var i = 0; i < samples.length; i++){
        job.check();
        var sample = samples[i];
        if(sample.offset < windowStart || sample.offset + sample.size > windowStart + windowData.length){
          windowStart = sample.offset;
          windowData = new Uint8Array(await file.slice(windowStart, windowStart + Math.max(1024 * 1024, sample.size)).arrayBuffer());
        }
        var pos = sample.offset - windowStart;
        if(pos + sample.size > windowData.length) throw new Error("Incomplete MP4 sample");
        decoder.decode(new EncodedVideoChunk({
          type: sample.is_sync ? "key" : "delta",
          timestamp: Math.round((sample.cts - origin) * 1000000 / timescale),
          data: windowData.subarray(pos, pos + sample.size)
        }));
        while(!failure && (decoder.decodeQueueSize > 12 || pending.size >= 6)){
          job.check();
          if(pending.size) await Promise.race(pending);
          else await new Promise(function(resolve){ setTimeout(resolve, 0); });
        }
        if(failure) throw failure;
      }
      await decoder.flush();
      if(!previous) throw new Error("Video decoder returned no frames");
      takeUntil(Infinity);
      await Promise.all(pending);
      if(failure) throw failure;
      return { frames: frames, jpegBytes: bytes };
    }finally{
      if(decoder.state !== "closed") decoder.close();
      if(previous) previous.close();
      await Promise.allSettled(pending);
    }
  };
})(window);
