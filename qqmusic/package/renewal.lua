-- One refresh per account. No credential values enter status or logs.
local M={}
function M.new(root,net,now,epoch)
  local auth=root.fork(net)
  auth.playback=true
  local R={state='idle',attempts=0}
  local pending,retry_at,check_at=nil,0,0
  local function capable(s)
    return s.musicid and s.refresh_key and s.refresh_token
  end
  local function complete(ok,err)
    local callbacks=pending;pending=nil
    retry_at=now()+(ok and 60000 or 300000)
    R.state=ok and 'ready'or 'retry'
    if not ok and (auth.diagnostics.code==1000 or auth.diagnostics.code==104400 or auth.diagnostics.code==104401)then
      R.state='expired';err='登录已失效，请重新扫码'
    end
    for channel,cb in pairs(callbacks)do
      local good=pcall(cb,ok,err or '登录续期失败，请稍后重试')
      if not good then channel.diagnostics.phase='callback_error'end
    end
  end
  function root.renew(channel,session,cb)
    if session~=root.session then
      if cb then cb(session.musicid==root.session.musicid,'账号已切换')end
      return
    end
    if pending then
      if cb then pending[channel]=cb end
      return
    end
    if not capable(session)or R.state=='expired'then
      R.state='expired'
      if cb then cb(false,'登录已失效，请重新扫码')end
      return
    end
    if now()<retry_at then
      if cb then cb(false,'暂时无法续期，请稍后重试')end
      return
    end
    pending={};if cb then pending[channel]=cb end
    R.state='renewing';R.attempts=R.attempts+1
    local param={openid=session.openid,refresh_token=session.refresh_token,refresh_key=session.refresh_key,
      musickey=session.musickey,loginMode=2}
    if session.login_type==1 then
      param.str_musicid=session.musicid;param.unionid=session.unionid
    else
      param.musicid=session.musicid;param.access_token=session.access_token;param.expired_in=session.expired_at
    end
    auth.rpc('music.login.LoginServer','Login',param,function(data,err)
      if not pending then return end
      if not data then complete(false,err);return end
      complete(root.save_session(data,session))
    end,{tmeLoginType=session.login_type},{renewal=true})
  end
  function R.poll(allow)
    if pending then
      auth.poll();net.poll()
      if pending and auth.diagnostics.phase=='callback_error'then complete(false)end
      return
    end
    if not allow or now()<check_at or now()<retry_at or R.state=='expired'then return end
    check_at=now()+30000
    local s=root.session
    if not capable(s)or not s.musickeyCreateTime then return end
    local delay=s.needRefreshKeyIn
    if s.keyExpiresIn then
      local latest=s.keyExpiresIn-math.min(300,s.keyExpiresIn//10)
      delay=math.min(delay or latest,latest)
    end
    if delay and epoch()-s.musickeyCreateTime>=delay then root.renew(nil,s)end
  end
  function R.reset()
    auth.cancel();pending=nil;retry_at=0;check_at=0;R.state='idle'
  end
  function R.close()R.reset();auth.close()end
  return R
end
return M
