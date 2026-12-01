"""Host-only tests: no firmware build or device access."""
from pathlib import Path
import os
import unittest
from lupa.lua54 import LuaRuntime

SOURCE = Path(os.environ.get("LAUNCHER_MAIN") or
              Path(__file__).resolve().parent / "../package/main.lua").read_text(encoding="utf-8")


def part(start, end):
    return start + SOURCE.split(start, 1)[1].split(end, 1)[0]


CONSTANTS = "\n".join(line for line in SOURCE.splitlines()
                      if line.startswith(("local AP_POLICY_", "local AP_IP_WAIT_MS", "local AUTOSTART_"))
                      and "SETTINGS" not in line)
CODE = "\n".join((
    part("local function stop_timer(", "local function schedule_anim_done("),
    part("local launch_item\n", "local function rescan_apps("),
))


class AutostartApTests(unittest.TestCase):
    def boot(self, ap_enabled=False, ip_at=None, wifi=True, manual_at=None, autostart=True, stuck=False):
        lua = LuaRuntime(unpack_returned_tuples=True)
        g = lua.globals()
        g.AP_PREF, g.IP_AT, g.HAS_WIFI, g.AUTO, g.STUCK = ap_enabled, ip_at, wifi, autostart, stuck
        lua.execute(CONSTANTS + """
            local AP_PREFERRED_ENABLED, AUTOSTART_ENABLED, AUTOSTART_APP_ID = AP_PREF, AUTO, 'demo'
            local STATE = {autostart_fired=false, apps={}}
            now, mode, launches, launched_at, launched_id, timers = 0, 'APSTA', 0, nil, nil, {}
            local function text_or(v, d) if v == nil or v == '' then return d or '' end return tostring(v) end
            local function path_exists() return false end
            local function current_item() return {id='manual'} end
            function millis() return now end
            tmr = {ALARM_AUTO=1, ALARM_SINGLE=2, create=function()
                local t = {}
                function t:alarm(ms, kind, fn) self.ms, self.kind, self.fn, self.due = ms, kind, fn, now + ms; timers[#timers+1] = self end
                function t:stop() self.fn = nil end
                function t:unregister() self.fn = nil end
                return t
            end}
            if HAS_WIFI then
                wifi = {STATION='STA', STATIONAP='APSTA', mode=function(m) mode = m end,
                    sta={getip=function() if IP_AT and now >= IP_AT then return '10.0.0.2' end end}}
            end
            app = {list=function() return {{id='demo', kind='app'}} end, launch=function(id)
                launches, launched_at, launched_id = launches + 1, now, id
                -- Launching an app ends Launcher and with it all of its timers.
                for _, t in ipairs(timers) do t.fn = nil end
                return true
            end}
        """ + CODE + """
            function run(manual_at)
                start_ap_policy()
                if STUCK then STATE.ap_policy_timer = {stop=function() end, unregister=function() end} end
                schedule_autostart()
                for ms = 1, 20000 do
                    now = ms
                    if ms == manual_at then launch_current() end
                    for _, t in ipairs(timers) do
                        if t.fn and ms >= t.due then
                            local fn = t.fn
                            if t.kind == tmr.ALARM_AUTO then t.due = t.due + t.ms else t.fn = nil end
                            fn(t)
                        end
                    end
                end
            end
        """)
        g.run(manual_at)
        return g

    def test_syntax(self):
        LuaRuntime().execute("assert(load(...))", SOURCE)

    def test_ap_is_off_when_ip_arrives_after_autostart_delay(self):
        for ip_at in (300, 900, 2500, 5000):
            state = self.boot(ip_at=ip_at)
            self.assertEqual((state.mode, state.launched_id, state.launches), ("STA", "demo", 1), ip_at)
            self.assertLess(state.launched_at, max(ip_at, 750) + 600)

    def test_ap_stays_on_without_network_and_app_still_starts(self):
        state = self.boot()
        self.assertEqual((state.mode, state.launched_id, state.launches), ("APSTA", "demo", 1))
        self.assertLessEqual(state.launched_at, 7000)

    def test_ap_preferred_on_is_not_delayed(self):
        state = self.boot(ap_enabled=True, ip_at=2500)
        self.assertEqual((state.mode, state.launched_at), ("APSTA", 200))

    def test_without_wifi_module_is_not_delayed(self):
        self.assertEqual(self.boot(wifi=False).launched_at, 200)

    def test_autostart_does_not_wait_forever(self):
        state = self.boot(stuck=True)
        self.assertEqual(state.launches, 1)
        self.assertLessEqual(state.launched_at, 7000)

    def test_manual_launch_cancels_autostart(self):
        state = self.boot(ip_at=4000, manual_at=1500)
        self.assertEqual((state.launched_id, state.launches), ("manual", 1))

    def preselect(self, select_id, index=1, ids=("first", "noicon", "demo", "last")):
        lua = LuaRuntime(unpack_returned_tuples=True)
        g = lua.globals()
        g.ids, g.select_id, g.index = lua.table_from(ids), select_id, index
        lua.execute("""
            local STATE = {index=index, apps={}}
            local function text_or(v, d) if v == nil or v == '' then return d or '' end return tostring(v) end
            local function has_display_icon(item) return item.id ~= 'noicon' end
            local function show_initial_labels() end
            local clamp_index
            app = {list=function() local l = {} for i, id in ipairs(ids) do l[i] = {id=id} end return l end}
            renders = 0
            local function render_initial() renders = renders + 1; shown = STATE.apps[STATE.index].id end
        """ + part("local function clamp_index()", "local function current_item()")
            .replace("local function clamp_index", "function clamp_index", 1)
            + part("local function app_list_signature(", "local function start_app_list_watch(")
            + "\nload_apps(nil, select_id)")
        self.assertEqual(g.renders, 1)
        return g.shown

    def test_autostart_app_is_shown_while_waiting(self):
        self.assertIn("load_apps(nil, should_autostart() and AUTOSTART_APP_ID or nil)", SOURCE)
        self.assertEqual(self.preselect("demo"), "demo")

    def test_preselection_falls_back_to_current_index(self):
        self.assertEqual(self.preselect(None), "first")
        self.assertEqual(self.preselect(None, index=3), "last")
        self.assertEqual(self.preselect("noicon"), "first")
        self.assertEqual(self.preselect("missing"), "first")

    def test_disabled_autostart(self):
        state = self.boot(ip_at=2500, autostart=False)
        self.assertEqual((state.mode, state.launches), ("STA", 0))


if __name__ == "__main__":
    unittest.main()
