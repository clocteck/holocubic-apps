local DIR=assert(app.current().entry:match('^(.+)/[^/]+$'))
local previous=rawget(_G,'NETEASE_APP')
if previous and previous.stop then previous.stop()end
local A={alive=true,error='',message='正在启动',song=nil,lyric='',timers={},view_generation=0,play_generation=0}
if sys and sys.usage then
  local ok,usage=pcall(sys.usage);if ok then A.start_internal=usage.heap_free end
end
_G.NETEASE_APP=A
local JSON=rawget(_G,'sjson')or rawget(_G,'json')
local function boot()
  assert(app.set_home_exit,'固件缺少 Home 接管接口')
  local captured,capture_error=app.set_home_exit(false)
  assert(captured,capture_error or 'Home 接管失败')
  local Transport=dofile(DIR..'/transport.lua')
  local now=Transport.clock(tmr.now)
  local S=dofile(DIR..'/model.lua').new();A.model=S
  local U=A.ui
  A.audio=require(DIR..'/modules/ncm_music.so')
  if A.start_internal then A.audio.baseline(A.start_internal)end
  local apiNet=Transport.new(http,now);local streamNet=Transport.new(http,now)
  local store=dofile(DIR..'/storage.lua').new(file,JSON)
  local provider=dofile(DIR..'/provider.lua').new(A.audio,apiNet,JSON,store,now);A.provider=provider
  local urlNet,metaNet=Transport.new(http,now),Transport.new(http,now)
  local urlProvider,metaProvider=provider.fork(urlNet),provider.fork(metaNet)
  A.url_provider=urlProvider;A.meta_provider=metaProvider
  local resolver=dofile(DIR..'/url_cache.lua').new(urlProvider,now,function(song,done)urlProvider.url(song.id,done)end)
  A.resolver=resolver
  local player=dofile(DIR..'/player.lua').new(A.audio,streamNet,now);A.player=player
  local lyricLoader=dofile(DIR..'/lyrics.lua').new(metaProvider,now);A.lyric_loader=lyricLoader
  local View=dofile(DIR..'/ui_view.lua')
  local Library=dofile(DIR..'/library.lua')
  local Account=dofile(DIR..'/account.lua')
  local PlayMode=dofile(DIR..'/play_mode.lua')
  local libraryCache=dofile(DIR..'/library_cache.lua').new(provider,Library,now);A.library_cache=libraryCache
  local Covers=dofile(DIR..'/covers.lua')
  local coverDisk=dofile(DIR..'/cover_disk.lua').new(file,Covers.image_size,nil,Covers.identity)
  A.covers=Covers.new(metaNet,metaProvider,player,now,coverDisk)
  local browserList=dofile(DIR..'/web_list.lua').new();A.web_list=browserList
  A.web=dofile(DIR..'/web.lua').new(A,S,player,provider,apiNet,streamNet,JSON,DIR)
  local config=store.load('settings')or dofile(DIR..'/settings.lua')
  local defaults=dofile(DIR..'/settings.lua')
  A.volume=dofile(DIR..'/volume.lua').new()
  config.volume=A.volume.value;defaults.volume=A.volume.value
  for k,v in pairs(defaults)do if config[k]==nil then config[k]=v end end
  local Effects=dofile(DIR..'/effects.lua')
  local valid,validation_error=Effects.load(defaults,config)
  if not valid then A.error=validation_error;config=defaults else config=valid end
  local ok,err=Effects.apply(A.audio,config)
  if not ok then error(err)end
  A.config=config
  A.volume.on_error=function(e) if e then A.error=e end end
  A.volume.start(function(v) config.volume=v;A.config=config;return A.audio.volume(v) end)
  if not store.load('settings')then
    local saved=store.save('settings',config);if not saved then A.error='设置无法保存到 SD'end
  end
  local function render()
    if not A.alive then return end
    A.lyrics=lyricLoader.lines;A.lyric_status=lyricLoader.status
    A.lyric_rows=View.lyrics(A.lyrics,player.position or 0,A.lyric_status)
    A.lyric=A.lyric_status=='ready'and A.lyric_rows[3]or ''
    if not A.clock_check_at or now()>=A.clock_check_at then
      A.clock_check_at=now()+1000
      A.clock_text,A.clock_dst=View.clock(time)
    end
    local cover=View.cover(S,A)
    if A.cover_url~=cover then A.cover_url=cover;A.covers.want(cover and {cover}or {})end
    U.render(S,A)
  end
  local function failure(msg)A.error=msg or '请求失败';A.message='';render()end
  local function list_failure(msg)browserList.fail();failure(msg)end
  provider.on_error=failure
  local function begin_view()
    A.view_generation=A.view_generation+1;A.error='';A.message='加载中…'
    return A.view_generation
  end
  local function view_valid(g)return A.alive and g==A.view_generation end
  local function artist(song)
    local names={};for _,ar in ipairs(song.ar or song.artists or {})do names[#names+1]=ar.name or ''end
    return table.concat(names,' / ')
  end
  local login,load_account,load_song_page,play_index,open_library
  local library_ids,cache={},{}
  load_song_page=function(offset)
    local g=begin_view();local ids={}
    browserList.begin(S.tab,A.list_title)
    for i=offset+1,math.min(offset+20,#library_ids)do ids[#ids+1]=library_ids[i]end
    local function show(songlist)
      if not view_valid(g)then return end
      for _,song in ipairs(songlist or {})do song._ncm_details=true;cache[tostring(song.id)]=song end
      local first=ids[1]and cache[tostring(ids[1])]
      if first then
        A.tab_covers=A.tab_covers or {};A.tab_covers[S.tab]=View.song_cover(first)
      end
      local items={}
      if offset>0 then items[#items+1]={name='‹ 上一页',page_offset=offset-20}end
      for i,id in ipairs(ids)do
        local song=cache[tostring(id)]or {id=id,name='歌曲 '..tostring(id)}
        items[#items+1]={name=song.name,id=id,queue_index=offset+i,cover=View.song_cover(song)}
      end
      if offset+#ids<#library_ids then items[#items+1]={name='下一页 ›',page_offset=offset+20}end
      S.items=items;S.cursor=1;S.page='songs';browserList.finish(items)
      A.message=#ids==0 and '暂无歌曲'or '';render()
    end
    if #ids==0 then show({});return end
    local missing=false
    for _,id in ipairs(ids)do
      local song=cache[tostring(id)]
      if not song or (not song._ncm_details and not View.song_cover(song))then missing=true;break end
    end
    if not missing then show({});return end
    libraryCache.details(S.tab,ids,function(doc,e)
      if not view_valid(g)then return end
      if not doc then list_failure(e);return end;show(doc.songs)
    end)
  end
  open_library=function(force)
    local g=begin_view()
    A.list_title=Library.titles[S.tab];A.list_cover=nil
    browserList.begin(S.tab,A.list_title)
    S.items={};S.cursor=1;S.page='songs';render()
    local tab=S.tab
    libraryCache.load(tab,A.uid,function(ids,shared,e)
      if not view_valid(g)then return end
      if not ids then list_failure(e);return end
      library_ids=ids;cache=shared;load_song_page(0)
    end,force)
  end
  play_index=function(index)
    if #S.queue==0 then A.message='请先从音乐库选择歌曲';render();return end
    A.play_generation=A.play_generation+1;local g=A.play_generation
    A.view_generation=A.view_generation+1;local started=now()
    provider.cancel();metaProvider.cancel();A.covers.suspend();player.stop()
    player.starting=started
    A.url_refreshed=false
    S.index=(index-1)%#S.queue+1;S.page='player'
    A.error='';A.message='获取播放地址…';A.lyric='';A.lyrics=nil;A.ended_handled=false
    local id=S.queue[S.index]
    lyricLoader.start(id)
    local function valid()return A.alive and g==A.play_generation end
    local function fetch_url(song)
      if not valid()then return end
      A.song=song;A.artist=artist(song);render()
      resolver.get(song,function(item,e)
        if not valid()then return end
        if not item then player.starting=nil;lyricLoader.cancel();failure(e);return end
        A.message='';player.play(item);render()
        -- Lyrics are deliberately deferred until streaming has built a buffer.
        lyricLoader.enable()
      end)
    end
    if A.queue_cache and A.queue_cache[tostring(id)]then fetch_url(A.queue_cache[tostring(id)])
    else
      resolver.cancel()
      urlProvider.details({id},function(doc,e)
        if not valid()then return end
        if not doc or type(doc.songs)~='table'or type(doc.songs[1])~='table'then
          player.starting=nil;lyricLoader.cancel();failure(e or '歌曲信息不可用');return
        end
        fetch_url(doc.songs[1])
      end)
    end
  end
  local function clear_account()
    libraryCache.clear();browserList.clear();library_ids={};cache={}
    A.uid=nil;A.nickname=nil;A.account=nil;A.queue_cache=nil;A.tab_covers={}
    A.song=nil;A.artist='';A.lyric='';S.items={};S.queue={};S.index=1;S.tab=1
  end
  local verify_at,verify_attempts,empty_account=0,0,false
  load_account=function()
    A.auth_state='checking'
    if not A.uid then A.message='正在验证登录…';A.error='';render()end
    provider.account(function(doc,e)
      if not A.alive then return end
      local account=Account.parse(doc)
      local code=provider.diagnostics.code
      if not account then
        local empty=doc and doc.code==200 and not doc.account and not doc.profile
        if code==301 or code==302 or (empty and empty_account)then
          clear_account();login();return
        end
        -- Connectivity and malformed replies never invalidate a saved login.
        empty_account=empty
        verify_attempts=math.min(verify_attempts+1,4)
        verify_at=now()+({2000,5000,15000,30000})[verify_attempts]
        A.auth_state='retry';provider.verify=true
        if not A.uid then failure('登录验证失败，将自动重试')end
        return
      end
      empty_account=false;verify_attempts=0;verify_at=0;provider.verify=nil;A.auth_state='ready'
      local same=A.uid==account.id
      if not same then clear_account()end
      A.account=account;A.uid=account.id;A.nickname=account.nickname
      if same then
        if A.error=='登录状态待确认'then A.error='登录有效，请重试'end
        return
      end
      A.qr_key=nil;U.qr(nil,A.audio)
      S.tab=1;open_library()
    end)
  end
  login=function()
    empty_account=false;provider.verify=nil;verify_at=0;verify_attempts=0;A.auth_state='qr'
    A.view_generation=A.view_generation+1;A.play_generation=A.play_generation+1
    lyricLoader.clear();resolver.clear();metaProvider.cancel();player.stop();provider.cancel();S.page='login';A.qr_key=nil
    A.error='';A.message='获取二维码…';U.qr(nil,A.audio);render()
    provider.qr_key(function(doc,e)
      if not A.alive then return end
      local key=doc and (doc.unikey or (doc.data and doc.data.unikey))
      if not key then failure(e or '二维码获取失败，Home 重试');return end
      A.qr_key=key;A.qr_started=now();A.next_qr_poll=now()+2500
      local good,qrerr=U.qr('https://music.163.com/login?codekey='..key,A.audio)
      if not good then A.qr_key=nil;failure(qrerr);return end
      A.message='请使用网易云音乐扫码';render()
    end)
  end
  local function action(command)
    if command=='player'then S.page='player'
    elseif command=='previous'or command=='next'then
      local next_index=PlayMode.step(config.play_mode,S.index,#S.queue,command=='previous'and -1 or 1,false)
      if next_index then play_index(next_index)end
    elseif command=='pause'then
      if player.status=='error' or player.status=='idle' or player.status=='ended'then play_index(S.index)else player.pause()end
    elseif command=='login'then
      if not provider.busy then
        if A.auth_state=='retry'then load_account()else login()end
      end
    elseif command=='library'then open_library()
    elseif command=='select'then
      local item=S.items[S.cursor];if not item then return end
      if item.page_offset~=nil then load_song_page(item.page_offset)
      else
        S.queue={};for i,id in ipairs(library_ids)do S.queue[i]=id end
        A.queue_cache=cache;play_index(item.queue_index)
      end
    end
    render()
  end
  local function direction(axis,delta)
    if S.page=='login'then return end
    if S.page~='player'then A.view_generation=A.view_generation+1;provider.cancel();A.message=''end
    action(S.direction(axis,delta))
  end
  local function input_action(command,axis,delta)
    if not A.alive then return end
    if command=='exit'then A.stop();app.exit()
    elseif not U.ready then return
    elseif command=='confirm'then action(S.home())
    elseif command=='direction'then direction(axis,delta)
    elseif command=='back'then
      if S.page~='login'then A.view_generation=A.view_generation+1;provider.cancel();S.page='library';A.error='';render()end
    else action(command)end
  end
  A.input=dofile(DIR..'/input.lua').new(key,now,input_action)
  key.on(function(code,event)if A.alive then A.input.physical(code,event)end end)
  -- Do not also subscribe to raw IMU: firmware already generates directional keys.
  if controller and controller.state then
    local pad_timer=tmr.create();A.timers[#A.timers+1]=pad_timer
    pad_timer:alarm(40,tmr.ALARM_AUTO,function()
      if not A.alive then return end
      local good,pad=pcall(controller.state,'ble-main')
      A.input.pad(good and pad or nil)
    end)
    if controller.on then
      pcall(controller.on,'ble-main',function(_,pad)if A.alive then A.input.pad(pad)end end)
      A.pad_subscribed=true
    end
  end
  A.control=function(doc)
    local cmd=doc.action
    if cmd=='logout'then
      A.play_generation=A.play_generation+1;A.view_generation=A.view_generation+1
      lyricLoader.cancel();player.stop()
      local ok,err=provider.logout()
      if not ok then failure(err);return nil,err end
      clear_account()
      login()
    elseif cmd=='play_mode'then
      if not PlayMode.valid(doc.mode)then return nil,'播放模式无效'end
      local changed={};for k,v in pairs(config)do changed[k]=v end;changed.play_mode=doc.mode
      local saved,err=store.save('settings',changed)
      if not saved then return nil,err end
      config=changed;A.config=config
    elseif cmd=='volume'then
      local updated,e=Effects.validate(config,{volume=doc.value})
      if type(doc.value)~='number'or not updated then return nil,e or '无效音量'end
      local good,why=A.volume.set(updated.volume);if not good then return nil,why end
    elseif cmd=='effects'then
      local updated,e=Effects.validate(config,doc.settings)
      if not updated then return nil,e end
      if doc.settings.volume~=nil then local good,why=A.volume.set(updated.volume);if not good then return nil,why end end
      updated.volume=A.volume.value
      local applied,apply_error=Effects.apply(A.audio,updated)
      if not applied then return nil,apply_error end
      config=updated;A.config=config
      local saved,save_error=store.save('settings',config)
      if not saved then A.error='已应用，但'..save_error;return nil,A.error end
      A.error='';A.message='音效已保存并应用'
    elseif cmd=='library'or cmd=='refresh_library'then
      if not A.uid then return nil,'请先扫码登录'end
      if type(doc.tab)~='number'or doc.tab%1~=0 or doc.tab<1 or doc.tab>3 then return nil,'无效音乐库'end
      S.tab=doc.tab;S.page='library';open_library(cmd=='refresh_library')
    elseif cmd=='select'then
      if not A.uid then return nil,'请先扫码登录'end
      local item,err=browserList.select(doc)
      if not item then return nil,err end
      S.tab=browserList.tab;S.items=browserList.items;S.cursor=doc.index;action('select')
    elseif cmd=='page'then
      if not A.uid then return nil,'请先登录'end
      A.view_generation=A.view_generation+1;provider.cancel()
      S.page=doc.page=='about'and 'about'or doc.page=='player'and 'player'or 'library';render()
    elseif cmd=='refresh_login'then
      if A.uid then return nil,'已登录，无需刷新'end
      login()
    elseif cmd=='home'then input_action('confirm')
    elseif cmd=='back'then input_action('back')
    elseif cmd=='previous'or cmd=='next'or cmd=='pause'then
      if not A.uid then return nil,'请先扫码登录'end
      action(cmd)
    else return nil,'未知操作'end
    render();return true
  end
  local timer=tmr.create();A.timers[#A.timers+1]=timer
  timer:alarm(100,tmr.ALARM_AUTO,function()
    if not A.alive then return end
    provider.poll();metaProvider.poll();resolver.poll();player.poll()
    if A.settings_save_at and now()>=A.settings_save_at then
      A.settings_save_at=nil;local saved,e=store.save('settings',config)
      if not saved then failure(e)end
    end
    if app.exiting()then A.stop();return end
    if player.status=='error'then
      A.error=player.error
      if player.error_kind=='startup_timeout'then
        A.play_generation=A.play_generation+1
        resolver.cancel();player.error_kind=nil;A.message=''
      end
      if player.error_kind=='cdn_auth'and not player.audible and not A.url_refreshed and A.song then
        A.url_refreshed=true;local g=A.play_generation
        player.status='idle';A.error='';A.message='更新播放地址…'
        resolver.get(A.song,function(item,e)
          if not A.alive or g~=A.play_generation then return end
          A.message=''
          if item then A.error='';player.play(item)else player.starting=nil;lyricLoader.cancel();failure(e)end
        end,true)
      else
        player.starting=nil
        if lyricLoader.status=='loading'then lyricLoader.cancel()end
      end
    end
    if player.status=='ended' and not A.ended_handled then
      A.ended_handled=true
      local next_index=PlayMode.step(config.play_mode,S.index,#S.queue,1,true)
      if next_index then play_index(next_index)end
    end
    if S.page=='login' and A.qr_key and not provider.busy and now()>=A.next_qr_poll then
      if now()-A.qr_started>150000 then A.qr_key=nil;A.message='二维码已过期，Home 刷新'
      else
        A.next_qr_poll=now()+3000
        provider.qr_check(A.qr_key,function(doc,e)
          if not A.alive then return end
          if not doc then A.qr_key=nil;failure(e);return end
          if doc.code==803 then
            A.qr_key=nil
            local saved,saveerr=provider.save_session()
            if not saved then failure(saveerr);return end
            load_account()
          elseif doc.code==802 then A.message='已扫码，请在手机确认'
          elseif doc.code==800 then A.qr_key=nil;A.message='二维码已过期，Home 刷新'
          else A.message='等待扫码'end
        end)
      end
    end
    lyricLoader.poll(player.status~='buffering'and
      not resolver.foreground and ((player.stats and (player.stats.buffer_bytes or 0)>=32768)or player.status=='paused'))
    if not player.starting then A.covers.poll(not resolver.foreground and lyricLoader.status~='loading')end
    local background=A.uid and not resolver.busy and not metaProvider.busy and not metaNet.current and not metaNet.pending and
      not provider.busy and not apiNet.current and not apiNet.pending and
      lyricLoader.status~='loading'and not player.starting and player.status~='buffering'and
      (player.status~='playing'or (player.stats.buffer_bytes or 0)>=196608)and
      ((player.stats.psram_free or 0)==0 or player.stats.psram_free>=524288)
    if provider.save_at and A.uid and provider.cookie.MUSIC_U and now()>=provider.save_at and
        not player.starting and player.status~='buffering'then
      local ok,e=provider.save_session()
      if not ok then failure(e)end
    end
    if provider.verify and now()>=verify_at and not provider.busy and not resolver.busy and
        not player.starting and player.status~='playing'and player.status~='paused'then
      load_account()
    end
    background=background and not provider.verify
    if background and player.status=='playing'and config.play_mode=='ordered'and S.index<#S.queue then
      resolver.prefetch({id=S.queue[S.index+1]},A.song,player.position)
    end
    libraryCache.poll(A.uid,background and not resolver.busy,S.tab)
    urlNet.poll()
    metaNet.poll(not resolver.busy and not urlNet.current)
    apiNet.poll(not resolver.busy and not metaNet.current and not metaNet.pending and not player.starting and player.status~='buffering')
    A.tab_covers=A.tab_covers or {}
    for tab=1,3 do local cover=libraryCache.cover(tab);if cover then A.tab_covers[tab]=cover end end
    render()
  end)
  A.message=''
  if provider.cookie.MUSIC_U then load_account()else login()end
  -- Start the asynchronous account/QR connection before the full font loads.
  apiNet.poll()
  local fonts=tmr.create();A.timers[#A.timers+1]=fonts
  fonts:alarm(80,tmr.ALARM_AUTO,function()
    if not A.alive then return end
    local good,ready=pcall(U.load_next)
    if not good then fonts:unregister();A.boot_failed(ready);return end
    if ready then fonts:unregister();render()end
  end)
end
function A.stop()
  if A.volume then A.volume.stop() end
  if not A.alive then return end;A.alive=false
  for _,t in ipairs(A.timers)do pcall(function()t:unregister()end)end
  pcall(function()key.off()end)
  if app.set_home_exit then pcall(app.set_home_exit,true)end
  if A.pad_subscribed then pcall(controller.on,'ble-main',nil)end
  if A.web then pcall(A.web.close)end
  if A.lyric_loader then A.lyric_loader.cancel()end
  if A.library_cache then A.library_cache.clear()end
  if A.covers then pcall(A.covers.close)end
  if A.provider then pcall(A.provider.close)end
  if A.resolver then A.resolver.clear()end
  if A.url_provider then pcall(A.url_provider.close)end
  if A.meta_provider then pcall(A.meta_provider.close)end
  if A.player then pcall(A.player.close)elseif A.audio then pcall(A.audio.close)end
  if A.ui then pcall(A.ui.close)end
  if A.version_cleanup then pcall(A.version_cleanup);A.version_cleanup=nil end
  if rawget(_G,'NETEASE_APP')==A then _G.NETEASE_APP=nil end
end
A.shutdown=A.stop
function A.boot_failed(booterr)
  -- Startup has not accepted a login response; this error contains no credentials.
  pcall(function()file.putcontents(DIR..'/boot-error.txt',tostring(booterr))end)
  A.stop()
  if app.set_home_exit then pcall(app.set_home_exit,false)end
  local root=lv_scr_act();lv_obj_clean(root)
  lv_obj_set_style_bg_color(root,0,LV_PART_MAIN or 0)
  local label=lv_label_create(root);lv_obj_set_width(label,300)
  lv_label_set_text(label,'NetEase startup failed. Check module, fonts and settings.json.')
  key.on(key.HOME,function(event)if event==key.LONG_START then key.off();if app.set_home_exit then app.set_home_exit(true)end;app.exit()end end)
end
local Firmware=dofile(DIR..'/firmware_gate.lua')
local compatible,system_version=Firmware.check(sys)
if not compatible then
  A.error=Firmware.MESSAGE;A.version_blocked=true
  A.version_cleanup=Firmware.show(DIR,system_version,function()A.stop();app.exit()end)
  return
end
local shown,splasherr=pcall(function()A.ui=dofile(DIR..'/ui.lua')(DIR..'/')end)
if not shown then A.boot_failed(splasherr)
else
  local startup=tmr.create();A.timers[#A.timers+1]=startup
  startup:alarm(60,tmr.ALARM_SINGLE,function()
    if not A.alive then return end
    local good,err=pcall(boot);if not good then A.boot_failed(err)end
  end)
end
