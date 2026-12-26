local M={}
function M.new(audio,net,now,policy)
  local P={generation=0,status='idle',error='',paused=false,alive=true,bytes=0,metrics={},log_audio=false}
  local function disconnect()
    P.generation=P.generation+1;net.cancel();P.pending=nil;P.connection=nil
  end
  local function halt()
    disconnect();P.paused=false
    return audio.close()
  end
  function P.stop()
    P.resume_attempt=0;P.outage=nil;P.refreshed=false;P.expected=nil;P.bytes=0
    P.retry_at=nil;P.urls=nil;P.status='idle';P.error='';P.error_kind=nil
    P.metrics={phase='idle'};P.starting=nil;P.retried=false;P.audible=false;P.position=0
    return halt()
  end
  local function fail(msg,retryable,kind)
    -- A network loss after playback began must not destroy the ring or the
    -- MP3 decoder. Only committed bytes count towards the next Range request.
    if P.audible and P.bytes>0 and (retryable or kind=='cdn_auth')then
      if P.expected and P.bytes==P.expected then disconnect();audio.eos();return end
      P.outage=P.outage or now()
      if kind=='cdn_auth'and not P.refreshed and P.refresh_url then
        disconnect();P.refreshed=true
        local generation=P.generation
        P.refresh_url(function(item,why)
          if generation~=P.generation or not P.outage then return end
          if not item then fail(why or '暂时无法播放，Home 重试',false,'refresh');return end
          P.urls=item.urls or {item.url};P.metrics.node=0;P.retry_at=now()
        end)
        return
      end
      local delay=retryable and policy.retry_delay[P.resume_attempt+1]
      if delay then
        disconnect();P.resume_attempt=P.resume_attempt+1
        P.retry_at=now()+delay;P.metrics.phase='reconnecting'
        print(string.format('[QQ-Load] resume=%d offset=%d retry_ms=%d reason=%s',
          P.resume_attempt,P.bytes,delay,kind))
        return
      end
      msg='暂时无法继续，Home 重试'
    end
    P.outage=nil
    local delay=retryable and not P.audible and P.urls and policy.retry_delay[P.attempt]
    P.retry_at=nil;halt();P.error_kind=kind or 'network';P.metrics.phase='error'
    if delay then
      P.retried=true;P.status='buffering';P.retry_at=now()+delay;P.metrics.phase='retrying'
      print(string.format('[QQ-Load] stream attempt=%d retry_ms=%d reason=%s',P.attempt,delay,P.error_kind))
    else
      P.status='error';P.error=retryable and not P.audible and '暂时无法播放，Home 重试' or msg
      if kind~='cdn_auth'then P.starting=nil end
    end
  end
  local function feed(data)
    if not audio.feed(data)then fail('音频缓冲写入失败',false,'decoder');return false end
    if P.outage then
      print(string.format('[QQ-Load] resumed offset=%d wait_ms=%d',P.bytes,now()-P.outage))
      P.outage=nil;P.refreshed=false;P.resume_attempt=0
      P.metrics.resumes=(P.metrics.resumes or 0)+1;P.metrics.phase='playing'
    end
    P.bytes=P.bytes+#data
    return true
  end
  local function start_attempt()
    P.retry_at=nil
    local offset=P.outage and P.bytes or 0
    local headers={['Accept-Encoding']='identity',['User-Agent']='CubicMusic/1.0.6'}
    if offset>0 then
      headers.Range='bytes='..offset..'-'
      P.metrics.node=P.metrics.node%#P.urls+1
      P.first_byte_ms=8000
    else
      local ok,err=halt()
      if not ok then P.status='error';P.error=err;P.starting=nil;return end
      ok,err=audio.open('mp3')
      if not ok then fail(err or '解码器启动失败',false,'decoder');return end
      P.attempt=P.attempt+1;P.power_second=0;P.bytes=0;P.expected=nil;P.position=0;P.status='buffering';P.error=''
      P.first_byte_ms=policy.first_byte_ms(P.attempt)
      P.metrics={attempts=P.attempt,node=(P.attempt-1)%#P.urls+1,phase='queued'}
    end
    local generation=P.generation;local submitted=now()
    local c=net.create(P.urls[P.metrics.node],{async=true,timeout=math.max(8000,P.first_byte_ms+2000),
      queue_timeout=P.first_byte_ms,bufsz=6144,max_redirects=4,headers=headers})
    P.connection=c;P.last_data=nil;P.attempt_started=nil;P.first_data=nil
    local status=0
    local function active()return P.alive and generation==P.generation end
    c:on('start',function()
      if not active()then return end
      P.attempt_started=now();P.last_data=now();P.metrics.queue_ms=now()-submitted
      if offset==0 then P.metrics.phase='connecting'end
    end)
    c:on('headers',function(code,h)
      if not active()then c:close();return end
      status=code;P.metrics.http=code;P.metrics.headers_ms=now()-(P.attempt_started or submitted)
      if code~=(offset>0 and 206 or 200)then
        local transient=code==408 or code==429 or code>=500 or (offset>0 and code==200)
        fail('音频 HTTP '..tostring(code),transient,(code==401 or code==403)and 'cdn_auth'or 'http')
        return
      end
      local length,range
      for k,v in pairs(h or {})do
        local key=tostring(k):lower()
        if key=='content-length'then length=tonumber(v)
        elseif key=='content-range'then range=tostring(v):lower()
        elseif key=='content-type'and tostring(v):find('text/')then fail('收到非音频内容',false,'format');return end
      end
      if offset>0 then
        local first,last,total=(range or ''):match('^bytes%s+(%d+)%-(%d+)/(%d+)$')
        first,last,total=tonumber(first),tonumber(last),tonumber(total)
        if first~=offset or last<offset or last~=total-1 or (length and length~=total-offset)
           or (P.expected and total~=P.expected)then
          fail('续传位置不匹配',true,'range');return
        end
        P.expected=total
      else P.expected=length end
    end)
    c:on('data',function(code,data)
      if not active()then c:close();return end
      if code~=status or status==0 or type(data)~='string'or #data==0 then return end
      if P.expected and P.bytes+#data>P.expected then fail('音频长度不匹配',true,'range');return end
      if not P.first_data then
        P.first_data=now()
        if offset==0 then P.metrics.first_byte_ms=now()-(P.attempt_started or submitted);P.metrics.phase='buffering'end
      end
      P.last_data=now()
      local state=audio.state()
      if (state.written_bytes or 0)>0 then P.audible=true end
      if state.buffer_free<#data then P.pending=data;return http.DELAYACK end
      feed(data)
    end)
    c:on('error',function()if active()then fail('音频连接失败，请重试',true,'network')end end)
    c:on('complete',function(code)
      if not active()then return end
      P.connection=nil
      if (code and code<0)or status==0 or P.bytes==offset or (P.expected and P.bytes~=P.expected)then
        fail('音频下载中断，请重试',true,'network');return
      end
      audio.eos()
    end)
    c:request()
  end
  function P.play(source)
    local started,retried=P.starting or now(),P.starting and P.retried
    P.stop();P.starting=started;P.retried=retried;P.urls={}
    local candidates=type(source)=='table'and (source.urls or {source.url})or {source}
    for _,url in ipairs(candidates)do
      if type(url)=='string'and url:match('^https?://')and #P.urls<3 then P.urls[#P.urls+1]=url end
    end
    if #P.urls==0 then fail('无效音频地址',false,'format');return end
    P.attempt=0;P.audible=false;P.began=now();P.metrics={phase='queued',attempts=0}
    start_attempt()
  end
  function P.pause()
    if P.status=='idle'or P.status=='error'or P.status=='ended'then return end
    P.paused=not P.paused
    if P.paused then P.paused_at=now()
    else
      local elapsed=now()-(P.paused_at or now())
      if P.starting then P.starting=P.starting+elapsed end
      if P.outage then P.outage=P.outage+elapsed end
      if P.attempt_started then P.attempt_started=P.attempt_started+elapsed end
      if P.last_data then P.last_data=now()end
      P.paused_at=nil
    end
    audio.pause(P.paused)
  end
  function P.poll(address_retried)
    if not P.alive then return end
    local st=audio.state();P.stats=st
    if P.starting and address_retried then P.retried=true end
    if P.starting and not P.paused and now()-P.starting>=policy.startup_ms and
        (P.status=='idle' or P.retry_at or (st.written_bytes or 0)==0)then
      local elapsed=now()-P.starting
      local stage=P.status=='idle' and 'address' or P.metrics.phase
      P.metrics.timeout_stage=stage
      print(string.format('[QQ-Load] timeout stage=%s elapsed_ms=%d',stage,elapsed))
      fail('暂时无法播放，Home 重试',false,'startup_timeout')
      P.metrics.startup_ms=elapsed
      return
    end
    if P.outage and not P.paused and now()-P.outage>=policy.startup_ms then
      fail('暂时无法继续，Home 重试',false,'resume_timeout');return
    end
    net.poll()
    if P.retry_at then
      if not P.paused and now()>=P.retry_at then start_attempt()end
      if not P.audible then return end
    end
    if P.pending and st.buffer_free>=#P.pending then
      if not feed(P.pending)then return end
      P.pending=nil;P.last_data=now();if P.connection then P.connection:ack()end
    end
    if P.status=='idle'or P.status=='error'then return end
    if P.log_audio and (st.power_seconds or 0)>(P.power_second or 0) then
      P.power_second=st.power_seconds
      print(string.format('[QQ-Audio] HT517 est_1s=%dmW p95_10ms=%dmW max_10ms=%dmW max_100ms=%dmW peak_in=%d%%FS peak_out=%d.%d%%FS bass_cut=%d%% mid_cut=%d%% clip_total=%d beats_total=%d',
        st.est_mw,st.est_p95_mw,st.est_max10_mw,st.est_max100_mw,st.in_peak_pct,
        st.out_peak_permille//10,st.out_peak_permille%10,
        (1005-st.bass_min_permille)//10,(1005-st.mid_min_permille)//10,st.clipped_samples,st.transients))
    end
    if st.error~=0 then fail('解码/音频错误 '..tostring(st.error),false,'decoder');return end
    if (st.written_bytes or 0)>0 and not P.metrics.first_pcm_ms then
      P.audible=true;P.metrics.first_pcm_ms=now()-(P.began or now());P.metrics.phase='playing'
      if P.starting then
        P.metrics.startup_ms=now()-P.starting;P.starting=nil
        print(string.format('[QQ-Load] first_pcm_ms=%d stream_attempt=%d retried=%d',
          P.metrics.startup_ms,P.attempt,P.retried and 1 or 0))
      end
    end
    local c=P.connection
    if c and not P.paused and not P.pending then
      if not c.started_at and now()-(c.submitted_at or P.began or now())>=P.first_byte_ms then fail('音频排队超时',true,'queue');return end
      local started=P.attempt_started or c.started_at
      if started and not P.first_data and now()-started>=P.first_byte_ms then fail('音频首包超时',true,'first_byte');return end
      if P.last_data and now()-P.last_data>10000 then
        -- Let a slow sender recover while more than ten seconds remain.
        local reserve=(st.buffer_bytes or 0)/math.max(1,(st.bitrate or 128)*125)
        if not P.audible or reserve<=10 or now()-P.last_data>=18000 then
          fail('音频传输超时',true,'network');return
        end
      end
    end
    if st.status==4 then P.status='ended'
    elseif P.paused then P.status='paused'
    elseif st.status==2 then P.status='playing'
    else P.status='buffering'end
    P.position=st.source_rate>0 and st.written_bytes/(st.source_rate*2)or 0
  end
  function P.close()P.stop();P.alive=false end
  return P
end
return M
