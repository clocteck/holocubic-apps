from pathlib import Path
from lupa.lua54 import LuaRuntime

path = Path(__file__).resolve().parents[2] / "package/main.lua"
src = path.read_text(encoding='utf8')
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("""
APP={ui={overlay=1,stats=2,name=3},timers={},skipped=0,overlay=false}
MAIN_STYLE=0; LV_OBJ_FLAG_HIDDEN=4; hidden=false; clock=0
function lv_obj_add_flag(id,flag) assert(id==1 and flag==4);hidden=true end
function lv_obj_clear_flag(id,flag) assert(id==1 and flag==4);hidden=false end
function lv_obj_set_style_bg_opa() end; function lv_obj_set_style_text_opa() end
function set_label_text() end
tmr={ALARM_SINGLE=0,create=function() return {
  stop=function(self) self.deadline=nil end,
  alarm=function(self,ms,mode,f) assert(mode==0); self.deadline=clock+ms;self.fire=f end,
  unregister=function(self) self.deadline=nil end
} end}
""")
code = src[src.index('local function update_overlay()'):src.index('local function build_ui()')]
lua.execute(code+"""
update_overlay();assert(hidden,'first render must hide the panel')
show_overlay();assert(not hidden and APP.timers.overlay.deadline==5000)
clock=4900;show_overlay();assert(not hidden and APP.timers.overlay.deadline==9900)
clock=5000;update_overlay();assert(not hidden)
clock=9900;APP.timers.overlay.fire();assert(hidden and not APP.overlay)
update_overlay();assert(hidden)
""")
print('Overlay startup, retrigger and five-second dismissal passed')
