"""Repack the upstream Cyber Aquarium 1.3.29 ZIP without resizing or resampling.

Source: https://github.com/youxia173/youxia173-holocubic-apps/tree/34e0fb354a2b250ec0ce194c9904d0775d0f7698/cyber-aquarium
Usage: python build_neon_pack.py upstream.zip neon.pack
The byte ranges printed here are used by neon.lua and web.lua.
"""
from pathlib import Path
import zipfile,struct,re,zlib,sys
def compact(src,out):
    prefix='CyberAquarium/neon/'
    def check(name):
        data=src.read(prefix+name+'.pack')
        size=int.from_bytes(data[:4],'little')
        offsets=[v for v, in struct.iter_unpack('<I',data[:size])]
        assert offsets[-1]==len(data)
        return [zlib.decompress(data[a:b]) for a,b in zip(offsets,offsets[1:])]
    poses=check('sprites')
    entries=re.findall(rb'\["(.*?)"\]\s*=\s*\{(\d+),(\d+),(\d+)\}',src.read(prefix+'sprite-index.lua'))
    assert len(entries)==len(poses)==226
    assert len(src.namelist())==446
    def read(name): return src.read('CyberAquarium/'+name)
    for key,i,w,h in entries:
        raw=poses[int(i)-1]
        if not key.startswith((b'snail',b'crab',b'starfish')):
            assert len(raw)==2*int(w)*int(h)
    data=bytearray()
    def add(blob):
        start=len(data)
        data.extend(blob)
        return start,len(blob)
    for name in ('patrick','spongebob'):
        frames=check(name)
        assert len(frames)==396 and all(f for i,f in enumerate(frames) if i%198<193)
    # Keep the original per-frame streams, so each pose still takes one SD seek.
    # Reconstruct floor sprites from lossless row runs. Zero is the device's transparent key.
    streams=[]
    for key,i,w,h in entries:
        raw=poses[int(i)-1]
        if key.startswith((b'snail',b'crab',b'starfish')):
            width,height=int(w),int(h)
            img=bytearray(width*height*2)
            pos=0
            while pos<len(raw):
                x,y,length=raw[pos:pos+3]
                pos+=3
                assert x+length<=width and y<height and length>0
                colors=raw[pos:pos+2*length]
                assert all(struct.unpack('<%dH'%length,colors))
                start=2*(y*width+x)
                img[start:start+len(colors)]=colors
                pos+=len(colors)
            assert pos==len(raw)
            raw=bytes(img)
        assert int(i)==len(streams)+1
        streams.append(zlib.compress(raw,9))
    offsets=[4*(len(streams)+1)]
    for blob in streams:offsets.append(offsets[-1]+len(blob))
    sprites=struct.pack('<%dI'%len(offsets),*offsets)+b''.join(streams)
    locations={'sprites':add(sprites)}
    for k in ('patrick','spongebob'):locations[k]=add(read('neon/'+k+'.pack'))
    bmp=read('neon/glass.bmp')
    assert struct.unpack_from('<ii',bmp,18)==(320,240) and len(bmp)==153666
    pixels=b''.join(bmp[66+i*640:66+(i+1)*640] for i in reversed(range(240)))
    # Only the frame and sand bed have non-black pixels.
    spans=[(0,3,320,2),(0,5,7,205),(313,5,7,205),(0,210,320,30)]
    check_pixels=bytearray(len(pixels))
    strips=bytearray()
    for x,y,w,h in spans:
        for row in range(y,y+h):
            i=(row*320+x)*2
            check_pixels[i:i+2*w]=pixels[i:i+2*w]
            strips.extend(pixels[i:i+2*w])
    assert check_pixels==pixels
    glass=add(zlib.compress(strips,9))
    assert zlib.decompress(data[glass[0]:])==strips
    pages={k:add(read('neon/'+k+'.png')) for k in ('choices','plants','buddies','reef-life')}
    for name,(start,length) in {**locations,'glass':glass,**pages}.items():
        print(name,start,length)
    Path(out).write_bytes(data)


if __name__=='__main__':
    with zipfile.ZipFile(sys.argv[1]) as src:
        compact(src,sys.argv[2])
