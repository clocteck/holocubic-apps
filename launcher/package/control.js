(function(){
  "use strict";

  var SETTINGS_PATH="/sd/apps/settings.json";
  var LANGUAGE_KEY="cubic.mainpage.language";
  var MEDIA_DIRS={image:"/sd/images",gif:"/sd/gifs",video:"/sd/videos",music:"/sd/mp3"};
  var ROM_LABELS={col:"ColecoVision",gb:"Game Boy",gbc:"Game Boy Color",gg:"Game Gear",gw:"Game & Watch",lnx:"Atari Lynx",md:"Mega Drive",nes:"NES",pce:"PC Engine",sms:"Master System"};
  var ROM_EXTENSIONS={col:"col",gb:"gb",gbc:"gbc",gg:"gg",gw:"gw",lnx:"lnx",md:"md",gen:"md",bin:"md",nes:"nes",pce:"pce",sms:"sms"};
  var MIN_SERVICE_CONTROL_VERSION="1.204";
  var APP_LAUNCH_POLL_INTERVAL_MS=500;
  var APP_LAUNCH_POLL_TIMEOUT_MS=5000;
  var WIFI_SCAN_POLL_INTERVAL_MS=300;
  var WIFI_SCAN_POLL_TIMEOUT_MS=15000;
  var SERVICE_PAGE_FALLBACKS={devtools:"/devtools/",hidpad:"/hidpad/",display_schedule:"/display-schedule/"};
  var MAX_GIF_UPLOAD_BYTES=50*1024*1024;
  var MAX_IMAGE_WIDTH=320;
  var MAX_IMAGE_HEIGHT=240;
  var COPY={
    "zh-CN":{temperatureUnit:"温度单位",celsius:"摄氏度（°C）",fahrenheit:"华氏度（°F）",accessAddress:"访问地址",addMedia:"添加资源",ap:"无线热点（AP）",apps:"应用",autostart:"开机自启动应用",availableApps:"可用应用",backDashboard:"返回控制面板",backLauncher:"返回启动器",brightness:"屏幕亮度",checkUpdates:"检查更新",chooseNetwork:"选择热点",connect:"连接",connection:"连接状态",current:"当前使用",currentPage:"当前页面",currentVersion:"当前版本",dashboardTitle:"设备控制面板",delete:"删除",deviceApps:"设备应用",deviceControl:"设备控制",deviceMedia:"设备资源",deviceServices:"设备服务",disableAutostart:"关闭自启动",disableOnline:"有网络时关闭",download:"下载",enterManage:"进入管理",enterPassword:"输入密码",enterServicePage:"进入服务页面",games:"游戏",generalSettings:"常用设置",gifs:"GIF 动画",imageModeHint:"图片显示缩略图，可下载或删除。",images:"静态图片",installUpdate:"安装更新",interfaceLanguage:"界面语言",keepEnabled:"保持开启",latestVersion:"最新版本",launcher:"启动器",mainPage:"主页面",manage:"管理",manageApps:"应用商店",appStoreHint:"安装新应用，更新已安装应用",manageMediaTogether:"集中管理图片、动画、视频、音乐和游戏",media:"资源",mediaAvailable:"仅统计当前管理的资源",mediaManager:"媒体管理",mediaResources:"媒体资源",mediaSynced:"资源列表已同步。",mediaType:"资源类型",music:"音乐",nearbyNetworks:"附近热点",network:"网络",networkStatus:"网络状态",noMediaFound:"没有匹配的资源",online:"在线",preview:"预览",refreshList:"刷新列表",resourceManager:"资源管理",restoreDefaults:"恢复默认",running:"运行中",savedOnDevice:"已保存到设备",scan:"扫描",searchMedia:"搜索资源",services:"服务",settings:"设置",showPassword:"显示密码",skip:"跳过",startService:"启动服务",startingService:"正在启动服务",status:"运行状态",stopService:"停止服务",stopped:"已停止",stoppingService:"正在停止服务",storageUsage:"资源文件占用",system:"系统",systemUpdate:"系统更新",timeZone:"时区",tryAnotherSearch:"请尝试其他关键词。",upToDate:"已是最新",upToDateLong:"当前已是最新版本。",upload:"上传",uploadGame:"上传游戏",uploadGif:"上传 GIF",uploadImages:"上传图片",uploadMusic:"上传音乐",uploadVideo:"上传视频",videos:"视频",weatherLocation:"天气地址",wifiHint:"请选择热点并输入密码",wifiSetup:"回到配网",wifiTitle:"WiFi 配置",gifModeHint:"GIF 显示动画预览，可下载或删除。",videoModeHint:"视频只显示封面，不在浏览器播放。",musicModeHint:"音乐只显示文件信息，不加载或试听。",gameModeHint:"游戏按平台显示，可下载或删除。"},
    en:{temperatureUnit:"Temperature unit",celsius:"Celsius (°C)",fahrenheit:"Fahrenheit (°F)",accessAddress:"Address",addMedia:"Add resources",ap:"Wireless hotspot (AP)",apps:"Apps",autostart:"Startup app",availableApps:"Available apps",backDashboard:"Back to dashboard",backLauncher:"Back to Launcher",brightness:"Brightness",checkUpdates:"Check for updates",chooseNetwork:"Network",connect:"Connect",connection:"Connection",current:"Current",currentPage:"Current page",currentVersion:"Current version",dashboardTitle:"Device Dashboard",delete:"Delete",deviceApps:"Device apps",deviceControl:"Device Control",deviceMedia:"Device resources",deviceServices:"Device services",disableAutostart:"Disable startup",disableOnline:"Disable when online",download:"Download",enterManage:"Manage",enterPassword:"Password",enterServicePage:"Open service page",games:"Games",generalSettings:"General settings",gifs:"GIF animations",imageModeHint:"Images use thumbnail cards with download and delete actions.",images:"Images",installUpdate:"Install update",interfaceLanguage:"Language",keepEnabled:"Keep enabled",latestVersion:"Latest version",launcher:"Launcher",mainPage:"Main page",manage:"Manage",manageApps:"App Store",appStoreHint:"Install new apps. Keep your favorites updated.",manageMediaTogether:"Manage images, GIFs, videos, music, and games",media:"Resources",mediaAvailable:"Managed resources only",mediaManager:"Media manager",mediaResources:"Media resources",mediaSynced:"Resource list synced.",mediaType:"Resource type",music:"Music",nearbyNetworks:"Nearby networks",network:"Network",networkStatus:"Network status",noMediaFound:"No matching resources",online:"Online",preview:"Preview",refreshList:"Refresh",resourceManager:"Resource manager",restoreDefaults:"Restore defaults",running:"Running",savedOnDevice:"Saved on device",scan:"Scan",searchMedia:"Search resources",services:"Services",settings:"Settings",showPassword:"Show password",skip:"Skip",startService:"Start service",startingService:"Starting service",status:"Status",stopService:"Stop service",stopped:"Stopped",stoppingService:"Stopping service",storageUsage:"Managed file usage",system:"System",systemUpdate:"System update",timeZone:"Time zone",tryAnotherSearch:"Try another search term.",upToDate:"Up to date",upToDateLong:"The firmware is up to date.",upload:"Upload",uploadGame:"Upload games",uploadGif:"Upload GIF",uploadImages:"Upload images",uploadMusic:"Upload music",uploadVideo:"Upload video",videos:"Videos",weatherLocation:"Weather location",wifiHint:"Select a network and enter its password",wifiSetup:"WiFi setup",wifiTitle:"WiFi Setup",gifModeHint:"GIFs show animated previews with download and delete actions.",videoModeHint:"Videos show covers only and are never played in the browser.",musicModeHint:"Music shows file details only and is never loaded or previewed.",gameModeHint:"Games are grouped by platform with download and delete actions."},
    ja:{temperatureUnit:"温度単位",celsius:"摂氏（°C）",fahrenheit:"華氏（°F）",manageApps:"アプリストア",appStoreHint:"新しいアプリをインストール・更新",dashboardTitle:"デバイス管理",deviceControl:"デバイス管理",mediaResources:"メディア",network:"ネットワーク",wifiTitle:"WiFi 設定",wifiHint:"ネットワークを選び、パスワードを入力してください",interfaceLanguage:"表示言語",backLauncher:"ランチャーへ戻る",backDashboard:"管理画面へ戻る",settings:"設定",generalSettings:"一般設定",savedOnDevice:"デバイスに保存しました",images:"画像",gifs:"GIF",videos:"動画",music:"音楽",games:"ゲーム",download:"ダウンロード",delete:"削除",refreshList:"更新",searchMedia:"リソースを検索",running:"実行中",stopped:"停止済み",startService:"サービスを開始",stopService:"サービスを停止",startingService:"サービスを開始中",stoppingService:"サービスを停止中",enterServicePage:"サービスページを開く"},
    "zh-TW":{temperatureUnit:"溫度單位",celsius:"攝氏度（°C）",fahrenheit:"華氏度（°F）",manageApps:"應用商店",appStoreHint:"安裝新應用，更新已安裝應用",dashboardTitle:"裝置控制台",deviceControl:"裝置控制",mediaResources:"媒體資源",network:"網路",wifiTitle:"WiFi 設定",wifiHint:"請選擇網路並輸入密碼",interfaceLanguage:"介面語言",backLauncher:"返回啟動器",backDashboard:"返回控制台",settings:"設定",generalSettings:"常用設定",savedOnDevice:"已儲存到裝置",images:"靜態圖片",gifs:"GIF 動畫",videos:"影片",music:"音樂",games:"遊戲",download:"下載",delete:"刪除",refreshList:"重新整理",searchMedia:"搜尋資源",running:"執行中",stopped:"已停止",startService:"啟動服務",stopService:"停止服務",startingService:"正在啟動服務",stoppingService:"正在停止服務",enterServicePage:"進入服務頁面"}
  };
  Object.assign(COPY["zh-CN"],{indicatorLight:"指示灯",ledReadHint:"点击读取设备状态",configure:"设置",ledUnsupported:"当前固件不支持指示灯设置",ledDialogTitle:"颜色与亮度",ledColor:"当前颜色",ledHexColor:"十六进制颜色",ledPresets:"常用颜色",ledBrightness:"指示灯亮度",cancel:"取消",apply:"应用",ledLoading:"读取中",ledUpdated:"指示灯已更新",ledInvalid:"请输入 #RRGGBB 格式的颜色"});
  Object.assign(COPY.en,{indicatorLight:"Indicator light",ledReadHint:"Click to read device state",configure:"Set",ledUnsupported:"This firmware does not support indicator-light settings",ledDialogTitle:"Color & brightness",ledColor:"Current color",ledHexColor:"Hex color",ledPresets:"Preset colors",ledBrightness:"Indicator brightness",cancel:"Cancel",apply:"Apply",ledLoading:"Reading",ledUpdated:"Indicator light updated",ledInvalid:"Enter a color in #RRGGBB format"});
  Object.assign(COPY.ja,{indicatorLight:"インジケーター",ledReadHint:"クリックして状態を取得",configure:"設定",ledUnsupported:"このファームウェアはインジケーター設定に対応していません",ledDialogTitle:"色と明るさ",ledColor:"現在の色",ledHexColor:"16進カラー",ledPresets:"プリセットカラー",ledBrightness:"インジケーターの明るさ",cancel:"キャンセル",apply:"適用",ledLoading:"読み込み中",ledUpdated:"インジケーターを更新しました",ledInvalid:"#RRGGBB 形式で入力してください"});
  Object.assign(COPY["zh-TW"],{indicatorLight:"指示燈",ledReadHint:"點擊讀取裝置狀態",configure:"設定",ledUnsupported:"目前韌體不支援指示燈設定",ledDialogTitle:"顏色與亮度",ledColor:"目前顏色",ledHexColor:"十六進位顏色",ledPresets:"常用顏色",ledBrightness:"指示燈亮度",cancel:"取消",apply:"套用",ledLoading:"讀取中",ledUpdated:"指示燈已更新",ledInvalid:"請輸入 #RRGGBB 格式的顏色"});

  var VOLUME_COPY={"zh-CN":{deviceVolume:"设备音量",volumeUpdateHint:"需同步更新app后可用"},en:{deviceVolume:"Device volume",volumeUpdateHint:"Requires corresponding app updates"},ja:{deviceVolume:"デバイス音量",volumeUpdateHint:"対応アプリの更新後に利用できます"},"zh-TW":{deviceVolume:"裝置音量",volumeUpdateHint:"需同步更新app後可用"}};
  Object.keys(VOLUME_COPY).forEach(function(language){Object.assign(COPY[language],VOLUME_COPY[language])});

  COPY.de=Object.assign({},COPY.en,{"accessAddress":"Adresse","addMedia":"Dateien hinzufügen","ap":"WLAN-Hotspot (AP)","apps":"Apps","autostart":"App beim Start","availableApps":"Verfügbare Apps","backDashboard":"Zur Übersicht","backLauncher":"Zum Launcher","brightness":"Helligkeit","checkUpdates":"Nach Updates suchen","chooseNetwork":"Netzwerk","connect":"Verbinden","connection":"Verbindung","current":"Aktuell","currentPage":"Aktuelle Seite","currentVersion":"Installierte Version","dashboardTitle":"Geräteübersicht","delete":"Löschen","deviceApps":"Geräte-Apps","deviceControl":"Gerätesteuerung","deviceMedia":"Mediendateien","deviceServices":"Gerätedienste","disableAutostart":"Autostart aus","disableOnline":"Bei Verbindung ausschalten","download":"Herunterladen","enterManage":"Verwalten","enterPassword":"Passwort","enterServicePage":"Dienst öffnen","games":"Spiele","generalSettings":"Allgemeine Einstellungen","gifs":"GIF-Animationen","images":"Bilder","installUpdate":"Update installieren","interfaceLanguage":"Sprache","keepEnabled":"Eingeschaltet lassen","latestVersion":"Neueste Version","launcher":"Launcher","mainPage":"Startseite","manage":"Verwalten","manageApps":"App-Store","appStoreHint":"Apps installieren und aktualisieren","manageMediaTogether":"Bilder, GIFs, Videos, Musik und Spiele verwalten","media":"Dateien","mediaAvailable":"Nur verwaltete Dateien","mediaManager":"Medienverwaltung","mediaResources":"Mediendateien","mediaSynced":"Dateiliste aktualisiert.","mediaType":"Dateityp","music":"Musik","nearbyNetworks":"Netzwerke in der Nähe","network":"Netzwerk","networkStatus":"Netzwerkstatus","noMediaFound":"Keine passenden Dateien","online":"Online","preview":"Vorschau","refreshList":"Aktualisieren","resourceManager":"Dateiverwaltung","restoreDefaults":"Standardwerte wiederherstellen","running":"Aktiv","savedOnDevice":"Auf dem Gerät gespeichert","scan":"Suchen","searchMedia":"Dateien suchen","services":"Dienste","settings":"Einstellungen","showPassword":"Passwort anzeigen","skip":"Überspringen","startService":"Dienst starten","startingService":"Dienst startet","status":"Status","stopService":"Dienst stoppen","stopped":"Gestoppt","stoppingService":"Dienst wird gestoppt","storageUsage":"Belegter Speicher","system":"System","systemUpdate":"Systemupdate","timeZone":"Zeitzone","tryAnotherSearch":"Anderen Suchbegriff versuchen.","upToDate":"Aktuell","upToDateLong":"Die Firmware ist aktuell.","upload":"Hochladen","uploadGame":"Spiele hochladen","uploadGif":"GIF hochladen","uploadImages":"Bilder hochladen","uploadMusic":"Musik hochladen","uploadVideo":"Video hochladen","videos":"Videos","weatherLocation":"Wetterort","wifiHint":"Netzwerk auswählen und Passwort eingeben","wifiSetup":"WLAN einrichten","wifiTitle":"WLAN-Einrichtung","indicatorLight":"Statusleuchte","ledReadHint":"Gerätestatus abrufen","configure":"Einstellen","ledUnsupported":"Diese Firmware unterstützt keine Statusleuchten-Einstellungen","ledDialogTitle":"Farbe und Helligkeit","ledColor":"Aktuelle Farbe","ledHexColor":"Hex-Farbwert","ledPresets":"Voreinstellungen","ledBrightness":"Helligkeit der Statusleuchte","cancel":"Abbrechen","apply":"Anwenden","ledLoading":"Wird gelesen","ledUpdated":"Statusleuchte aktualisiert","ledInvalid":"Farbe als #RRGGBB eingeben","deviceVolume":"Gerätelautstärke","volumeUpdateHint":"Erfordert passende App-Updates","imageModeHint":"Bilder mit Vorschau, Download und Löschfunktion.","gifModeHint":"GIFs mit animierter Vorschau, Download und Löschfunktion.","videoModeHint":"Nur Videovorschaubilder; keine Wiedergabe im Browser.","musicModeHint":"Nur Dateiinformationen; keine Wiedergabe im Browser.","gameModeHint":"Spiele nach Plattform, mit Download und Löschfunktion."});
  Object.assign(COPY.de,{temperatureUnit:"Temperatureinheit",celsius:"Celsius (°C)",fahrenheit:"Fahrenheit (°F)"});
  var state={system:null,settings:{},language:"en",view:"dashboard",page:"home",selectedSsid:"",mediaKind:"image",media:{image:[],gif:[],video:[],music:[],game:[]},mediaLoaded:false,storageUsage:null,services:[],serviceBusy:{},serviceControlSupported:false,appMetadata:new Map(),appMetadataPending:new Set(),appMetadataPromise:null,appRenderSignature:"",serviceRenderSignature:"",autostartSignature:"",lastStateRefresh:0,refreshPromise:null,wifiConnectBusy:false,wifiHandoff:null,ledColor:"#3C0500",ledBrightness:100,ledSupported:null,ledBusy:false,ledReturnFocus:null,mediaToken:Date.now(),mediaProgressTimer:0,brightnessTimer:0,toastTimer:0,firmwareBusy:false,firmwareCheckStarted:false,firmwareChecking:false,firmwareCheckError:"",firmwarePollTimer:0,firmwarePollRunning:false};
  var q=function(selector){return document.querySelector(selector)};
  var qa=function(selector){return Array.prototype.slice.call(document.querySelectorAll(selector))};

  function escapeHtml(value){return String(value==null?"":value).replace(/[&<>"']/g,function(ch){return {"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[ch]})}
  function normalizeLanguage(value){var v=String(value||'').replace(/_/g,'-').toLowerCase();if(/^de(?:-|$)/.test(v))return 'de';if(/^ja(?:-|$)/.test(v))return 'ja';if(/^zh-(?:tw|hk|mo|hant)(?:-|$)/.test(v))return 'zh-TW';if(/^zh(?:-|$)/.test(v))return 'zh-CN';return 'en'}
  function t(key){return (COPY[state.language]&&COPY[state.language][key])||(COPY.en&&COPY.en[key])||key}
  function showToast(message,isError){var toast=q("#previewToast");window.clearTimeout(state.toastTimer);toast.textContent=String(message||"");toast.style.background=isError?"#a83547":"";toast.classList.add("show");state.toastTimer=window.setTimeout(function(){toast.classList.remove("show")},2800)}
  async function api(path,init){var response=await fetch(path,Object.assign({cache:"no-store"},init||{}));var text=await response.text();var data=null;try{data=text?JSON.parse(text):null}catch(err){}if(!response.ok||(data&&data.ok===false)){throw new Error((data&&(data.error||data.message))||("HTTP "+response.status))}return data}
  function fileUrl(path){return "/api/system/fs/file?path="+encodeURIComponent(String(path||""))+"&t="+state.mediaToken}
  var MEDIA_TOOL_CONFIG={
    gif:{globalName:"CubicGifTools",methodName:"resizeGif",path:"/sd/apps/launcher/vendor/cubic-gif-tools.min.js",version:"1.25"},
    video:{globalName:"CubicVideoTools",methodName:"convertVideo",path:"/sd/apps/launcher/vendor/cubic-video-tools.js",version:"1.3.2"}
  };
  var mediaToolLoads={};
  var wifiScanPromise=null;
  function mediaToolReady(config){var tool=config&&window[config.globalName];return !!(tool&&typeof tool[config.methodName]==="function")}
  function mediaToolError(kind){return kind==="gif"?pickText("GIF 压缩组件加载失败，请重试","GIF converter failed to load; try again","GIF 変換ツールを読み込めません。再試行してください","GIF 壓縮元件載入失敗，請重試"):pickText("视频转换组件加载失败，请重试","Video converter failed to load; try again","動画変換ツールを読み込めません。再試行してください","影片轉換元件載入失敗，請重試")}
  function loadMediaTool(kind){
    var config=MEDIA_TOOL_CONFIG[kind];
    if(!config){return Promise.reject(new Error("Unknown media tool: "+kind))}
    if(mediaToolReady(config)){return Promise.resolve(window[config.globalName])}
    if(mediaToolLoads[kind]){return mediaToolLoads[kind]}
    mediaToolLoads[kind]=new Promise(function(resolve,reject){
      var script=document.createElement("script");
      var embedded=document.querySelector('script[type="application/x-cubic-media-tool"][data-media-tool="'+kind+'"]');
      var failed=function(){if(script.parentNode){script.parentNode.removeChild(script)}reject(new Error(mediaToolError(kind)))};
      var loaded=function(){if(mediaToolReady(config)){resolve(window[config.globalName])}else{failed()}};
      script.setAttribute("data-loaded-media-tool",kind);
      if(embedded){
        try{script.text=embedded.textContent||"";(document.head||document.documentElement).appendChild(script);loaded()}catch(err){failed()}
        return
      }
      script.async=true;
      script.src="/api/system/fs/file?path="+encodeURIComponent(config.path)+"&v="+encodeURIComponent(config.version);
      script.onload=loaded;
      script.onerror=failed;
      (document.head||document.documentElement).appendChild(script)
    }).catch(function(err){delete mediaToolLoads[kind];throw err});
    return mediaToolLoads[kind]
  }
  function formatBytes(value){var bytes=Number(value||0);if(bytes<1024){return bytes+" B"}if(bytes<1048576){return (bytes/1024).toFixed(bytes<10240?1:0)+" KB"}if(bytes<1073741824){return (bytes/1048576).toFixed(bytes<10485760?1:0)+" MB"}return (bytes/1073741824).toFixed(bytes<10737418240?1:0)+" GB"}
  function extension(name){var match=String(name||"").toLowerCase().match(/\.([^.]+)$/);return match?match[1]:""}
  function initials(name){var parts=String(name||"AP").trim().split(/[\s_-]+/).filter(Boolean);return (parts.length>1?parts[0][0]+parts[1][0]:parts[0].slice(0,2)).toUpperCase()}
  function versionParts(value){return String(value||"").match(/\d+/g)||[]}
  function versionAtLeast(value,minimum){var current=versionParts(value);var required=versionParts(minimum);var count=Math.max(current.length,required.length);for(var i=0;i<count;i+=1){var left=Number(current[i]||0);var right=Number(required[i]||0);if(left>right){return true}if(left<right){return false}}return true}
  function serviceFallbackRoute(id){var key=String(id||"").toLowerCase();return SERVICE_PAGE_FALLBACKS[key]||("/"+encodeURIComponent(String(id||""))+"/")}
  function servicePageRoute(value){var route=String(value||"");if(!route){return ""}return route.endsWith("/")?route:route+"/"}
  function wait(ms){return new Promise(function(resolve){window.setTimeout(resolve,ms)})}
  function pickText(zh,en,ja,zhTw){return state.language==="zh-CN"?zh:state.language==="ja"?ja:state.language==="zh-TW"?zhTw:en}
  function wifiDisconnectReason(message){var match=String(message||"").match(/disconnect reason\s+(\d+)/i);return match?Number(match[1]):null}
  function wifiPasswordError(wifi){var message=String(wifi&&wifi.last_error||"").trim();if(!message||wifi&&wifi.sta_connecting){return ""}var reason=wifiDisconnectReason(message);if(reason===8||reason===36){return ""}if(reason===15||reason===23||reason===202||reason===204){return pickText("密码错误","Incorrect password","パスワードが正しくありません","密碼錯誤")}return ""}
  function wifiTimeoutError(wifi){var text=pickText("连接超时，请确认热点可用后重试","Connection timed out; check the network and try again","接続がタイムアウトしました。ネットワークを確認して再試行してください","連線逾時，請確認熱點可用後再試");var reason=wifiDisconnectReason(wifi&&wifi.last_error);return reason!==null?text+" (disconnect reason "+reason+")":text}

  function applyLanguage(language,persist){state.language=normalizeLanguage(language);document.documentElement.lang=state.language;qa("[data-i18n]").forEach(function(node){node.textContent=t(node.getAttribute("data-i18n"))});qa("[data-i18n-placeholder]").forEach(function(node){node.placeholder=t(node.getAttribute("data-i18n-placeholder"))});qa("[data-i18n-aria]").forEach(function(node){node.setAttribute("aria-label",t(node.getAttribute("data-i18n-aria")))});qa("[data-language-select]").forEach(function(select){if(!select.querySelector('option[value="de"]')){select.add(new Option("Deutsch","de"))}var labels=state.language==="ja"?{"zh-CN":"中国語（簡体字）","zh-TW":"中国語（繁体字）",en:"English",de:"ドイツ語",ja:"日本語"}:{"zh-CN":"Chinese (Simplified)","zh-TW":"Chinese (Traditional)",en:"English",de:"Deutsch",ja:"Japanese"};if(state.language==="de"){labels["zh-CN"]="Chinesisch (vereinfacht)";labels["zh-TW"]="Chinesisch (traditionell)";labels.en="Englisch";labels.ja="Japanisch"}if(state.language!=="zh-CN"&&state.language!=="zh-TW"){Array.prototype.forEach.call(select.options,function(o){if(labels[o.value])o.textContent=labels[o.value]})}select.value=state.language});if(persist!==false){try{localStorage.setItem(LANGUAGE_KEY,state.language)}catch(err){}}renderMedia();renderAppsAndServices();syncWifiScanButton();syncWeatherLocation()}
  function setView(view){state.view=view==="wifi"?"wifi":"dashboard";qa("[data-view]").forEach(function(node){node.classList.toggle("hidden",node.getAttribute("data-view")!==state.view)});if(state.view==="dashboard"){setDashboardPage(state.page,false)}var hash=state.view==="wifi"?"wifi":state.page==="media"?"media":"dashboard";if(location.hash!=="#"+hash){history.replaceState(null,"","#"+hash)}window.scrollTo({top:0,behavior:"smooth"})}
  function setDashboardPage(page,updateHash){state.page=page==="media"?"media":"home";qa("[data-dashboard-page-panel]").forEach(function(panel){panel.classList.toggle("hidden",panel.getAttribute("data-dashboard-page-panel")!==state.page)});qa(".side-nav button[data-dashboard-page]").forEach(function(button){button.classList.toggle("active",button.getAttribute("data-dashboard-page")===state.page)});if(updateHash!==false){history.replaceState(null,"","#"+(state.page==="media"?"media":"dashboard"))}window.scrollTo({top:0,behavior:"smooth"});if(state.page==="media"&&!state.mediaLoaded){loadMedia(false)}if(state.page==="home"){checkFirmwareOnEntry()}}

  function wifiLevel(rssi){var value=Number(rssi);if(!Number.isFinite(value)){return 0}if(value>=-55){return 4}if(value>=-67){return 3}if(value>=-75){return 2}return 1}
  function wifiSignalSvg(level){return '<svg class="wifi-arc-signal signal-level-'+level+'" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path class="wifi-signal-high" d="M3.5 9.7a13.6 13.6 0 0 1 17 0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path class="wifi-signal-mid" d="M6.8 13.2a8.7 8.7 0 0 1 10.4 0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path class="wifi-signal-low" d="M10.1 16.8a3.8 3.8 0 0 1 3.8 0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><circle class="wifi-signal-dot" cx="12" cy="19.5" r="1.35" fill="currentColor"/></svg>'}
  function wifiSignalText(rssi){var level=wifiLevel(rssi);return state.language==="zh-CN"?(level>=4?"信号强":level===3?"信号良好":level===2?"信号一般":"信号较弱"):(level>=4?"Strong":level===3?"Good":level===2?"Fair":"Weak")}
  function syncWifiScanButton(){var button=q("#scanPreviewBtn");if(!button){return}var wifi=state.system&&state.system.wifi||{};var running=!!wifiScanPromise||!!wifi.scan_running;button.disabled=running;button.classList.toggle("scanning",running);button.setAttribute("aria-busy",running?"true":"false");var label=button.querySelector("span");if(label){label.textContent=running?pickText("扫描中...","Scanning...","スキャン中...","掃描中..."):t("scan")}}
  function wifiScanAlreadyRunning(error){return /scan\s+already\s+running/i.test(String(error&&error.message||error||""))}
  async function waitForWifiScanResult(){var attempts=Math.ceil(WIFI_SCAN_POLL_TIMEOUT_MS/WIFI_SCAN_POLL_INTERVAL_MS);var lastError=null;for(var attempt=0;attempt<attempts;attempt+=1){await wait(WIFI_SCAN_POLL_INTERVAL_MS);try{var next=await api("/api/system/state");lastError=null;state.system=next;state.lastStateRefresh=Date.now();renderSystem();if(!(next&&next.wifi&&next.wifi.scan_running)){return next}}catch(err){lastError=err}}if(lastError){throw lastError}throw new Error(pickText("Wi-Fi 扫描超时，请重试","Wi-Fi scan timed out; try again","Wi-Fi スキャンがタイムアウトしました。再試行してください","Wi-Fi 掃描逾時，請重試"))}
  async function performWifiScan(){var alreadyRunning=!!(state.system&&state.system.wifi&&state.system.wifi.scan_running);if(!alreadyRunning){try{state.system=await api("/api/system/wifi/scan",{method:"POST"});state.lastStateRefresh=Date.now();renderSystem()}catch(err){if(!wifiScanAlreadyRunning(err)){throw err}alreadyRunning=true}}if(alreadyRunning||(state.system&&state.system.wifi&&state.system.wifi.scan_running)){await waitForWifiScanResult()}renderSystem();q("#previewNetworkList").classList.remove("hidden");q("#previewWifiSelect").classList.add("open");q("#wifiSelectTrigger").setAttribute("aria-expanded","true")}
  async function requestWifiScan(){if(wifiScanPromise){return wifiScanPromise}wifiScanPromise=performWifiScan();syncWifiScanButton();try{return await wifiScanPromise}catch(err){showToast(err.message||String(err),true);return null}finally{wifiScanPromise=null;syncWifiScanButton()}}
  function closeWifiMenu(){q("#previewWifiSelect").classList.remove("open");q("#previewNetworkList").classList.add("hidden");q("#wifiSelectTrigger").setAttribute("aria-expanded","false")}
  function updateWifiTrigger(record){var trigger=q("#wifiSelectTrigger");var ssid=record&&record.ssid?record.ssid:(state.selectedSsid||"--");trigger.querySelector(".wifi-arc-signal").outerHTML=wifiSignalSvg(wifiLevel(record&&record.rssi));trigger.querySelector(".wifi-trigger-name").textContent=ssid;trigger.querySelector(".wifi-trigger-meta").textContent=(record&&record.connected?(state.language==="zh-CN"?"当前连接 · ":"Connected · "):"")+wifiSignalText(record&&record.rssi)}
  function renderWifiOptions(){var wifi=state.system&&state.system.wifi||{};var map=new Map();(Array.isArray(wifi.scans)?wifi.scans:[]).forEach(function(item){var ssid=String(item&&item.ssid||"").trim();if(!ssid){return}var prev=map.get(ssid);if(!prev||Number(item.rssi)>Number(prev.rssi)){map.set(ssid,item)}});if(wifi.sta_ssid){var connected=Object.assign({},map.get(wifi.sta_ssid)||{ssid:wifi.sta_ssid,rssi:wifi.sta_rssi,channel:0,bandwidth:""},{connected:true});map.set(wifi.sta_ssid,connected)}var records=Array.from(map.values()).sort(function(a,b){return (b.connected?1:0)-(a.connected?1:0)||Number(b.rssi||-999)-Number(a.rssi||-999)});if(!state.selectedSsid){state.selectedSsid=wifi.sta_ssid||records[0]&&records[0].ssid||""}var list=q("#previewNetworkList");list.innerHTML=records.map(function(item){var selected=item.ssid===state.selectedSsid;var secured=Number(item.auth||0)!==0;return '<button class="network-option'+(selected?' selected':'')+'" type="button" role="option" aria-selected="'+(selected?'true':'false')+'" data-network="'+escapeHtml(item.ssid)+'" data-rssi="'+Number(item.rssi||0)+'" data-channel="'+Number(item.channel||0)+'" data-bandwidth="'+escapeHtml(item.bandwidth||'')+'" data-secured="'+(secured?'true':'false')+'">'+wifiSignalSvg(wifiLevel(item.rssi))+'<span class="network-copy"><span class="network-name">'+escapeHtml(item.ssid)+'</span><span class="network-meta">'+escapeHtml((item.connected?(state.language==="zh-CN"?"当前连接 · ":"Connected · "):"")+wifiSignalText(item.rssi)+" · "+Number(item.rssi||0)+" dBm")+'</span></span><span class="network-tail">'+(secured?'<svg class="icon" viewBox="0 0 24 24"><rect x="6" y="10" width="12" height="9" rx="2"/><path d="M9 10V7a3 3 0 0 1 6 0v3"/></svg>':'')+'</span></button>'}).join("");var selectedRecord=records.find(function(item){return item.ssid===state.selectedSsid})||records[0];if(selectedRecord){state.selectedSsid=selectedRecord.ssid;updateWifiTrigger(selectedRecord);q("#passwordField").classList.toggle("hidden",Number(selectedRecord.auth||0)===0)}else{updateWifiTrigger(null)}}

  function localizedName(app){var base=app&&typeof app==="object"?app:{};var id=String(base.id||base.app_id||"").trim();var metadata=state.appMetadata.get(id)||{};var source=Object.assign({},base,metadata);var keys=state.language==="zh-CN"?["name_zh_cn","name_zh","name_cn"]:state.language==="zh-TW"?["name_zh_tw","name_zh_hant","name_tw"]:state.language==="ja"?["name_ja","name_jp","name_en"]:state.language==="de"?["name_de","name_en"]:["name_en","name_en_us"];for(var i=0;i<keys.length;i+=1){if(source[keys[i]]){return String(source[keys[i]]).trim()}}if(source.name&&typeof source.name==="object"){var objectKeys=state.language==="zh-CN"?["zh-CN","zh_cn","zh","cn"]:state.language==="zh-TW"?["zh-TW","zh_tw","zh-Hant","zh_hant","tw"]:state.language==="ja"?["ja","jp"]:["en","en-US","en_us"];for(var j=0;j<objectKeys.length;j+=1){if(source.name[objectKeys[j]]){return String(source.name[objectKeys[j]]).trim()}}}var english=String(source.name_en||"").trim();if(english){return english}var raw=typeof source.name==="string"?source.name.trim():"";if((state.language==="en"||state.language==="de"||state.language==="ja")&&/[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]/.test(raw)){return id||"App"}return raw||id||"App"}
  function openLabel(){if(state.language==="de")return "Öffnen";return state.language==="zh-CN"?"打开":state.language==="ja"?"開く":state.language==="zh-TW"?"開啟":"Open"}
  function appPageLabel(){return pickText("应用页面","App page","アプリページ","應用頁面")}
  function exitAppLabel(){return pickText("退出应用","Exit app","アプリを終了","退出應用")}
  function parseAppInfoText(text){var info={};String(text||"").replace(/^\uFEFF/,"").split(/\r?\n/).forEach(function(line){var trimmed=line.trim();if(!trimmed||trimmed[0]==="#"||trimmed[0]===";"){return}var split=trimmed.indexOf("=");if(split<=0){return}var key=trimmed.slice(0,split).trim();var value=trimmed.slice(split+1).trim();if(key){info[key]=value}});return info}
  async function readInstalledAppMetadata(appId){try{var path="/sd/apps/"+appId+"/app.info";var response=await fetch("/api/system/fs/file?path="+encodeURIComponent(path),{cache:"no-store"});if(!response.ok){return {}}return parseAppInfoText(await response.text())}catch(err){return {}}}
  async function loadInstalledAppMetadata(installed){var ids=(Array.isArray(installed)?installed:[]).map(function(app){return String(app&&app.id||"").trim()}).filter(function(id){return id&&id!=="launcher"&&!state.appMetadata.has(id)&&!state.appMetadataPending.has(id)});if(!ids.length||state.appMetadataPromise){return state.appMetadataPromise}ids.forEach(function(id){state.appMetadataPending.add(id)});state.appMetadataPromise=(async function(){for(var offset=0;offset<ids.length;offset+=3){var batch=ids.slice(offset,offset+3);var values=await Promise.all(batch.map(readInstalledAppMetadata));batch.forEach(function(id,index){state.appMetadata.set(id,values[index]||{});state.appMetadataPending.delete(id)})}state.appRenderSignature="";state.serviceRenderSignature="";state.autostartSignature="";renderAppsAndServices()})();try{return await state.appMetadataPromise}finally{ids.forEach(function(id){state.appMetadataPending.delete(id)});state.appMetadataPromise=null}}
  function appRuntimeActions(appId,running,currentRoute){if(!running){return '<button class="launch-btn" type="button" data-launch-app="'+escapeHtml(appId)+'">'+escapeHtml(openLabel())+'</button>'}return (currentRoute?'<button class="launch-btn current" type="button" data-app-page="'+escapeHtml(currentRoute)+'">'+escapeHtml(appPageLabel())+'</button>':"")+'<button class="launch-btn exit-app" type="button" data-exit-app="'+escapeHtml(appId)+'">'+escapeHtml(exitAppLabel())+'</button>'}
  function updateAppRuntimeState(apps,currentId,currentRoute){var available=new Set(apps.map(function(app){return String(app.id||"")}));qa("#deviceAppList .app-row[data-app-id]").forEach(function(row){var id=String(row.getAttribute("data-app-id")||"");if(!available.has(id)){return}var running=id===currentId;row.classList.toggle("current",running);var meta=row.querySelector("[data-app-meta]");var metaText=id+(running?" · "+t("running"):"");if(meta&&meta.textContent!==metaText){meta.textContent=metaText}var actions=row.querySelector(".app-row-actions");var actionSignature=(running?"running":"idle")+"|"+(running?currentRoute:"")+"|"+state.language;if(actions&&actions.dataset.runtimeSignature!==actionSignature){actions.innerHTML=appRuntimeActions(id,running,currentRoute);actions.dataset.runtimeSignature=actionSignature}})}
  function renderAppsAndServices(){
    if(!state.system){return}
    var installed=Array.isArray(state.system.installed_apps)?state.system.installed_apps:[];
    loadInstalledAppMetadata(installed).catch(function(){});
    var apps=installed.filter(function(item){return String(item.kind||"app").toLowerCase()!=="service"&&item.id!=="launcher"});
    var services=installed.filter(function(item){return String(item.kind||"").toLowerCase()==="service"});
    var current=state.system.current_app||null;
    var currentId=String(current&&current.id||"");
    var currentRoute=state.system.current_webui?servicePageRoute(state.system.current_route_base||""):"";
    var runtimeById=new Map((state.services||[]).map(function(item){return [String(item.id||""),item]}));
    q("#currentAppName").textContent=current?localizedName(current):t("launcher");
    q("#currentAppState").textContent=t("running");
    q("#currentPageName").textContent=currentRoute||t("mainPage");
    q("#availableAppCount").textContent=String(apps.length);
    q("#deviceAppCount").textContent=String(apps.length);
    var appList=q("#deviceAppList");
    var appSignature=state.language+"|"+apps.map(function(app){return [app.id,localizedName(app),app.version].join(":")}).join("|");
    if(appSignature!==state.appRenderSignature){
      appList.innerHTML=apps.length?apps.map(function(app){var name=localizedName(app);var icon=fileUrl("/sd/apps/"+app.id+"/main.png");return '<div class="app-row" data-app-id="'+escapeHtml(app.id)+'"><span class="app-icon"><span>'+escapeHtml(initials(name))+'</span><img src="'+escapeHtml(icon)+'" alt="" loading="lazy" onload="this.previousElementSibling.style.display=\'none\'" onerror="this.remove()"></span><span class="app-copy"><strong>'+escapeHtml(name)+'</strong><span data-app-meta>'+escapeHtml(app.id)+'</span></span><span class="app-row-actions"></span></div>'}).join(""):'<div class="media-empty-state"><div><strong>'+(state.language==="zh-CN"?"暂无应用":"No apps")+'</strong></div></div>';
      state.appRenderSignature=appSignature;
    }
    updateAppRuntimeState(apps,currentId,currentRoute);
    var serviceList=q("#deviceServiceList");
    var serviceSignature=state.language+"|"+state.serviceControlSupported+"|"+services.map(function(service){var runtime=runtimeById.get(String(service.id||""));return [service.id,service.name,service.version,runtime&&runtime.running,runtime&&runtime.route_base,!!state.serviceBusy[String(service.id||"")]].join(":")}).join("|");
    if(serviceSignature!==state.serviceRenderSignature){serviceList.innerHTML=services.length?services.map(function(service){
      var runtime=runtimeById.get(String(service.id||""));
      var supported=state.serviceControlSupported;
      var running=supported?!!(runtime&&runtime.running):true;
      var busy=!!state.serviceBusy[String(service.id||"")];
      var route=servicePageRoute(runtime&&runtime.route_base||(supported?"":serviceFallbackRoute(service.id)));
      var pageDisabled=!route||(supported&&!running);
      var toggle=supported?'<button class="service-toggle '+(running?'stop':'start')+'" type="button" data-service-action="'+(running?'stop':'start')+'" data-service-id="'+escapeHtml(service.id)+'" '+(busy?'disabled':'')+'>'+escapeHtml(busy?(running?t("stoppingService"):t("startingService")):(running?t("stopService"):t("startService")))+'</button>':"";
      return '<div class="service-item '+(running?'running':'stopped')+'"><div class="service-item-head"><span class="service-title"><span class="mini-dot"></span><strong>'+escapeHtml(localizedName(service))+'</strong></span><span class="service-state '+(running?'running':'stopped')+'">'+escapeHtml(running?t("running"):t("stopped"))+'</span></div><p>'+escapeHtml(service.id)+(service.version?' · v'+escapeHtml(service.version):'')+'</p><div class="service-actions '+(supported?'':'legacy')+'">'+toggle+'<button class="service-page" type="button" data-service-page="'+escapeHtml(route)+'" '+(pageDisabled?'disabled':'')+'>'+escapeHtml(t("enterServicePage"))+'</button></div></div>';
    }).join(""):'<div class="media-empty-state"><div><strong>'+(state.language==="zh-CN"?"暂无服务":"No services")+'</strong></div></div>';state.serviceRenderSignature=serviceSignature}
    populateAutostart(apps)
  }
  function populateAutostart(apps){var select=q("#autostartPreview");if(!select){return}var current=state.autostartSelection||"";var signature=state.language+"|"+current+"|"+apps.map(function(app){return app.id+":"+localizedName(app)}).join("|");if(signature===state.autostartSignature){return}select.innerHTML='<option value="">'+escapeHtml(t("disableAutostart"))+'</option>'+apps.map(function(app){return '<option value="'+escapeHtml(app.id)+'">'+escapeHtml(localizedName(app))+'</option>'}).join("");select.value=current;state.autostartSignature=signature}
  function renderSystem(){if(!state.system){return}var wifi=state.system.wifi||{};var connected=!!wifi.sta_connected;q("#networkSsid").textContent=wifi.sta_ssid||"--";q("#networkIp").textContent=wifi.sta_ip||wifi.ap_ip||"--";q("#sidebarIp").textContent=wifi.sta_ip||wifi.ap_ip||"--";q("#sidebarMdns").textContent=wifi.mdns||"--";var chip=q("#networkStateChip");chip.textContent=connected?t("online"):(state.language==="zh-CN"?"离线":"Offline");chip.classList.toggle("online",connected);renderWifiOptions();syncWifiScanButton();if(wifi.scan_running&&!wifiScanPromise){requestWifiScan()}renderAppsAndServices();renderFirmware(state.system.firmware_update||{})}
  async function refreshServiceRuntime(){if(!state.serviceControlSupported){state.services=[];renderAppsAndServices();return []}var data=await api("/api/system/services");state.services=Array.isArray(data&&data.services)?data.services:[];renderAppsAndServices();return state.services}
  async function refreshState(silent){if(state.refreshPromise){return state.refreshPromise}state.refreshPromise=(async function(){try{state.system=await api("/api/system/state");state.lastStateRefresh=Date.now();var fw=state.system&&state.system.firmware_update||{};state.serviceControlSupported=versionAtLeast(fw.current_version,MIN_SERVICE_CONTROL_VERSION);if(state.serviceControlSupported){try{await refreshServiceRuntime()}catch(serviceError){}}else{state.services=[]}renderSystem();syncFirmwarePolling(fw);if(!silent){showToast(state.language==="zh-CN"?"设备状态已刷新":"Device state refreshed")};return state.system}catch(err){if(!silent){showToast(err.message,true)}return null}})();try{return await state.refreshPromise}finally{state.refreshPromise=null}}
  function refreshStateIfStale(){if(document.visibilityState==="hidden"){return}if(Date.now()-state.lastStateRefresh<15000){return}refreshState(true)}
  function handlePageShow(event){if(event&&event.persisted){state.lastStateRefresh=0;refreshState(true)}}
  async function controlService(serviceId,action){var id=String(serviceId||"");if(!id||!state.serviceControlSupported){return}state.serviceBusy[id]=true;renderAppsAndServices();try{await api("/api/system/services/"+action+"?id="+encodeURIComponent(id),{method:"POST"});var wanted=action==="start";for(var attempt=0;attempt<8;attempt+=1){await wait(250);var services=await refreshServiceRuntime();var current=services.find(function(item){return String(item.id||"")===id});if(!!(current&&current.running)===wanted){break}}showToast(action==="start"?t("startingService"):t("stoppingService"))}catch(err){showToast(err.message,true)}finally{delete state.serviceBusy[id];renderAppsAndServices()}}


  var settingsWriteQueue=Promise.resolve();
  var volumeSaveRequest=0;
  function normalizeVolume(value){var number=Number(value);return value==null||value===""||!Number.isFinite(number)?25:Math.max(0,Math.min(100,Math.round(number)))}
  function renderVolume(value){var volume=normalizeVolume(value);q("#volumePreview").value=String(volume);q("#volumePreviewValue").textContent=volume+"%"}
  function persistSettings(patch){
    var pending=settingsWriteQueue.catch(function(){}).then(async function(){
      var response=await fetch("/api/system/fs/file?path="+encodeURIComponent(SETTINGS_PATH),{cache:"no-store"});
      var latest={};
      if(response.ok){latest=await response.json();if(!latest||typeof latest!=="object"||Array.isArray(latest)){throw new Error("Invalid settings JSON")}}
      else if(response.status!==404){throw new Error("HTTP "+response.status)}
      var payload=Object.assign({},latest,patch);
      await api("/api/system/fs/upload?path="+encodeURIComponent(SETTINGS_PATH),{method:"PUT",headers:{"Content-Type":"application/json; charset=utf-8"},body:JSON.stringify(payload,null,2)});
      state.settings=payload;
      return payload;
    });
    settingsWriteQueue=pending;
    return pending;
  }
  var brightnessSaveTimer=0;
  async function saveBrightness(){
    window.clearTimeout(brightnessSaveTimer);brightnessSaveTimer=0;
    var value=Number(q("#brightnessPreview").value);
    try{
      await persistSettings({brightness:value});
      if(Number(q("#brightnessPreview").value)===value)showToast(t("savedOnDevice"));
    }catch(err){showToast(err.message,true)}
  }
  function bindBrightnessSettings(){
    q("#brightnessPreview").addEventListener("input",function(){
      window.clearTimeout(brightnessSaveTimer);
      brightnessSaveTimer=window.setTimeout(saveBrightness,500);
    });
    q("#brightnessPreview").addEventListener("change",saveBrightness);
  }
  var volumeTimer=0,volumePollTimer=0,volumeSending=false,volumeDesired=null,volumeDragging=false,volumeConfirm=false,volumeLastError="";
  var VOLUME_STATUS={
    "zh-CN":{unsupported:"固件不支持统一音量，请升级固件",saving:"音量已应用，正在保存",unavailable:"音量接口暂不可用"},
    "zh-TW":{unsupported:"韌體不支援統一音量，請更新韌體",saving:"音量已套用，正在儲存",unavailable:"音量介面暫時無法使用"},
    en:{unsupported:"Update firmware to enable master volume",saving:"Volume applied; saving",unavailable:"Volume API unavailable"},
    de:{unsupported:"Firmware für die Gesamtlautstärke aktualisieren",saving:"Lautstärke geändert; wird gespeichert",unavailable:"Lautstärke-Schnittstelle nicht verfügbar"},
    ja:{unsupported:"音量の一括調整にはファームウェアの更新が必要です",saving:"音量を変更しました。保存中",unavailable:"音量設定に接続できません"}
  };
  Object.keys(VOLUME_STATUS).forEach(function(lang){if(COPY[lang])COPY[lang].volumeUpdateHint=VOLUME_STATUS[lang].unsupported});
  function volumeText(key){return (VOLUME_STATUS[state.language]||VOLUME_STATUS.en)[key]}
  async function volumeRequest(method,value){
    var url="/audio/api/settings"+(method==="POST"?"?volume="+encodeURIComponent(value):"");
    var response=await fetch(url,{method:method,cache:"no-store"});
    if(!response.ok){var error=new Error("HTTP "+response.status);error.status=response.status;throw error}
    var data=await response.json();
    if(!data||data.ok!==true||data.api_version!==1||typeof data.volume!=="number"||data.volume<0||data.volume>100){throw new Error("Invalid volume response")}
    return data;
  }
  function acceptVolume(data){
    state.volumeSupported=true;state.volume=data.volume;
    q("#volumeUpdateHint").textContent=data.error||(data.pending?volumeText("saving"):t("savedOnDevice"));
    q("#volumePreview").disabled=false;q("#volumePreview").title="";
    if(!volumeDragging&&!volumeSending&&!volumeTimer&&volumeDesired===null)renderVolume(data.volume);
    if(data.error){if(data.error!==volumeLastError)showToast(data.error,true);volumeLastError=data.error}
    else {volumeLastError="";if(volumeConfirm&&data.saved&&volumeDesired===null&&data.volume===normalizeVolume(q("#volumePreview").value)){volumeConfirm=false;showToast(t("savedOnDevice"))}}
  }
  async function loadVolume(){
    var request=volumeSaveRequest;
    try{var data=await volumeRequest("GET");if(request===volumeSaveRequest)acceptVolume(data)}
    catch(err){
      if(request!==volumeSaveRequest)return;
      q("#volumePreview").disabled=true;
      if(err.status===404||err.status===501){
        state.volumeSupported=false;renderVolume(state.settings.volume);q("#volumePreview").title=volumeText("unsupported");
        q("#volumeUpdateHint").textContent=volumeText("unsupported");
      }else{
        state.volumeSupported=null;q("#volumePreview").title=volumeText("unavailable");
        q("#volumeUpdateHint").textContent=volumeText("unavailable");
        if(volumeLastError!==err.message)showToast(volumeText("unavailable")+": "+err.message,true);
        volumeLastError=err.message;
      }
    }
  }
  async function saveVolume(){
    if(state.volumeSupported!==true)return;
    ++volumeSaveRequest;
    volumeDesired=normalizeVolume(q("#volumePreview").value);
    if(volumeSending)return;
    volumeSending=true;
    try{
      while(volumeDesired!==null){
        var value=volumeDesired;volumeDesired=null;
        try{
          var data=await volumeRequest("POST",value);
          volumeConfirm=true;acceptVolume(data);
          if(data.pending&&!data.error)showToast(volumeText("saving"));
        }catch(err){showToast(err.message,true);if(volumeDesired===null&&!volumeDragging)renderVolume(state.volume)}
      }
    }finally{volumeSending=false}
  }
  function bindVolumeSettings(){
    q("#volumePreview").disabled=true;
    q("#volumePreview").addEventListener("input",function(){
      if(state.volumeSupported!==true)return;
      volumeDragging=true;renderVolume(this.value);
      if(!volumeTimer)volumeTimer=window.setTimeout(function(){volumeTimer=0;saveVolume()},100);
    });
    q("#volumePreview").addEventListener("change",function(){
      volumeDragging=false;window.clearTimeout(volumeTimer);volumeTimer=0;return saveVolume();
    });
    volumePollTimer=window.setInterval(function(){
      if(state.volumeSupported!==false&&!document.hidden&&!volumeSending&&!volumeDragging&&!volumeTimer)loadVolume();
    },1000);
    window.addEventListener("pagehide",function(){window.clearTimeout(volumeTimer);window.clearInterval(volumePollTimer)});
  }

  async function readSettings(){try{var response=await fetch("/api/system/fs/file?path="+encodeURIComponent(SETTINGS_PATH),{cache:"no-store"});if(!response.ok){throw new Error("HTTP "+response.status)}return await response.json()}catch(err){return {}}}
  function weatherAddress(settings){
    return String(settings.weather_address!=null?settings.weather_address:settings.weatherAddress||"").trim();
  }
  function renderGeneralSettings(settings){
    q("#timeFormatPreview").value=normalizeTimeFormat(settings.time_format);
    q("#temperatureUnitPreview").value=settings.temperature_unit==="F"?"F":"C";
    q("#timezonePreview").value=String(settings.timezone||"CST-8");
    q("#weatherLocationPreview").value=weatherAddress(settings);
    syncWeatherLocation();
    q("#apModePreview").value=settings.ap_enabled===false?"false":"true";
    q("#brightnessPreview").value=String(Math.max(1,Math.min(100,Number(settings.brightness||80))));
    q("#brightnessPreviewValue").textContent=q("#brightnessPreview").value+"%";
    state.autostartSelection=String(settings.autostart_app_id||"");
    q("#autostartPreview").value=state.autostartSelection;
  }
  async function loadSettings(){
    state.settings=await readSettings();
    var stored="";
    try{stored=localStorage.getItem(LANGUAGE_KEY)||""}catch(err){}
    var language=stored||state.settings.language||((typeof navigator!=="undefined"&&navigator.language)||"en");
    applyLanguage(language,false);
    renderGeneralSettings(state.settings);
    await loadVolume();
    renderAppsAndServices();
  }
  async function saveSettings(patch){
    try{
      await persistSettings(patch);
      showToast(t("savedOnDevice"));
    }catch(err){
      showToast(err.message,true);
      return false;
    }
    return true;
  }
  function bindGeneralSettings(){
    qa("[data-language-select]").forEach(function(select){
      select.addEventListener("change",function(){
        applyLanguage(this.value,true);
        return saveSettings({language:state.language});
      });
    });
    q("#timezonePreview").addEventListener("change",function(){return saveSettings({timezone:this.value})});
    q("#temperatureUnitPreview").addEventListener("change",function(){return saveSettings({temperature_unit:this.value})});
    q("#timeFormatPreview").addEventListener("change",function(){return saveSettings({time_format:normalizeTimeFormat(this.value)})});
    q("#apModePreview").addEventListener("change",function(){return saveSettings({ap_enabled:this.value==="true"})});
    q("#autostartPreview").addEventListener("change",function(){
      state.autostartSelection=this.value;
      return saveSettings({autostart_enabled:!!this.value,autostart_app_id:this.value});
    });
    q("#restorePreview").addEventListener("click",restoreSettings);
    bindWeatherEditor();
  }
  function restoreSettings(){
    window.clearTimeout(brightnessSaveTimer);brightnessSaveTimer=0;
    window.clearTimeout(state.brightnessTimer);
    if(state.volumeSupported===true){renderVolume(25);saveVolume()}
    var defaults={time_format:"24",temperature_unit:"C",timezone:"CST-8",weather_address:"",
      ap_enabled:true,brightness:80,autostart_enabled:false,autostart_app_id:""};
    renderGeneralSettings(defaults);
    fetch("/display/api/settings?brightness="+defaults.brightness,{method:"POST",cache:"no-store"}).catch(function(err){showToast(err.message,true)});
    return saveSettings(defaults);
  }

  function normalizeTimeFormat(value){return value==="12"||value===12?"12":"24"}
  var TIME_FORMAT_COPY={
    "zh-CN":{timeFormat:"时间格式",timeFormat24:"24 小时制",timeFormat12:"12 小时制（AM/PM）"},
    "zh-TW":{timeFormat:"時間格式",timeFormat24:"24 小時制",timeFormat12:"12 小時制（AM/PM）"},
    en:{timeFormat:"Time format",timeFormat24:"24-hour",timeFormat12:"12-hour (AM/PM)"},
    de:{timeFormat:"Zeitformat",timeFormat24:"24 Stunden",timeFormat12:"12 Stunden (AM/PM)"},
    ja:{timeFormat:"時刻表示",timeFormat24:"24時間制",timeFormat12:"12時間制（AM/PM）"}
  };
  Object.keys(TIME_FORMAT_COPY).forEach(function(lang){Object.assign(COPY[lang],TIME_FORMAT_COPY[lang])});

  var WEATHER_EDITOR_COPY={
    "zh-CN":{editWeather:"编辑",weatherUnset:"未设置"},
    "zh-TW":{editWeather:"編輯",weatherUnset:"未設定"},
    en:{editWeather:"Edit",weatherUnset:"Not set"},
    de:{editWeather:"Bearbeiten",weatherUnset:"Nicht festgelegt"},
    ja:{editWeather:"編集",weatherUnset:"未設定"}
  };
  Object.keys(WEATHER_EDITOR_COPY).forEach(function(lang){Object.assign(COPY[lang],WEATHER_EDITOR_COPY[lang])});
  function syncWeatherLocation(){
    var input=q("#weatherLocationPreview"),summary=q("#weatherLocationValue");
    if(input&&summary){summary.textContent=input.value.trim()||t("weatherUnset")}
  }
  function bindWeatherEditor(){
    var input=q("#weatherLocationPreview"),button=q("#weatherLocationEdit");
    if(!input||!button){return}
    var before="",editing=false;
    async function close(cancel,returnFocus){
      if(!editing){return}
      editing=false;
      var value=cancel?before:input.value.trim();
      input.value=value;
      input.type="hidden";
      button.classList.remove("hidden");
      syncWeatherLocation();
      if(returnFocus){button.focus({preventScroll:true})}
      if(cancel||value===before){return}
      var saved=await saveSettings({weather_address:value});
      if(!saved&&!editing&&input.value===value){
        input.value=weatherAddress(state.settings);
        syncWeatherLocation();
      }
    }
    button.addEventListener("click",function(){
      before=input.value;editing=true;
      button.classList.add("hidden");
      input.type="text";
      input.focus({preventScroll:true});
    });
    input.addEventListener("blur",function(){return close(false,false)});
    input.addEventListener("keydown",function(event){
      if(event.isComposing||event.keyCode===229){return}
      if(event.key==="Escape"||event.key==="Enter"){event.preventDefault();return close(event.key==="Escape",true)}
    });
    window.addEventListener("pagehide",function(){return close(false,false)});
    syncWeatherLocation();
  }

  function normalizeLedColor(value){var text=String(value||"").trim();if(/^[0-9a-f]{6}$/i.test(text)){text="#"+text}return /^#[0-9a-f]{6}$/i.test(text)?text.toUpperCase():""}
  function ledColorValues(color,brightness){var hex=normalizeLedColor(color)||"#000000";var level=Math.max(0,Math.min(100,Number(brightness||0)))/100;var red=parseInt(hex.slice(1,3),16);var green=parseInt(hex.slice(3,5),16);var blue=parseInt(hex.slice(5,7),16);var scaledRed=Math.round(red*level);var scaledGreen=Math.round(green*level);var scaledBlue=Math.round(blue*level);var channelHex=function(value){return ("0"+value.toString(16)).slice(-2)};return {red:red,green:green,blue:blue,scaled:"rgb("+scaledRed+","+scaledGreen+","+scaledBlue+")",scaledHex:("#"+channelHex(scaledRed)+channelHex(scaledGreen)+channelHex(scaledBlue)).toUpperCase(),glow:"rgba("+red+","+green+","+blue+","+(level*.72).toFixed(2)+")"}}
  function updateLedEditorPreview(){var input=q("#ledColorHex");var color=normalizeLedColor(input.value);var brightness=Math.max(0,Math.min(100,Number(q("#ledBrightness").value||0)));var valid=!!color;input.classList.toggle("invalid",!valid);q("#ledApplyButton").disabled=!valid||state.ledBusy;q("#ledBrightnessValue").textContent=brightness+"%";if(!valid){return false}q("#ledColorPicker").value=color.toLowerCase();var values=ledColorValues(color,brightness);var lamp=q("#ledPreviewLamp");lamp.style.backgroundColor=values.scaled;lamp.style.boxShadow="0 0 0 9px rgba(255,255,255,.05),0 0 30px "+values.glow;qa("[data-led-color]").forEach(function(button){button.classList.toggle("selected",normalizeLedColor(button.getAttribute("data-led-color"))===color)});return true}
  function setLedEditor(color,brightness){state.ledColor=normalizeLedColor(color)||"#3C0500";state.ledBrightness=Math.max(0,Math.min(100,Math.round(Number(brightness==null?100:brightness))));q("#ledColorHex").value=state.ledColor;q("#ledColorPicker").value=state.ledColor.toLowerCase();q("#ledBrightness").value=String(state.ledBrightness);q("#ledDialogError").textContent="";updateLedEditorPreview()}
  function updateLedSummary(color,brightness){var normalized=normalizeLedColor(color)||state.ledColor;var level=Math.max(0,Math.min(100,Math.round(Number(brightness==null?state.ledBrightness:brightness))));state.ledColor=normalized;state.ledBrightness=level;var values=ledColorValues(normalized,level);q("#ledSummarySwatch").style.backgroundColor=values.scaled;q("#ledSettingsSummary").textContent=normalized+" · "+level+"%";var label=q("#ledSettingsLabel");label.setAttribute("data-i18n","indicatorLight");label.textContent=t("indicatorLight")}
  function closeLedSettings(){var modal=q("#ledSettingsModal");modal.classList.add("hidden");modal.setAttribute("aria-hidden","true");document.body.classList.remove("led-modal-open");q("#ledDialogError").textContent="";var focus=state.ledReturnFocus;state.ledReturnFocus=null;if(focus&&typeof focus.focus==="function"){focus.focus()}}
  function markLedUnsupported(){state.ledSupported=false;q("#ledSettingField").classList.add("hidden");q("#ledSettingsButton").disabled=true;q("#ledUnsupported").classList.add("hidden")}
  function revealLedSettings(color,brightness){state.ledSupported=true;q("#ledSettingField").classList.remove("hidden");q("#ledUnsupported").classList.add("hidden");q("#ledSettingsButton").disabled=false;updateLedSummary(color,brightness)}
  async function readLedState(){var response=await fetch("/display/api/led",{cache:"no-store"});var text=await response.text();var data=null;try{data=text?JSON.parse(text):null}catch(parseError){}if(!response.ok||(data&&data.ok===false)){var error=new Error((data&&(data.error||data.message))||("HTTP "+response.status));error.status=response.status;throw error}var color=normalizeLedColor(data&&(data.color||data.led));var brightness=Number(data&&(data.brightness!=null?data.brightness:data.led_brightness));if(!color||!Number.isFinite(brightness)){var invalid=new Error("Invalid LED state");invalid.status=response.status;throw invalid}return {color:color,brightness:Math.max(0,Math.min(100,Math.round(brightness)))}}
  async function probeLedSupport(){if(state.ledBusy||state.ledSupported!==null){return}state.ledBusy=true;try{var led=await readLedState();revealLedSettings(led.color,led.brightness)}catch(err){markLedUnsupported()}finally{state.ledBusy=false}}
  async function openLedSettings(){if(state.ledBusy||state.ledSupported!==true){return}var button=q("#ledSettingsButton");var action=q("#ledSettingsAction");state.ledBusy=true;state.ledReturnFocus=button;button.disabled=true;button.setAttribute("aria-busy","true");action.textContent=t("ledLoading");try{var led=await readLedState();revealLedSettings(led.color,led.brightness);setLedEditor(led.color,led.brightness);var modal=q("#ledSettingsModal");modal.classList.remove("hidden");modal.setAttribute("aria-hidden","false");document.body.classList.add("led-modal-open");window.setTimeout(function(){q("#ledColorPicker").focus()},0)}catch(err){markLedUnsupported()}finally{state.ledBusy=false;button.removeAttribute("aria-busy");if(state.ledSupported===true){button.disabled=false}action.textContent=t("configure");if(!q("#ledSettingsModal").classList.contains("hidden")){updateLedEditorPreview()}}}
  async function applyLedSettings(){if(state.ledBusy||!updateLedEditorPreview()){q("#ledDialogError").textContent=t("ledInvalid");return}var color=normalizeLedColor(q("#ledColorHex").value);var brightness=Math.max(0,Math.min(100,Math.round(Number(q("#ledBrightness").value||0))));var appliedColor=ledColorValues(color,brightness).scaledHex;var button=q("#ledApplyButton");state.ledBusy=true;button.disabled=true;q("#ledDialogError").textContent="";try{var data=await api("/display/api/led?color="+encodeURIComponent(appliedColor),{method:"POST"});var savedColor=normalizeLedColor(data&&(data.color||data.led))||appliedColor;updateLedSummary(savedColor,100);closeLedSettings();showToast(t("ledUpdated"))}catch(err){q("#ledDialogError").textContent=err.message||String(err)}finally{state.ledBusy=false;if(!q("#ledSettingsModal").classList.contains("hidden")){button.disabled=false;updateLedEditorPreview()}}}
  function bindLedSettings(){q("#ledSettingsButton").addEventListener("click",openLedSettings);q("#ledColorPicker").addEventListener("input",function(){q("#ledColorHex").value=String(this.value||"").toUpperCase();q("#ledDialogError").textContent="";updateLedEditorPreview()});q("#ledColorHex").addEventListener("input",function(){this.value=String(this.value||"").toUpperCase();q("#ledDialogError").textContent="";updateLedEditorPreview()});q("#ledColorHex").addEventListener("blur",function(){var color=normalizeLedColor(this.value);if(color){this.value=color;updateLedEditorPreview()}});q("#ledBrightness").addEventListener("input",updateLedEditorPreview);q("#ledPresets").addEventListener("click",function(event){var preset=event.target.closest("[data-led-color]");if(!preset){return}q("#ledColorHex").value=normalizeLedColor(preset.getAttribute("data-led-color"));q("#ledDialogError").textContent="";updateLedEditorPreview()});q("#ledCancelButton").addEventListener("click",closeLedSettings);q("#ledApplyButton").addEventListener("click",applyLedSettings);q("#ledSettingsModal").addEventListener("click",function(event){if(event.target===this){closeLedSettings()}});document.addEventListener("keydown",function(event){if(event.key==="Escape"&&!q("#ledSettingsModal").classList.contains("hidden")){closeLedSettings()}})}

  function firmwareActive(fw){return !!fw.active||state.firmwareBusy||fw.phase==="rebooting"}
  function renderFirmware(fw){
    q("#firmwareCurrentPreview").textContent=fw.current_version?"v"+fw.current_version:"--";
    q("#firmwareLatestPreview").textContent=fw.latest_version?"v"+fw.latest_version:(fw.current_version?"v"+fw.current_version:"--");
    var active=firmwareActive(fw);
    var badge=q("#updateBadge");
    var note=q("#updateNote span");
    var checking=state.firmwareChecking;
    var error=state.firmwareCheckError;
    badge.classList.toggle("online",active||(!checking&&!error&&fw.phase!=="error"));
    if(active){
      badge.textContent=(fw.phase==="rebooting"?(state.language==="zh-CN"?"正在重启 ":"Rebooting "):(state.language==="zh-CN"?"更新中 ":"Updating "))+Math.round(Number(fw.percent||0))+"%";
      note.textContent=badge.textContent;
    }else if(checking){
      badge.textContent=state.language==="de"?"Suche läuft…":pickText("检查中…","Checking…","確認中…","檢查中…");
      note.textContent=badge.textContent;
    }else if(error){
      badge.textContent=state.language==="de"?"Prüfung fehlgeschlagen":pickText("检查失败","Check failed","確認に失敗しました","檢查失敗");
      note.textContent=error;
    }else if(fw.phase==="error"){
      badge.textContent=state.language==="zh-CN"?"更新失败":"Update failed";
      note.textContent=String(fw.error||"");
    }else if(fw.update_available){
      badge.textContent=state.language==="zh-CN"?"发现新版本":"Update available";
      note.textContent=fw.notes||(state.language==="zh-CN"?"有新固件可安装。":"A new firmware is available.");
    }else{
      badge.textContent=t("upToDate");
      note.textContent=t("upToDateLong");
    }
    q("#checkUpdatePreview").disabled=active||checking;
    q("#installUpdatePreview").disabled=active||checking||!fw.update_available;
  }
  function stopFirmwarePolling(){window.clearTimeout(state.firmwarePollTimer);state.firmwarePollTimer=0}
  function scheduleFirmwarePolling(delay){if(document.visibilityState==="hidden"||state.firmwarePollTimer||state.firmwarePollRunning){return}var fw=state.system&&state.system.firmware_update||{};if(!fw.active){return}state.firmwarePollTimer=window.setTimeout(pollFirmwareUpdate,Math.max(0,Number(delay==null?1000:delay)))}
  function syncFirmwarePolling(fw){if(fw&&fw.active){scheduleFirmwarePolling(1000)}else{stopFirmwarePolling()}}
  async function pollFirmwareUpdate(){state.firmwarePollTimer=0;if(document.visibilityState==="hidden"||state.firmwarePollRunning){return}var current=state.system&&state.system.firmware_update||{};if(!current.active){return}state.firmwarePollRunning=true;var received=false;try{var data=await api("/api/system/firmware/state");var next=data&&data.firmware_update||{};state.system=Object.assign({},state.system||{},{firmware_update:next});state.lastStateRefresh=Date.now();renderFirmware(next);received=true}catch(err){stopFirmwarePolling()}finally{state.firmwarePollRunning=false;var fw=state.system&&state.system.firmware_update||{};if(received&&fw.active&&document.visibilityState!=="hidden"){scheduleFirmwarePolling(1000)}}}
  function handleFirmwareVisibility(){if(document.visibilityState==="hidden"){stopFirmwarePolling();return}var fw=state.system&&state.system.firmware_update||{};if(fw.active){scheduleFirmwarePolling(0)}else{refreshStateIfStale()}}
  function checkFirmwareOnEntry(){
    if(state.firmwareCheckStarted||!state.system||!state.system.wifi||!state.system.wifi.sta_connected){return}
    checkFirmware(true);
  }
  async function checkFirmware(automatic){
    var current=state.system&&state.system.firmware_update||{};
    if(state.firmwareChecking||firmwareActive(current)){return}
    state.firmwareCheckStarted=true;
    state.firmwareChecking=true;
    state.firmwareCheckError="";
    renderFirmware(current);
    try{
      var data=await api("/api/system/firmware/check");
      if(firmwareActive(state.system&&state.system.firmware_update||{})){return}
      var fw=data&&data.firmware_update;
      if(!fw){throw new Error(pickText("未收到固件信息","Missing firmware information","ファームウェア情報がありません","未收到韌體資訊"))}
      state.system=Object.assign({},state.system||{},{firmware_update:fw});
      syncFirmwarePolling(fw);
      if(firmwareActive(fw)){return}
      if(fw.update_available){showToast(state.language==="zh-CN"?"发现新固件":"Update available")}
      else if(!automatic){showToast(t("upToDateLong"))}
    }catch(err){
      state.firmwareCheckError=err.message||String(err);
      if(!automatic){showToast(state.firmwareCheckError,true)}
    }finally{
      state.firmwareChecking=false;
      renderFirmware(state.system&&state.system.firmware_update||{});
    }
  }
  async function installFirmware(){state.firmwareCheckError="";state.firmwareBusy=true;renderFirmware(state.system&&state.system.firmware_update||{});try{var data=await api("/api/system/firmware/update",{method:"POST"});state.system=Object.assign({},state.system||{},{firmware_update:data.firmware_update||{}});state.lastStateRefresh=Date.now();showToast(state.language==="zh-CN"?"已开始安装固件":"Firmware update started");syncFirmwarePolling(state.system.firmware_update||{})}catch(err){showToast(err.message,true)}finally{state.firmwareBusy=false;renderFirmware(state.system&&state.system.firmware_update||{})}}

  async function listDirectory(path){try{var data=await api("/api/system/fs/list?path="+encodeURIComponent(path));return Array.isArray(data&&data.entries)?data.entries:[]}catch(err){return []}}
  async function loadStorageUsage(){try{var data=await api("/api/system/fs/usage");var total=Number(data&&data.total_bytes);var used=Number(data&&data.used_bytes);var available=Number(data&&data.available_bytes);if(!Number.isFinite(total)||total<=0||!Number.isFinite(used)||used<0){return null}used=Math.min(total,used);if(!Number.isFinite(available)||available<0){available=total-used}return {total:total,used:used,available:Math.min(total,available)}}catch(err){return null}}
  async function loadGames(){var roots=await listDirectory("/sd/roms");var dirs=roots.filter(function(entry){return entry&&entry.is_dir});var lists=await Promise.all(dirs.map(async function(dir){var items=await listDirectory(dir.path);return items.filter(function(item){return item&&!item.is_dir}).map(function(item){return Object.assign({},item,{kind:"game",platform:String(dir.name||"").toLowerCase(),platformLabel:ROM_LABELS[String(dir.name||"").toLowerCase()]||String(dir.name||"").toUpperCase()})})}));return lists.reduce(function(all,list){return all.concat(list)},[])}
  function groupMusicFiles(files){var groups=new Map();var seen=new Set();files.filter(function(item){return item&&!item.is_dir&&/\.(mp3|wav|lrc)$/i.test(item.name)}).forEach(function(item){var path=String(item.path||"");var pathKey=path.toLowerCase();if(!path||seen.has(pathKey)){return}seen.add(pathKey);var name=String(item.name||path.split("/").pop()||"");var ext=extension(name);var dir=path.replace(/\/[^/]*$/,"");var base=name.replace(/\.[^.]+$/,"");var groupKey=(dir+"/"+base).toLowerCase();var group=groups.get(groupKey)||{groupKey:groupKey,audio:null,lyric:null};if(ext==="lrc"){group.lyric=group.lyric||item}else{group.audio=group.audio||item}groups.set(groupKey,group)});return Array.from(groups.values()).map(function(group){var audio=group.audio;var lyric=group.lyric;var primary=audio||lyric;return {kind:"music",groupKey:group.groupKey,name:String(primary&&primary.name||"Music"),path:String(primary&&primary.path||""),size:Number(audio&&audio.size||0)+Number(lyric&&lyric.size||0),audioPath:String(audio&&audio.path||""),audioName:String(audio&&audio.name||""),audioSize:Number(audio&&audio.size||0),lyricPath:String(lyric&&lyric.path||""),lyricName:String(lyric&&lyric.name||""),lyricSize:Number(lyric&&lyric.size||0),searchText:[audio&&audio.name,audio&&audio.path,lyric&&lyric.name,lyric&&lyric.path].filter(Boolean).join(" ").toLowerCase()}})}
  async function loadMedia(silent){q("#mediaSyncStatus").textContent=pickText("正在同步资源。","Syncing resources...","リソースを同期中です。","正在同步資源。");try{var results=await Promise.all([listDirectory(MEDIA_DIRS.image),listDirectory(MEDIA_DIRS.gif),listDirectory(MEDIA_DIRS.video),listDirectory("/sd/mp3"),listDirectory("/sd/MP3"),loadGames(),loadStorageUsage()]);var videoFiles=results[2].filter(function(item){return item&&!item.is_dir});var covers=new Map();videoFiles.forEach(function(item){if(/\.(png|jpe?g|webp)$/i.test(item.name)){covers.set(item.name.replace(/\.[^.]+$/,"").toLowerCase(),item.path)}});state.media.image=results[0].filter(function(item){return item&&!item.is_dir}).map(function(item){return Object.assign({},item,{kind:"image"})});state.media.gif=results[1].filter(function(item){return item&&!item.is_dir&&/\.gif$/i.test(item.name)}).map(function(item){return Object.assign({},item,{kind:"gif"})});state.media.video=videoFiles.filter(function(item){return /\.(avi|mjpeg|mp4)$/i.test(item.name)}).map(function(item){return Object.assign({},item,{kind:"video",coverPath:covers.get(item.name.replace(/\.[^.]+$/,"").toLowerCase())||""})});state.media.music=groupMusicFiles(results[3].concat(results[4]));state.media.game=results[5];state.storageUsage=results[6];Object.keys(state.media).forEach(function(kind){state.media[kind].sort(function(a,b){return String(a.name).localeCompare(String(b.name),state.language,{numeric:true,sensitivity:"base"})})});state.mediaLoaded=true;state.mediaToken=Date.now();renderMedia();q("#mediaSyncStatus").textContent=t("mediaSynced");if(!silent){showToast(t("mediaSynced"))}}catch(err){q("#mediaSyncStatus").textContent=err.message;showToast(err.message,true)}}
  function mediaIcon(kind){if(kind==="video"){return '<svg class="icon" viewBox="0 0 24 24"><rect x="4" y="5" width="16" height="14" rx="3"/><path d="M8 9h8M8 13h8M8 17h5"/></svg>'}if(kind==="music"){return '<svg class="icon" viewBox="0 0 24 24"><path d="M9 18V6l10-2v12"/><circle cx="6" cy="18" r="3"/><circle cx="16" cy="16" r="3"/></svg>'}return '<svg class="icon" viewBox="0 0 24 24"><path d="M7 8h10l3 5.5c1.1 2-.4 4.5-2.7 4.5a3 3 0 0 1-2.1-.9L14 16h-4l-1.2 1.1a3 3 0 0 1-2.1.9c-2.3 0-3.8-2.5-2.7-4.5L7 8Z"/><path d="M8 11v4M6 13h4M15.5 12h.01M18 14h.01"/></svg>'}
  function renderMusicCard(entry,index,tones){var audioExt=extension(entry.audioName).toUpperCase();var typeLabel=audioExt+(entry.audioPath&&entry.lyricPath?" + LRC":entry.lyricPath&&!entry.audioPath?"LRC":"");var displayName=entry.audioName||entry.lyricName;var paths="";if(entry.audioPath){paths+='<span class="media-asset-path"><b>'+escapeHtml(pickText("音乐","Music","音楽","音樂"))+'</b> · '+escapeHtml(entry.audioPath)+' · '+escapeHtml(formatBytes(entry.audioSize))+'</span>'}if(entry.lyricPath){paths+='<span class="media-asset-path"><b>'+escapeHtml(pickText("歌词","Lyrics","歌詞","歌詞"))+'</b> · '+escapeHtml(entry.lyricPath)+' · '+escapeHtml(formatBytes(entry.lyricSize))+'</span>'}else{paths+='<span class="media-asset-path media-asset-missing"><b>'+escapeHtml(pickText("歌词","Lyrics","歌詞","歌詞"))+'</b> · '+escapeHtml(pickText("未找到同名 LRC","No matching LRC","同名の LRC なし","找不到同名 LRC"))+'</span>'}var actions="";if(entry.audioPath){actions+='<button type="button" data-media-action="download-audio">'+escapeHtml(pickText("下载音乐","Download music","音楽をDL","下載音樂"))+'</button><button class="delete" type="button" data-media-action="delete-audio">'+escapeHtml(pickText("删除音乐","Delete music","音楽を削除","刪除音樂"))+'</button>'}if(entry.lyricPath){actions+='<button type="button" data-media-action="download-lyric">'+escapeHtml(pickText("下载 LRC","Download LRC","LRCをDL","下載 LRC"))+'</button><button class="delete" type="button" data-media-action="delete-lyric">'+escapeHtml(pickText("删除 LRC","Delete LRC","LRCを削除","刪除 LRC"))+'</button>'}return '<article class="media-asset-card" data-media-type="music" data-media-name="'+escapeHtml(entry.searchText)+'" data-path="'+escapeHtml(entry.path)+'"><div class="media-thumb '+tones[index%tones.length]+'"><span class="media-type-chip">'+escapeHtml(typeLabel||"MUSIC")+'</span>'+mediaIcon("music")+'</div><div class="media-asset-body"><strong class="media-asset-name">'+escapeHtml(displayName)+'</strong><div class="media-asset-meta"><span>'+escapeHtml(typeLabel||"Music")+'</span><span>'+escapeHtml(formatBytes(entry.size))+'</span></div>'+paths+'<div class="media-asset-actions">'+actions+'</div></div></article>'}
  function renderMediaCard(entry,index){var kind=entry.kind;var tones=["tone-sky","tone-sunset","tone-forest","tone-violet","tone-night","tone-aqua","tone-rose","tone-gold","tone-retro"];if(kind==="music"){return renderMusicCard(entry,index,tones)}var ext=extension(entry.name).toUpperCase()||kind.toUpperCase();var preview="";if(kind==="image"||kind==="gif"){preview='<img class="media-preview-image" src="'+escapeHtml(fileUrl(entry.path))+'" alt="" loading="lazy">'}else if(kind==="video"&&entry.coverPath){preview='<img class="media-preview-image" src="'+escapeHtml(fileUrl(entry.coverPath))+'" alt="" loading="lazy">'}else{preview=mediaIcon(kind)}var left=kind==="game"?entry.platformLabel:formatBytes(entry.size);var path=kind==="game"?'<span class="media-asset-path">'+escapeHtml(entry.path)+'</span>':"";return '<article class="media-asset-card" data-media-type="'+escapeHtml(kind)+'" data-media-name="'+escapeHtml(entry.name.toLowerCase())+'" data-path="'+escapeHtml(entry.path)+'"><div class="media-thumb '+tones[index%tones.length]+'"><span class="media-type-chip">'+escapeHtml(ext)+'</span>'+preview+'</div><div class="media-asset-body"><strong class="media-asset-name">'+escapeHtml(entry.name)+'</strong><div class="media-asset-meta"><span>'+escapeHtml(left)+'</span><span>'+escapeHtml(formatBytes(entry.size))+'</span></div>'+path+'<div class="media-asset-actions"><button type="button" data-media-action="download">'+escapeHtml(t("download"))+'</button><button class="delete" type="button" data-media-action="delete">'+escapeHtml(t("delete"))+'</button></div></div></article>'}
  function renderMedia(){var hintKey={image:"imageModeHint",gif:"gifModeHint",video:"videoModeHint",music:"musicModeHint",game:"gameModeHint"}[state.mediaKind];var hint=q("#mediaModeHint");if(hint){hint.textContent=t(hintKey)}var query=String(q("#mediaSearchPreview")&&q("#mediaSearchPreview").value||"").trim().toLowerCase();var entries=(state.media[state.mediaKind]||[]).filter(function(item){return !query||String(item.searchText||item.name||"").toLowerCase().indexOf(query)>=0||String(item.path||"").toLowerCase().indexOf(query)>=0});var grid=q("#mediaAssetsGrid");if(!grid){return}grid.className="media-assets-grid kind-"+state.mediaKind;grid.innerHTML=entries.map(renderMediaCard).join("");grid.classList.toggle("hidden",entries.length===0);q("#mediaEmptyPreview").classList.toggle("hidden",entries.length!==0);q("#mediaVisibleCount").textContent=String(entries.length);var ids={image:"imageResourceCount",gif:"gifResourceCount",video:"videoResourceCount",music:"musicResourceCount",game:"gameResourceCount"};Object.keys(ids).forEach(function(kind){var node=q("#"+ids[kind]);if(node){node.textContent=String((state.media[kind]||[]).length)}});var managedTotal=Object.keys(state.media).reduce(function(sum,kind){return sum+state.media[kind].reduce(function(part,item){return part+Number(item.size||0)},0)},0);var managedFiles=Object.keys(state.media).reduce(function(sum,kind){return sum+state.media[kind].reduce(function(count,item){return count+(kind==="music"?(item.audioPath?1:0)+(item.lyricPath?1:0):1)},0)},0);var usage=state.storageUsage;q("#mediaStorageLabel").textContent=usage?pickText("SD 卡存储","SD card storage","SD カード容量","SD 卡儲存空間"):pickText("资源文件占用","Managed resource usage","管理対象リソース容量","資源檔案佔用");if(usage){q("#mediaStorageTotal").textContent=formatBytes(usage.used)+" / "+formatBytes(usage.total);q("#mediaStorageCaption").textContent=pickText("已用 ","Used ","使用済み ","已用 ")+formatBytes(usage.used);q("#mediaStorageAvailable").textContent=pickText("可用 ","Available ","空き ","可用 ")+formatBytes(usage.available);q("#mediaStorageFill").style.width=Math.min(100,usage.used/usage.total*100)+"%"}else{q("#mediaStorageTotal").textContent=formatBytes(managedTotal);q("#mediaStorageCaption").textContent=pickText("已管理 "+managedFiles+" 个文件","Managed "+managedFiles+" files",managedFiles+" ファイルを管理中","已管理 "+managedFiles+" 個檔案");q("#mediaStorageAvailable").textContent=pickText("SD 容量不可用","SD capacity unavailable","SD 容量を取得できません","無法取得 SD 容量");q("#mediaStorageFill").style.width=Math.min(100,managedTotal/(1024*1024*1024)*100)+"%"}}
  async function ensureDirectory(path){try{await api("/api/system/fs/mkdir?path="+encodeURIComponent(path),{method:"POST"})}catch(err){}}
  function safeFileName(name){return String(name||"file").replace(/[\\/:*?"<>|\x00-\x1f]/g,"_").replace(/^\.+/,"")||"file"}
  function replaceFileExtension(name,nextExt){var source=String(name||"image");var base=/\.[^.]+$/.test(source)?source.replace(/\.[^.]+$/,""):source;return base+"."+nextExt}
  function imageUploadOutput(file){var ext=extension(file&&file.name);if(ext==="jpg"||ext==="jpeg"){return {type:"image/jpeg",ext:ext,quality:.9}}if(ext==="png"){return {type:"image/png",ext:"png"}}if(ext==="webp"){return {type:"image/webp",ext:"webp",quality:.9}}if(ext==="bmp"||ext==="svg"){return {type:"image/png",ext:"png"}}var mime=String(file&&file.type||"").toLowerCase();if(mime==="image/jpeg"){return {type:"image/jpeg",ext:"jpg",quality:.9}}if(mime==="image/webp"){return {type:"image/webp",ext:"webp",quality:.9}}return {type:"image/png",ext:"png"}}
  function fitImageUploadSize(width,height){var w=Math.max(1,Number(width||0));var h=Math.max(1,Number(height||0));var scale=Math.min(MAX_IMAGE_WIDTH/w,MAX_IMAGE_HEIGHT/h,1);return {width:Math.max(1,Math.round(w*scale)),height:Math.max(1,Math.round(h*scale))}}
  function loadUploadImage(file){return new Promise(function(resolve,reject){var url=URL.createObjectURL(file);var image=new Image();var cleanup=function(){URL.revokeObjectURL(url)};image.decoding="async";image.onload=function(){cleanup();resolve(image)};image.onerror=function(){cleanup();reject(new Error(pickText("图片读取失败：","Unable to read image: ","画像を読み込めません：","無法讀取圖片：")+String(file&&file.name||"image")))};image.src=url})}
  function canvasToUploadBlob(canvas,type,quality){return new Promise(function(resolve){canvas.toBlob(function(blob){resolve(blob||null)},type,quality)})}
  async function prepareImageUpload(file){var image=await loadUploadImage(file);var sourceWidth=Number(image.naturalWidth||image.width||0);var sourceHeight=Number(image.naturalHeight||image.height||0);if(!sourceWidth||!sourceHeight){throw new Error(pickText("图片尺寸无效：","Invalid image dimensions: ","画像サイズが無効です：","圖片尺寸無效：")+String(file&&file.name||"image"))}var target=fitImageUploadSize(sourceWidth,sourceHeight);if(target.width===sourceWidth&&target.height===sourceHeight){return {file:file,width:sourceWidth,height:sourceHeight,changed:false}}var canvas=document.createElement("canvas");canvas.width=target.width;canvas.height=target.height;var context=canvas.getContext("2d");if(!context){throw new Error(pickText("浏览器不支持图片缩放","This browser cannot resize images","このブラウザーは画像の縮小に対応していません","瀏覽器不支援圖片縮放"))}context.imageSmoothingEnabled=true;if("imageSmoothingQuality" in context){context.imageSmoothingQuality="high"}context.clearRect(0,0,target.width,target.height);context.drawImage(image,0,0,target.width,target.height);var output=imageUploadOutput(file);var blob=await canvasToUploadBlob(canvas,output.type,output.quality);if(!blob&&output.type!=="image/png"){output={type:"image/png",ext:"png"};blob=await canvasToUploadBlob(canvas,output.type)}if(!blob){throw new Error(pickText("图片缩放失败：","Image resize failed: ","画像の縮小に失敗しました：","圖片縮放失敗：")+String(file&&file.name||"image"))}var originalExt=extension(file&&file.name);var name=originalExt===output.ext?String(file.name):replaceFileExtension(file&&file.name,output.ext);return {file:new File([blob],name,{type:output.type,lastModified:Number(file&&file.lastModified)||Date.now()}),width:target.width,height:target.height,changed:true}}
  function uploadTarget(kind,file){var name=safeFileName(file.name);if(kind==="game"){var platform=ROM_EXTENSIONS[extension(name)];if(!platform){throw new Error(state.language==="zh-CN"?"不支持的游戏格式："+name:"Unsupported ROM: "+name)}return {dir:"/sd/roms/"+platform,path:"/sd/roms/"+platform+"/"+name}}var dir=MEDIA_DIRS[kind];if(!dir){throw new Error("Unsupported resource type")}return {dir:dir,path:dir+"/"+name}}
  function setMediaUploadBusy(busy){qa("[data-media-upload]").forEach(function(input){input.disabled=!!busy});q("#refreshMediaPreview").disabled=!!busy}
  function validateUploadInput(kind,file){var name=String(file&&file.name||"");if(!name){throw new Error(state.language==="zh-CN"?"文件名无效":"Invalid file name")}if(kind==="image"&&!/\.(png|jpe?g|webp|bmp|svg)$/i.test(name)){throw new Error(pickText("图片仅支持 PNG、JPG、WebP、BMP 或 SVG","Images must be PNG, JPG, WebP, BMP, or SVG","PNG、JPG、WebP、BMP、SVG の画像を選択してください","圖片僅支援 PNG、JPG、WebP、BMP 或 SVG"))}if(kind==="gif"){if(!/\.gif$/i.test(name)){throw new Error(state.language==="zh-CN"?"请选择 GIF 文件":"Select a GIF file")}if(file.size>MAX_GIF_UPLOAD_BYTES){throw new Error(state.language==="zh-CN"?"GIF 超过 50 MB 处理上限":"GIF exceeds the 50 MB limit")}}if(kind==="video"){if(!/\.(mp4|m4v|mov|avi|mjpeg|mjpg)$/i.test(name)){throw new Error(state.language==="zh-CN"?"视频仅支持 MP4、MOV、AVI 或 MJPEG":"Videos must be MP4, MOV, AVI, or MJPEG")}}}
  function setMediaOperationProgress(label,loaded,total,detail){window.clearTimeout(state.mediaProgressTimer);var box=q("#mediaOperationProgress");if(!box){return}var sent=Math.max(0,Number(loaded||0));var totalBytes=Math.max(0,Number(total||0));var determinate=totalBytes>0;var percent=determinate?Math.min(100,Math.round(sent*100/totalBytes)):0;box.classList.remove("hidden");box.classList.toggle("indeterminate",!determinate);q("#mediaProgressLabel").textContent=String(label||"");q("#mediaProgressPercent").textContent=determinate?percent+"%":"--";q("#mediaProgressFill").style.width=determinate?percent+"%":"";q("#mediaProgressDetail").textContent=String(detail||"");var track=q("#mediaProgressTrack");if(determinate){track.setAttribute("aria-valuenow",String(percent));track.removeAttribute("aria-valuetext")}else{track.removeAttribute("aria-valuenow");track.setAttribute("aria-valuetext",String(label||""))}}
  function hideMediaOperationProgress(delay){window.clearTimeout(state.mediaProgressTimer);state.mediaProgressTimer=window.setTimeout(function(){var box=q("#mediaOperationProgress");if(box){box.classList.add("hidden");box.classList.remove("indeterminate")}q("#mediaProgressFill").style.width="0"},Math.max(0,Number(delay||0)))}
  function uploadByteDetail(loaded,total){return pickText("已发送 "+formatBytes(loaded)+" / 一共 "+formatBytes(total),"Sent "+formatBytes(loaded)+" / Total "+formatBytes(total),"送信済み "+formatBytes(loaded)+" / 合計 "+formatBytes(total),"已傳送 "+formatBytes(loaded)+" / 總計 "+formatBytes(total))}
  function conversionProgress(kind,file,progress){var phase=String(progress&&progress.phase||"");var current=Math.max(0,Number(progress&&progress.current||0));var total=Math.max(0,Number(progress&&progress.total||0));var percent=total>0?Math.min(100,Math.round(current*100/total)):0;var label;if(kind==="gif"){label=phase==="encode"?pickText("正在压缩 GIF","Compressing GIF","GIF を圧縮中","正在壓縮 GIF"):pickText("正在解析 GIF","Reading GIF","GIF を解析中","正在解析 GIF")}else{label=phase==="mux"?pickText("正在封装 MJPEG AVI","Building MJPEG AVI","MJPEG AVI を作成中","正在封裝 MJPEG AVI"):phase.indexOf("audio")===0?pickText("正在转换音轨","Converting audio","音声を変換中","正在轉換音軌"):pickText("正在转换视频帧","Converting video frames","動画フレームを変換中","正在轉換影片影格")}var detail=total>0?current+" / "+total:pickText("正在准备转换…","Preparing conversion…","変換を準備中…","正在準備轉換…");q("#mediaSyncStatus").textContent=label+" · "+file.name+(total>0?" · "+percent+"%":"");setMediaOperationProgress(label+" · "+file.name,current,total,detail)}
  async function prepareUploadFiles(kind,file){validateUploadInput(kind,file);if(kind==="image"){var imageResult=await prepareImageUpload(file);q("#mediaSyncStatus").textContent=pickText("图片已适配：","Image fitted: ","画像を調整しました：","圖片已調整：")+imageResult.width+"×"+imageResult.height;return [imageResult.file]}if(kind==="gif"){var gifTools=await loadMediaTool("gif");var gifResult=await gifTools.resizeGif(file,{maxBytes:MAX_GIF_UPLOAD_BYTES,maxWidth:320,maxHeight:240,onProgress:function(progress){conversionProgress("gif",file,progress)}});return [gifResult.file]}if(kind==="video"){var videoTools=await loadMediaTool("video");var videoResult=await videoTools.convertVideo(file,{width:320,height:240,fps:15,jpegQuality:.75,audioSampleRate:16000,onProgress:function(progress){conversionProgress("video",file,progress)}});return Array.isArray(videoResult.files)&&videoResult.files.length?videoResult.files:[videoResult.file]}return [file]}
  async function uploadPreparedFile(kind,file,target,onProgress){await ensureDirectory(target.dir);if(kind==="video"&&file.size>64*1024*1024){var tool=await loadMediaTool("video");return tool.uploadLarge(file,target.path,onProgress)}return new Promise(function(resolve,reject){var request=new XMLHttpRequest();request.open("PUT","/api/system/fs/upload?path="+encodeURIComponent(target.path),true);request.timeout=kind==="video"?0:30*60*1000;request.setRequestHeader("Content-Type",file.type||"application/octet-stream");request.upload.onprogress=function(event){if(typeof onProgress==="function"){onProgress(Math.max(0,Number(event.loaded||0)),event.lengthComputable?Math.max(0,Number(event.total||0)):Number(file.size||0))}};request.onload=function(){if(request.status>=200&&request.status<300){if(typeof onProgress==="function"){onProgress(Number(file.size||0),Number(file.size||0))}resolve();return}var message=String(request.responseText||"");try{var data=JSON.parse(message);message=data&&(data.error||data.message)||message}catch(err){}reject(new Error(message||("HTTP "+request.status)))};request.onerror=function(){reject(new Error(pickText("上传连接中断","Upload connection failed","アップロード接続が切断されました","上傳連線中斷")))};request.ontimeout=function(){reject(new Error(pickText("上传超时","Upload timed out","アップロードがタイムアウトしました","上傳逾時")))};request.send(file)})}
  async function uploadFiles(kind,fileList){var files=Array.prototype.slice.call(fileList||[]);if(!files.length){return}var status=q("#mediaSyncStatus");var uploaded=[];setMediaUploadBusy(true);try{for(var i=0;i<files.length;i+=1){var source=files[i];var processingLabel=pickText("正在处理 ","Processing ","処理中 ","正在處理 ")+source.name+" ("+(i+1)+"/"+files.length+")";status.textContent=processingLabel;setMediaOperationProgress(processingLabel,0,0,pickText("正在准备文件…","Preparing file…","ファイルを準備中…","正在準備檔案…"));var prepared=await prepareUploadFiles(kind,source);var totalBytes=prepared.reduce(function(sum,item){return sum+Number(item&&item.size||0)},0);var completedBytes=0;for(var j=0;j<prepared.length;j+=1){var output=prepared[j];var target=uploadTarget(kind,output);var uploadLabel=pickText("正在上传 ","Uploading ","アップロード中 ","正在上傳 ")+output.name+" ("+(j+1)+"/"+prepared.length+")";status.textContent=uploadLabel;setMediaOperationProgress(uploadLabel,completedBytes,totalBytes,uploadByteDetail(completedBytes,totalBytes));var baseBytes=completedBytes;await uploadPreparedFile(kind,output,target,function(fileSent){var sent=Math.min(totalBytes,baseBytes+Math.min(Number(output.size||0),Number(fileSent||0)));setMediaOperationProgress(uploadLabel,sent,totalBytes,uploadByteDetail(sent,totalBytes))});completedBytes+=Number(output.size||0);uploaded.push(target.path);setMediaOperationProgress(uploadLabel,completedBytes,totalBytes,uploadByteDetail(completedBytes,totalBytes))}}showToast(pickText("已上传 "+files.length+" 个资源","Uploaded "+files.length+" resources",files.length+" 件をアップロードしました","已上傳 "+files.length+" 個資源"));await loadMedia(true);hideMediaOperationProgress(1000)}catch(err){if(uploaded.length){await Promise.all(uploaded.map(function(path){return api("/api/system/fs/remove?path="+encodeURIComponent(path),{method:"DELETE"}).catch(function(){})}))}showToast(err.message,true);status.textContent=err.message;setMediaOperationProgress(pickText("上传失败","Upload failed","アップロード失敗","上傳失敗"),0,1,err.message);hideMediaOperationProgress(3500)}finally{setMediaUploadBusy(false)}}
  function mediaPart(entry,part){if(entry.kind!=="music"){return {path:entry.path,name:entry.name}}if(part==="lyric"){return {path:entry.lyricPath,name:entry.lyricName}}return {path:entry.audioPath,name:entry.audioName}}
  function downloadEntry(entry,part){var target=mediaPart(entry,part);if(!target.path){return}var link=document.createElement("a");link.href=fileUrl(target.path);link.download=target.name||"download";document.body.appendChild(link);link.click();link.remove()}
  async function deleteEntry(entry,part){var target=mediaPart(entry,part);if(!target.path){return}try{await api("/api/system/fs/remove?path="+encodeURIComponent(target.path),{method:"DELETE"});if(entry.kind==="video"&&/\.avi$/i.test(target.path)){await api("/api/system/fs/remove?path="+encodeURIComponent(target.path.replace(/\.avi$/i,".wav")),{method:"DELETE"}).catch(function(){})}showToast(pickText("已删除 ","Deleted ","削除しました：","已刪除 ")+target.name);await loadMedia(true)}catch(err){showToast(err.message,true)}}
  function handleMediaActionClick(event){var button=event.target.closest("[data-media-action]");if(!button){return}event.preventDefault();event.stopImmediatePropagation();var card=button.closest(".media-asset-card");var path=card&&card.getAttribute("data-path");var entry=(state.media[state.mediaKind]||[]).find(function(item){return item.path===path});if(!entry){return}var action=String(button.getAttribute("data-media-action")||"");var part=action.indexOf("lyric")>=0?"lyric":action.indexOf("audio")>=0?"audio":"";if(action.indexOf("delete")===0){deleteEntry(entry,part)}else{downloadEntry(entry,part)}}

  async function refreshAppStateOnce(){var next=await api("/api/system/state");state.system=next;state.lastStateRefresh=Date.now();var fw=next&&next.firmware_update||{};state.serviceControlSupported=versionAtLeast(fw.current_version,MIN_SERVICE_CONTROL_VERSION);renderSystem();return next}
  function appPageReady(system,appId){var current=system&&system.current_app||null;return String(current&&current.id||"")===String(appId||"")&&!!(system&&system.current_webui)&&!!String(system&&system.current_route_base||"")}
  async function pollAppStateAfterLaunch(appId){var attempts=Math.ceil(APP_LAUNCH_POLL_TIMEOUT_MS/APP_LAUNCH_POLL_INTERVAL_MS);var lastError=null;for(var attempt=0;attempt<attempts;attempt+=1){await wait(APP_LAUNCH_POLL_INTERVAL_MS);try{var next=await refreshAppStateOnce();lastError=null;if(appPageReady(next,appId)){return next}}catch(err){lastError=err}}if(lastError){throw lastError}return state.system}
  async function launchAppFromDashboard(button,appId){var id=String(appId||"");if(!id){return}var old=button.textContent;button.disabled=true;button.textContent=pickText("打开中…","Opening…","起動中…","開啟中…");try{await api("/api/system/launch?id="+encodeURIComponent(id),{method:"POST"});showToast(pickText("正在打开应用","Opening app","アプリを起動中","正在開啟應用"));await pollAppStateAfterLaunch(id)}catch(err){showToast(err.message,true)}finally{if(document.contains(button)){button.disabled=false;button.textContent=old}}}
  async function exitAppFromDashboard(button){var old=button.textContent;button.disabled=true;button.textContent=pickText("退出中…","Exiting…","終了中…","退出中…");try{var runningId=String(state.system&&state.system.current_app&&state.system.current_app.id||"");if(runningId==="mjpeg_player"){await api("/api/mjpeg-player/prepare-exit",{method:"POST"});await wait(80)}await api("/api/system/exit",{method:"POST"});showToast(pickText("正在返回启动器","Returning to Launcher","ランチャーへ戻ります","正在返回啟動器"));await wait(350);await refreshAppStateOnce()}catch(err){showToast(err.message,true)}finally{if(document.contains(button)){button.disabled=false;button.textContent=old}}}
  function handleAppListClick(event){var page=event.target.closest("[data-app-page]");var exitButton=event.target.closest("[data-exit-app]");var launchButton=event.target.closest("[data-launch-app]");if(!page&&!exitButton&&!launchButton){return}event.preventDefault();event.stopImmediatePropagation();if(page){var route=page.getAttribute("data-app-page");if(route){window.location.href=route}return}if(exitButton){exitAppFromDashboard(exitButton);return}launchAppFromDashboard(launchButton,launchButton.getAttribute("data-launch-app"))}
  function handleBackLauncherClick(event){event.preventDefault();event.stopImmediatePropagation();exitAppFromDashboard(event.currentTarget)}

  function handleServiceListClick(event){var toggle=event.target.closest("[data-service-action]");if(toggle){controlService(toggle.getAttribute("data-service-id"),toggle.getAttribute("data-service-action"));return}var page=event.target.closest("[data-service-page]");if(page&&!page.disabled){var route=page.getAttribute("data-service-page");if(route){window.location.href=route}}}

  function storeHref(kind){var params=new URLSearchParams();params.set("lang",state.language);if(kind){params.set("kind",kind)}return "/apps/launcher/store-preview.html?"+params.toString()}
  function handleStoreNavigation(event){var appsButton=event.target.closest("#manageAppsBtn");var servicesButton=event.target.closest("#manageServicesBtn");if(!appsButton&&!servicesButton){return}event.preventDefault();event.stopImmediatePropagation();window.location.href=storeHref(servicesButton?"service":"")}
  function isIpv4(value){var parts=String(value||"").split(".");return parts.length===4&&parts.every(function(part){return /^\d{1,3}$/.test(part)&&Number(part)>=0&&Number(part)<=255})}
  function armWifiHandoff(wifi){var ip=String(wifi&&wifi.sta_ip||"");if(!isIpv4(ip)||String(window.location.hostname||"")===ip){return}state.wifiHandoff={target:"http://"+ip+"/main",offlineSeen:false,expires:Date.now()+120000,attempts:0}}
  function handleNetworkOffline(){if(state.wifiHandoff){state.wifiHandoff.offlineSeen=true}stopFirmwarePolling()}
  async function probeWifiHandoff(){var handoff=state.wifiHandoff;if(!handoff||!handoff.offlineSeen||Date.now()>handoff.expires){state.wifiHandoff=null;return}handoff.attempts+=1;var controller=typeof AbortController==="function"?new AbortController():null;var timeout=window.setTimeout(function(){if(controller){controller.abort()}},2500);try{await fetch(new URL("/api/system/state?handoff="+Date.now(),handoff.target).href,{mode:"no-cors",cache:"no-store",signal:controller&&controller.signal});window.clearTimeout(timeout);window.location.assign(handoff.target)}catch(err){window.clearTimeout(timeout);if(handoff.attempts<6&&Date.now()<handoff.expires){window.setTimeout(probeWifiHandoff,1200)}else{state.wifiHandoff=null}}}
  function handleNetworkOnline(){if(state.wifiHandoff&&state.wifiHandoff.offlineSeen){probeWifiHandoff()}var fw=state.system&&state.system.firmware_update||{};if(fw.active){scheduleFirmwarePolling(0)}}
  async function handleWifiConnectSubmit(event){
    event.preventDefault();
    event.stopImmediatePropagation();
    if(state.wifiConnectBusy){return}
    var ssid=state.selectedSsid;
    var message=q("#wifiPreviewMessage");
    if(!ssid){
      message.textContent=state.language==="zh-CN"?"请选择热点":"Select a network";
      message.classList.add("error");
      return
    }
    var beforeWifi=state.system&&state.system.wifi||{};
    var startedFromAp=isIpv4(beforeWifi.ap_ip)&&String(window.location.hostname||"")===String(beforeWifi.ap_ip);
    var button=q("#previewConnectBtn");
    state.wifiConnectBusy=true;
    button.disabled=true;
    button.textContent=state.language==="zh-CN"?"连接中...":"Connecting...";
    message.classList.remove("error");
    try{
      var next=await api("/api/system/wifi/connect",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({ssid:ssid,pwd:q("#previewPassword").value})});
      for(var attempt=0;attempt<12;attempt+=1){
        state.system=next;
        state.lastStateRefresh=Date.now();
        renderSystem();
        var wifi=next&&next.wifi||{};
        if(wifi.sta_connected){
          message.textContent=(state.language==="zh-CN"?"已连接，设备 IP：":"Connected. Device IP: ")+(wifi.sta_ip||"--");
          if(startedFromAp){armWifiHandoff(wifi)}
          setView("dashboard");
          return
        }
        var passwordError=wifiPasswordError(wifi);
        if(passwordError){throw new Error(passwordError)}
        message.textContent=(state.language==="zh-CN"?"正在连接 ":"Connecting to ")+ssid+"…";
        await wait(1000);
        next=await api("/api/system/state")
      }
      throw new Error(wifiTimeoutError(next&&next.wifi||{}))
    }catch(err){
      message.classList.add("error");
      message.textContent=err.message
    }finally{
      state.wifiConnectBusy=false;
      button.disabled=false;
      button.textContent=t("connect")
    }
  }

  function bindEvents(){bindGeneralSettings();qa("[data-view-jump]").forEach(function(button){button.addEventListener("click",function(){setView(button.getAttribute("data-view-jump"))})});qa("[data-dashboard-page]").forEach(function(button){button.addEventListener("click",function(){setDashboardPage(button.getAttribute("data-dashboard-page"),true)})});q("#wifiSelectTrigger").addEventListener("click",function(){var menu=q("#previewNetworkList");var open=menu.classList.contains("hidden");menu.classList.toggle("hidden",!open);q("#previewWifiSelect").classList.toggle("open",open);this.setAttribute("aria-expanded",open?"true":"false")});document.addEventListener("click",function(event){if(!q("#previewWifiSelect").contains(event.target)){closeWifiMenu()}});q("#previewNetworkList").addEventListener("click",function(event){var button=event.target.closest(".network-option");if(!button){return}state.selectedSsid=button.getAttribute("data-network")||"";qa(".network-option").forEach(function(item){item.classList.toggle("selected",item===button);item.setAttribute("aria-selected",item===button?"true":"false")});q("#passwordField").classList.toggle("hidden",button.getAttribute("data-secured")!=="true");updateWifiTrigger({ssid:state.selectedSsid,rssi:Number(button.getAttribute("data-rssi")),connected:false});closeWifiMenu()});q("#scanPreviewBtn").addEventListener("click",requestWifiScan);q("#previewPasswordToggle").addEventListener("click",function(){var input=q("#previewPassword");input.type=input.type==="password"?"text":"password"});q("#wifiPreviewForm").addEventListener("submit",async function(event){event.preventDefault();var ssid=state.selectedSsid;var message=q("#wifiPreviewMessage");if(!ssid){message.textContent=state.language==="zh-CN"?"请选择热点":"Select a network";message.classList.add("error");return}var button=q("#previewConnectBtn");button.disabled=true;button.textContent=state.language==="zh-CN"?"连接中...":"Connecting...";try{state.system=await api("/api/system/wifi/connect",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({ssid:ssid,pwd:q("#previewPassword").value})});message.classList.remove("error");message.textContent=(state.language==="zh-CN"?"正在连接 ":"Connecting to ")+ssid;renderSystem();window.setTimeout(function(){setView("dashboard")},1200)}catch(err){message.classList.add("error");message.textContent=err.message}finally{button.disabled=false;button.textContent=t("connect")}});q("#brightnessPreview").addEventListener("input",function(){q("#brightnessPreviewValue").textContent=this.value+"%";window.clearTimeout(state.brightnessTimer);var value=this.value;state.brightnessTimer=window.setTimeout(function(){fetch("/display/api/settings?brightness="+encodeURIComponent(value),{method:"POST",cache:"no-store"}).catch(function(){})},100)});q("#backLauncherPreview").addEventListener("click",async function(){try{await api("/api/system/exit",{method:"POST"});showToast(state.language==="zh-CN"?"正在返回启动器":"Returning to Launcher")}catch(err){showToast(err.message,true)}});q("#manageAppsBtn").addEventListener("click",function(){window.location.href="/apps/launcher/store-preview.html"});q("#manageServicesBtn").addEventListener("click",function(){window.location.href="/apps/launcher/store-preview.html?kind=service"});q("#deviceAppList").addEventListener("click",async function(event){var button=event.target.closest("[data-launch-app]");if(!button){return}button.disabled=true;try{await api("/api/system/launch?id="+encodeURIComponent(button.getAttribute("data-launch-app")),{method:"POST"});showToast(state.language==="zh-CN"?"正在启动应用":"Launching app")}catch(err){showToast(err.message,true)}finally{button.disabled=false}});q("#checkUpdatePreview").addEventListener("click",function(){checkFirmware(false)});q("#installUpdatePreview").addEventListener("click",installFirmware);qa("[data-media-kind]").forEach(function(button){button.addEventListener("click",function(){state.mediaKind=button.getAttribute("data-media-kind");qa("[data-media-kind]").forEach(function(item){item.classList.toggle("active",item===button);item.setAttribute("aria-selected",item===button?"true":"false")});renderMedia()})});q("#mediaSearchPreview").addEventListener("input",renderMedia);q("#refreshMediaPreview").addEventListener("click",function(){loadMedia(false)});qa("[data-media-upload]").forEach(function(input){input.addEventListener("change",function(){uploadFiles(input.dataset.mediaUpload,input.files).finally(function(){input.value=""})})});q("#mediaAssetsGrid").addEventListener("click",function(event){var button=event.target.closest("[data-media-action]");if(!button){return}var card=button.closest(".media-asset-card");var path=card&&card.getAttribute("data-path");var entry=(state.media[state.mediaKind]||[]).find(function(item){return item.path===path});if(!entry){return}if(button.getAttribute("data-media-action")==="delete"){deleteEntry(entry)}else{downloadEntry(entry)}});window.addEventListener("hashchange",function(){var hash=location.hash;setView(hash==="#wifi"?"wifi":"dashboard");if(hash==="#media"){setDashboardPage("media",false)}})}

  async function boot(){q("#deviceAppList").innerHTML="";q("#deviceServiceList").innerHTML="";q("#mediaAssetsGrid").innerHTML="";q("#mediaEmptyPreview").classList.remove("hidden");q("#mediaEmptyPreview strong").textContent=state.language==="zh-CN"?"资源加载中":"Loading resources";bindEvents();bindLedSettings();bindVolumeSettings();bindBrightnessSettings();q("#deviceAppList").addEventListener("click",handleAppListClick,true);q("#backLauncherPreview").addEventListener("click",handleBackLauncherClick,true);q("#mediaAssetsGrid").addEventListener("click",handleMediaActionClick,true);q("#deviceServiceList").addEventListener("click",handleServiceListClick);document.addEventListener("click",handleStoreNavigation,true);q("#wifiPreviewForm").addEventListener("submit",handleWifiConnectSubmit,true);window.addEventListener("offline",handleNetworkOffline);window.addEventListener("online",handleNetworkOnline);window.addEventListener("pagehide",stopFirmwarePolling);var preferred="";try{preferred=localStorage.getItem(LANGUAGE_KEY)||""}catch(err){}applyLanguage(preferred||navigator.language||"en",false);await loadSettings();await refreshState(true);probeLedSupport();window.addEventListener("focus",refreshStateIfStale);window.addEventListener("pageshow",handlePageShow);document.addEventListener("visibilitychange",handleFirmwareVisibility);var hash=location.hash;state.page=hash==="#media"?"media":"home";if(hash==="#wifi"){setView("wifi")}else if(state.system&&state.system.wifi&&state.system.wifi.sta_connected===false){setView("wifi")}else{setView("dashboard")}}

  boot().catch(function(err){showToast(err.message||String(err),true)});
})();
