"""Run with Python + lupa. Set LAUNCHER_MAIN to test the firmware's built-in Launcher."""
import os
from pathlib import Path
import unittest
from lupa.lua54 import LuaRuntime

source = Path(os.environ.get("LAUNCHER_MAIN") or Path(__file__).resolve().parent / "../package/main.lua").read_text(encoding="utf-8")


def part(start, end):
    i = source.index(start)
    return source[i:source.index(end, i)]


class Selection(unittest.TestCase):
    def boot(self, ram_available, ids, saved=None, auto=False):
        lua = LuaRuntime()
        g = lua.globals()
        g.use_ram, g.ids, g.saved, g.auto = ram_available, lua.table_from(ids), saved, auto
        lua.execute("""
            local STATE = {index=1, apps={}}
            local AUTOSTART_ENABLED, AUTOSTART_APP_ID, AUTOSTART_BOOT_WINDOW_MS = auto, 'demo', 5000
            local function text_or(v,d) return v or d end
            local function has_display_icon(item) return item.id ~= 'hidden' end
            local function render_initial() end
            local function show_initial_labels() end
            local function path_exists() return false end
            function millis() return 1000 end
            writes = 0
            local function save(k,v) writes=writes+1; saved=v; return true end
            if use_ram then ram={get=function(k) return saved end, set=save} end
            file={getcontents=function() assert(not use_ram); return saved end,
                  putcontents=function(k,v) assert(not use_ram); return save(k,v) end}
            app={list=function() local t={} for i,id in ipairs(ids) do t[i]={id=id} end return t end,
                 launch=function(id) assert(saved==id); launched=id; return true end}
        """ + part("local function clamp_index()", "local function path_exists(")
            + part("local function stop_timer(", "local function set_wifi_mode(")
            + part("local function app_list_signature(", "local function start_app_list_watch(")
            + part("local launch_item\n", "local function rescan_apps(")
            + part("\nbuild_ui()\n", "start_app_list_watch()").replace("build_ui()", "", 1)
            + """
            shown = current_item() and current_item().id
            function choose(i) STATE.index=i; launch_current() end
            pending_auto = should_autostart()
        """)
        return g

    def test_round_trip_and_reordered_list(self):
        for ram in (True, False):
            first = self.boot(ram, ["a", "b", "c"])
            self.assertEqual(first.writes, 0)
            first.choose(2)
            self.assertEqual((first.writes, first.launched), (1, "b"))
            back = self.boot(ram, ["c", "a", "b"], first.saved)
            self.assertEqual(back.shown, "b")
            back.choose(3)
            self.assertEqual(back.writes, 0)

    def test_removed_or_hidden(self):
        for saved in ("missing", "hidden"):
            self.assertEqual(self.boot(True, ["hidden", "a"], saved).shown, "a")
        self.assertIsNone(self.boot(True, [], "b").shown)

    def test_cold_start_and_fast_return(self):
        self.assertEqual(self.boot(True, ["first", "demo"], auto=True).shown, "demo")
        back = self.boot(True, ["first", "demo", "b"], "b", auto=True)
        self.assertEqual(back.shown, "b")
        self.assertFalse(back.pending_auto)
        self.assertEqual(self.boot(False, ["first", "demo"], "first", auto=True).shown, "demo")


if __name__ == "__main__":
    unittest.main()
