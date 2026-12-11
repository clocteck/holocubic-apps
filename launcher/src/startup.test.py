"""Exercise Launcher startup and scrolling without an ESP32."""
import unittest
from pathlib import Path
from lupa.lua54 import LuaRuntime

source = (Path(__file__).resolve().parent / "../package/main.lua").read_text(encoding="utf-8")


def section(start, end):
    return source[source.index(start):source.index(end, source.index(start))]


class Startup(unittest.TestCase):
    def carousel(self, ids, selected=None):
        lua = LuaRuntime()
        lua.globals().names = lua.table_from(ids)
        lua.globals().selected = selected
        lua.execute("""
            local STATE = { index=1 }
            local function text_or(v, d) return v or d end
            local function render_initial() end
            local function show_initial_labels() end
            local function start_slide(dir) end
            probes = 0
            local function read_png_size(path)
                probes = probes + 1
                if not path:find('bad') then return {w=64,h=64} end
            end
            app = {list=function(options)
                resolve = not options or options.icons ~= false
                local list = {}
                for _, id in ipairs(names) do list[#list+1]={id=id} end
                return list
            end}
        """ + section("local function clamp_index(", "local function path_exists(")
            + section("local function has_display_icon(", "local function stop_timer(")
            + section("local function app_list_signature(", "local function start_app_list_watch(")
            + section("local function move(", "local launch_item\n") + """
            load_apps(nil, selected)
            function step(dir)
                if dir ~= 0 then move(dir) end
                local item = current_item()
                return item and item.id
            end
        """)
        return lua.globals()

    def test_only_visible_icons_are_opened(self):
        g = self.carousel(list("abcdefghijk"), "e")
        self.assertEqual(g.step(0), "e")
        self.assertEqual(g.probes, 3)
        self.assertFalse(g.resolve)
        self.assertEqual(g.step(1), "f")
        self.assertEqual(g.probes, 4)

    def test_skip_bad_icons_in_both_directions_and_wrap(self):
        g = self.carousel(["bad1","a","bad2","b","c","bad3","bad4","d","bad5"], "bad2")
        self.assertEqual([g.step(i) for i in (0,1,1,1,1,-1,-1,-1,-1)], list("abcdadcba"))
        self.assertIsNone(self.carousel(["bad1","bad2"]).step(1))
        self.assertEqual(self.carousel(["bad1","ok","bad2"]).step(-1), "ok")

    def test_reuse_only_matching_running_service(self):
        lua = LuaRuntime()
        lua.execute("""
            local DISPLAY_SCHEDULE_SERVICE_ID = "display_schedule"
            local DISPLAY_SCHEDULE_BUNDLE_VERSION = "1.11"
            local DISPLAY_SCHEDULE_BUNDLE_BUILD = "current"
            local DISPLAY_SCHEDULE_APP_DIR = "/sd/apps/display_schedule"
            local function read_info_value() return build end
            local function ensure_display_schedule_service() return false end
            app = {services=function() return services end,
                   start_service=function() started=true end}
        """ + section("local function version_parts(", "local function read_info_value(")
            + section("local function start_display_schedule_service(", "local SETTINGS =") + """
            function run(version, b)
                started, build = false, b
                services = version and {{id="display_schedule", running=true, version=version}} or {}
                start_display_schedule_service()
                return started
            end
        """)
        run = lua.globals().run
        self.assertFalse(run("1.11", "current"))
        self.assertTrue(run(None, "current"))
        self.assertTrue(run("1.10", "current"))
        self.assertTrue(run("1.11", "old"))


if __name__ == "__main__":
    unittest.main()
