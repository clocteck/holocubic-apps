-- All credentials and HTTP responses are synthetic.
local clock=1789400000
local function now()return ms end
local function channel()
  local n={cancel=function()end,poll=function()end,count=0}
  function n.create(url,opts)
    local c=net.create(url,opts)
    function c:request()n.last=self;n.count=n.count+1 end
    return c
  end
  return n
end
local auth,url=channel(),channel()
local r=dofile('renewal.lua').new(P,auth,now,function()return clock end)
local stream=P.fork(url)
local function save(mode)
  assert(P.save_session({musicid='42',musickey='old',login_type=mode,refresh_token='refresh-only',
    refresh_key='key-only',access_token='access-only',openid='test',unionid='union-only',
    musickeyCreateTime=clock,keyExpiresIn=259200,needRefreshKeyIn=172800}))
  assert(saved.refresh_token and saved.refresh_key and saved.keyExpiresIn==259200)
end
local function reply(c,data,code)
  respond(c,json.encode({code=0,req_0={code=code or 0,data=data}}))
end
save(2);r.poll(true);assert(auth.count==0)
ms=172800000;clock=clock+172800;r.poll(false);assert(auth.count==0)
r.poll(true);r.poll(true);assert(auth.count==1)
local param=json.decode(auth.last.options.body).req_0.param
assert(param.loginMode==2 and param.musicid=='42' and param.access_token and not param.unionid)
reply(auth.last,{musicid='42',musickey='new',refresh_key='rotated'})
assert(saved.musickey=='new'and saved.refresh_key=='rotated'and saved.refresh_token and r.state=='ready')
ms=ms+60000;save(1);r.reset()
local replies=0
local function received(d,e) replies=replies+1;got=d;err=e end
stream.rpc('test','url',{},received)
P.rpc('test','other',{},received)
reply(url.last,nil,104401);reply(net.last,nil,1000)
assert(auth.count==2 and replies==0 and P.busy and stream.busy)
param=json.decode(auth.last.options.body).req_0.param
assert(param.str_musicid=='42'and param.unionid and not param.access_token)
P.cancel()
reply(auth.last,{musicid='42',musickey='rotated'})
assert(saved.login_type==1 and url.count==2 and json.decode(url.last.options.body).comm.authst=='rotated')
reply(url.last,{ok=true})
assert(replies==1 and got.ok and not P.busy and not stream.busy)
assert(not json.encode(stream.diagnostics):find('rotated',1,true))
-- Reject account changes. Failed refreshes retain the working login.
ms=ms+60000
stream.rpc('test','url',{},received);reply(url.last,nil,104400)
reply(auth.last,{musicid='43',musickey='unexpected'})
assert(err and r.state=='retry'and saved.musicid=='42'and saved.musickey=='rotated')
local count=auth.count
stream.rpc('test','url',{},received);reply(url.last,nil,104401)
assert(auth.count==count and err and not stream.busy)
ms=ms+300000
stream.rpc('test','url',{},received);reply(url.last,nil,104401)
auth.last.callbacks.complete(-1,false)
assert(r.state=='retry' and saved.musickey=='rotated' and not stream.busy)
-- A late exchange after switching accounts cannot replace a new session.
ms=ms+300000
stream.rpc('test','url',{},received);reply(url.last,nil,104401)
local stale=auth.last;stream.cancel();r.reset()
assert(P.save_session({musicid='44',musickey='switched'}))
reply(stale,{musicid='42',musickey='unexpected'})
assert(saved.musicid=='44'and P.session.musicid=='44')
stream.rpc('test','url',{},received);reply(url.last,nil,104401)
assert(r.state=='expired'and err and not stream.busy)
r.close()
