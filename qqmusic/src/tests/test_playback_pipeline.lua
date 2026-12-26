local clock=0
local function now()return clock end
local function network()
  local n={requests={}}
  function n.cancel()end
  function n.poll()end
  function n.create(url,options)
    local c={callbacks={},options=options}
    function c:on(k,v)self.callbacks[k]=v end
    function c:request()self.submitted_at=clock;n.requests[#n.requests+1]=self;n.last=self end
    function c:close()self.closed=true end
    function c:ack()end
    return c
  end
  return n
end
local Playback=dofile(ROOT..'/package/playback.lua')
local View=dofile(ROOT..'/package/ui_view.lua')
local Provider=dofile(ROOT..'/package/provider.lua')
local doc={}
local json={encode=function()return '{}'end,decode=function()return doc end}
local store={load=function()return nil end}
local native={eapi=function()return 'test'end,weapi=function()return 'test'end}
local bgnet,urlnet=network(),network()
local bg=Provider.new(native,bgnet,json,store,now)
local urgent=bg.fork(urlnet)
local function get(p,done)
  if Provider.song then p.url({id='one',mid='one',media_mid='one'},done)else p.url(1,done)end
end
local reply,reason
get(urgent,function(item,e)reply=item;reason=e end)
bg.cancel()
local c=urlnet.last
clock=9000;c.started_at=clock;c.callbacks.start()
clock=15000;urgent.poll();assert(urgent.busy,'queue wait must not consume network budget')
c.callbacks.headers(200,{})
doc=Provider.song and {code=0,req_0={code=0,data={midurlinfo={{purl='M500one.mp3?vkey=fake'}},
  sip={'https://a.stream.qqmusic.qq.com/','https://b.stream.qqmusic.qq.com/','https://evil.example/'}}}}
  or {code=200,data={{url='https://example.test/one.mp3',type='mp3'}}}
c.callbacks.data(200,'{}');c.callbacks.complete()
assert(reply and not reason,'browse cancel must not invalidate URL channel')
if Provider.song then assert(#reply.urls==2)end
get(urgent,function(item,e)reply=item;reason=e end)
clock=clock+10001;urgent.poll();assert(not urgent.busy and reason,'queue timeout must be bounded')
get(urgent,function(item,e)reply=item;reason=e end)
c=urlnet.last;c.started_at=clock;c.callbacks.start()
clock=clock+10001;urgent.poll();assert(not urgent.busy and urgent.diagnostics.retryable,'first-byte timeout')

local p={diagnostics={retryable=false},cancel=function()end,poll=function()end}
local calls={}
local R=dofile(ROOT..'/package/url_cache.lua').new(p,now,function(song,done)calls[#calls+1]={song=song,done=done}end,Playback)
local got
R.get({id=1},function(v)got=v end)
calls[#calls].done({url='https://private.example/one?secret=never-log',expi=20})
assert(got and not R.busy)
local count=#calls
R.get({id=1},function(v)got=v end);assert(#calls==count and R.hits==1)
clock=clock+16000;R.get({id=1},function(v)got=v end);assert(#calls==count+1)
local stale=calls[#calls]
R.get({id=2},function(v)got=v end);stale.done({url='https://stale.example/'})
assert(R.busy,'stale result overwrote a newer request')
p.diagnostics.retryable=true;calls[#calls].done(nil,'network')
clock=clock+500;R.poll();assert(#calls==count+3)
calls[#calls].done({url='https://private.example/two'})
assert(not R.busy and got.url:find('/two'))
R.get({id=3},function(v)got=v end);p.diagnostics.retryable=false;calls[#calls].done(nil,'permission')
count=#calls;clock=clock+2000;R.poll();assert(#calls==count and not R.busy and not got)
for id=4,8 do R.get({id=id},function()end);calls[#calls].done({url='https://private.example/'..id})end
assert(R.state().entries==3 and #R.order==3)
local function safe(v)for _,x in pairs(v)do if type(x)=='table'then safe(x)elseif type(x)=='string'then assert(not x:find('https?://'))end end end
safe(R.state());R.clear();assert(R.state().entries==0)

-- Two fast retries, followed by three slower retries.
p.diagnostics.retryable=true
local failures=0;count=#calls
R.get({id=99},function(item,e)assert(not item and e);failures=failures+1 end)
for i,delay in ipairs({500,800,2000,5000,10000})do
  calls[#calls].done(nil,'network')
  clock=clock+delay-1;R.poll();assert(#calls==count+i and failures==0)
  clock=clock+1;R.poll();assert(#calls==count+i+1)
end
calls[#calls].done(nil,'network')
clock=clock+1000;R.poll();assert(failures==1 and #calls==count+6 and not R.busy)

local net=network()
http={DELAYACK=99}
local state={error=0,status=1,source_rate=44100,written_bytes=0,buffer_free=100000}
local audio={close=function()return true end,open=function()state.written_bytes=0;return true end,
  state=function()return state end,feed=function(s)return #s end,eos=function()end,pause=function()end}
local P=dofile(ROOT..'/package/player.lua').new(audio,net,now,Playback)
P.play('https://example.invalid/test')
for i,delay in ipairs({500,800,2000,5000,10000})do
  net.last.callbacks.error()
  assert(P.error=="" and View.startup(P):find("正在重连"))
  clock=clock+delay-1;P.poll();assert(P.attempt==i and P.retry_at)
  clock=clock+1;P.poll();assert(P.attempt==i+1 and not P.retry_at)
end
net.last.callbacks.error()
clock=clock+1000;P.poll();assert(P.status=='error'and #net.requests==6 and not P.retry_at)
P.play({urls={'https://first.example/','https://second.example/'}})
c=net.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(503,{})
assert(P.retry_at and P.status=='buffering')
clock=clock+500;P.poll();assert(P.attempt==2 and P.metrics.node==2)
c=net.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(200,{})
c.callbacks.data(200,'frame');state.written_bytes=100;state.status=2;P.poll()
assert(P.audible and P.metrics.first_pcm_ms)
-- Reproduce a 10 s stall with 231926 bytes left at 128 kbit/s.
local open_before,close_before=audio.open,audio.close
local writes,ends='',0
audio.open=function()error('resume reopened the decoder')end
audio.close=function()error('resume closed the decoder')end
audio.feed=function(data)writes=writes..data;return #data end
audio.eos=function()ends=ends+1 end
state.bitrate=128;state.buffer_bytes=231926;clock=clock+10001;P.poll()
assert(P.status=='playing' and P.connection==c and not P.outage)
state.buffer_bytes=153600;clock=clock+4800;P.poll()
assert(P.status=='playing' and P.outage and P.retry_at and P.bytes==5)
c.callbacks.data(200,'late');assert(writes=='')
local function resume(delay)
  clock=clock+delay;P.poll()
  local r=net.last;r.started_at=clock;r.callbacks.start()
  assert(r.options.headers.Range=='bytes='..P.bytes..'-')
  return r
end
-- Do not append bytes from a server ignoring Range or sending a wrong offset.
c=resume(500);c.callbacks.headers(200,{});c.callbacks.data(200,'frame')
c=resume(800);c.callbacks.headers(206,{['Content-Range']='bytes 6-11/12'});c.callbacks.data(206,'wrong')
assert(writes=='' and P.bytes==5)
local refreshes=0
P.refresh_url=function(done)refreshes=refreshes+1;done({urls={'https://fresh.example/'}})end
c=resume(2000);c.callbacks.headers(403,{});assert(refreshes==1)
c=resume(0);c.callbacks.headers(206,{['content-range']='bytes 5-11/12',['content-length']='7'})
state.buffer_free=0;assert(c.callbacks.data(206,'abc')==http.DELAYACK and P.bytes==5)
state.buffer_free=1000;P.poll();assert(writes=='abc' and P.bytes==8 and not P.outage)
c.callbacks.complete(-1);assert(P.retry_at and P.outage)
c=resume(500);c.callbacks.headers(206,{['Content-Range']='bytes 8-12/13'})
assert(P.retry_at,'file length changed')
c=resume(800);c.callbacks.headers(206,{['Content-Range']='bytes 8-11/12'})
c.callbacks.data(206,'defg');c.callbacks.complete(206)
assert(writes=='abcdefg' and P.bytes==12 and ends==1 and P.metrics.resumes==2)
audio.open=open_before;audio.close=close_before
-- Switching while reconnecting must cancel retry and ignore stale callbacks.
P.play('https://one.example/')
c=net.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(200,{})
c.callbacks.data(200,'data');state.written_bytes=100;P.poll();c.callbacks.error()
assert(P.outage and P.retry_at);P.stop();clock=clock+1000;P.poll()
assert(P.status=='idle' and net.last==c and not P.retry_at)
P.refresh_url=nil;state.buffer_bytes=0
P.play('https://one.example/')
c=net.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(403,{})
assert(P.status=='error'and P.error_kind=='cdn_auth'and not P.retry_at)
P.play('https://one.example/')
clock=clock+3900;P.poll();assert(not P.retry_at and P.status~='error','queue time became first-byte timeout')
c=net.last;c.started_at=clock;c.callbacks.start()
clock=clock+4000;P.poll();assert(P.retry_at,'missing first byte must retry finitely')
P.stop();clock=clock+1000;P.poll();assert(P.status=='idle')

-- A manual skip promotes an in-flight prefetch; the earlier response still wins.
R.clear();p.diagnostics.retryable=false;got=nil
local before=#calls
R.prefetch({id=20},{dt=180000},144);assert(#calls==before)
R.prefetch({id=20},{dt=180000},145);assert(#calls==before+1)
R.get({id=20},function(item)got=item end)
assert(#calls==before+1 and R.foreground)
calls[#calls].done({url='https://example.invalid/test'})
assert(got and not R.busy)

-- Short song: the current URL is valid now but expires before the repeat.
before=#calls
clock=clock+30000
R.prefetch({id=20},{dt=60000},30);assert(#calls==before+1)
calls[#calls].done({url='https://example.invalid/fresh',expi=60})
R.prefetch({id=20},{dt=60000},31);assert(#calls==before+1)
clock=clock+30000
R.get({id=20},function(item)got=item end)
assert(got.url:find('/fresh') and #calls==before+1)
-- Slow trickles do not bypass the first-PCM deadline, including URL lookup.
state.status=1;P.starting=clock;clock=clock+7500
P.play('https://example.invalid/test')
c=net.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(200,{})
for i=1,4 do clock=clock+1000;c.callbacks.data(200,'x');P.poll();assert(P.status=='buffering')end
clock=clock+500;P.poll();assert(P.status=='buffering')
clock=clock+48000;P.poll()
assert(P.error_kind=='startup_timeout' and P.metrics.startup_ms==60000 and not P.retry_at)
P.stop();P.starting=clock;clock=clock+60000;P.poll()
assert(P.error_kind=='startup_timeout' and P.status=='error')
P.play('https://example.invalid/paused')
c=net.last;c.started_at=clock;c.callbacks.start();P.pause();clock=clock+15000;P.poll()
assert(P.status=='paused');P.pause();clock=clock+100;P.poll()
assert(P.status=='buffering');P.stop()
-- Deadline during a CDN retry delay must not reopen the decoder.
P.starting=clock;clock=clock+59700;P.play('https://example.invalid/test')
c=net.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(503,{})
assert(P.retry_at);clock=clock+300;P.poll()
clock=clock+500;P.poll()
assert(P.error_kind=='startup_timeout' and P.status=='error' and not P.retry_at and net.last==c)
c.callbacks.data(200,'stale');assert(P.status=='error')
P.stop()
-- Two actual first-byte timeouts plus queue waits. 12 s falls inside the
-- third attempt. It must be allowed to finish AND leave time for the CDN.
local slow=dofile(ROOT..'/package/url_cache.lua').new(urgent,now,function(song,cb)get(urgent,cb)end,Playback)
P.starting=clock
slow.get({id=5},function(item)assert(item);P.play(item)end)
for i,delay in ipairs({500,800})do
  c=urlnet.last;clock=clock+700;c.started_at=clock;c.callbacks.start()
  clock=clock+4000;slow.poll();P.poll(slow.retried)
  assert(slow.retried and slow.state().attempts==i)
  clock=clock+delay;slow.poll()
end
c=urlnet.last;clock=clock+700;c.started_at=clock;c.callbacks.start()
clock=clock+3300;slow.poll();P.poll(slow.retried)
assert(P.status=='idle' and slow.foreground and not slow.state().last)
c.callbacks.headers(200,{});c.callbacks.data(200,'{}');c.callbacks.complete()
assert(slow.state().last.attempts==3 and P.status=='buffering')
c=net.last;c.started_at=clock;c.callbacks.start();clock=clock+3200
c.callbacks.headers(200,{});c.callbacks.data(200,'frame')
state.written_bytes=100;P.poll(slow.retried)
assert(P.audible and P.metrics.startup_ms==17900)
local log,original_print={},print
print=function(line)log[#log+1]=line end
state.power_seconds=1;state.est_mw=268;state.est_max100_mw=733
state.est_p95_mw=560;state.est_max10_mw=950;state.in_peak_pct=117;state.out_peak_permille=995;state.transients=3
state.mid_min_permille=1000;state.bass_min_permille=758;state.clipped_samples=0
P.poll();P.poll()
assert(#log==0 and P.stats.est_mw==268 and P.stats.transients==3)
P.log_audio=true
P.poll();P.poll()
P.log_audio=false
print=original_print
assert(#log==1 and log[1]=='[QQ-Audio] HT517 est_1s=268mW p95_10ms=560mW max_10ms=950mW max_100ms=733mW peak_in=117%FS peak_out=99.5%FS bass_cut=24% mid_cut=0% clip_total=0 beats_total=3')
state.power_seconds=0
-- All three short waits and two long waits expire. The final connection
-- is still allowed to succeed seven seconds in, then start the decoder.
P.stop();slow.clear();state.status=1;P.starting=clock
slow.get({id=6},function(item)assert(item);P.play(item)end)
for i,delay in ipairs({500,800,2000,5000,10000})do
  c=urlnet.last;c.started_at=clock;c.callbacks.start()
  assert(c.options.timeout==(i<=3 and 4000 or 8000))
  clock=clock+c.options.timeout;slow.poll();P.poll(slow.retried)
  assert(P.error=='' and View.startup(P):find('正在重连'))
  clock=clock+delay;slow.poll()
end
c=urlnet.last;c.started_at=clock;c.callbacks.start()
clock=clock+7000;slow.poll();P.poll(slow.retried);assert(slow.foreground)
c.callbacks.headers(200,{});c.callbacks.data(200,'{}');c.callbacks.complete()
assert(slow.state().last.attempts==6 and P.status=='buffering')
c=net.last;c.started_at=clock;c.callbacks.start();clock=clock+2000
c.callbacks.headers(200,{});c.callbacks.data(200,'frame')
state.written_bytes=100;P.poll(slow.retried)
assert(P.audible and P.metrics.startup_ms==55300)
P.stop();P.starting=clock;clock=clock+60000;P.poll(true)
assert(P.error_kind=='startup_timeout' and P.metrics.timeout_stage=='address')
P.stop()
-- A malformed response should return a normal failure and release the URL slot.
local bad=dofile(ROOT..'/package/url_cache.lua').new(urgent,now,function(song,cb)get(urgent,cb)end,Playback)
local failed=false
bad.get({id=2},function(v,e)failed=not v and e~=nil end)
doc=Provider.song and {code=0,req_0={code=0,data={midurlinfo=123}}}or {code=200,data=123}
c=urlnet.last;c.started_at=clock;c.callbacks.start();c.callbacks.headers(200,{})
c.callbacks.data(200,'{}');c.callbacks.complete(200,false);bad.poll()
assert(failed and not bad.busy)
