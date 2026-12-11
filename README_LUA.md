# Lua Usage Guide

[English](#lua-usage-guide) | [简体中文](#lua-使用说明)

This document covers the Lua APIs most commonly used in scripts. See
[README_LVGL.md](README_LVGL.md) for LVGL widgets, styles, layouts, and animation APIs.

## Relationship to NodeMCU

This project follows NodeMCU module names and its event-driven style wherever practical. When a
detail is unclear, consult the NodeMCU ESP32 documentation first:

- NodeMCU ESP32 documentation: https://nodemcu.readthedocs.io/en/dev-esp32/

The APIs are divided into two groups to make them easier to learn:

- **Fully compatible APIs:** Names and calling conventions are generally consistent with
  NodeMCU ESP32, so the official module documentation can be used directly.
- **Extended APIs:** Modules added by this project or convenience extensions built on the
  NodeMCU style. This document is authoritative for these APIs.
- To report an issue, contact QQ group 780412532.

## Compatibility Quick Reference

- Fully compatible: `tmr`, `sjson`, `time`, `wifi`, `net`, `httpd`, `i2s`, `mqtt`
- Extended: `ram`, `file`, `http`, `websocket`, `zlib`, `np`, `viper`, `app`, `sys`,
  `key`, `imu`, `device`, `controller`, `ipc`; `ble` and `service_ui` are Service-only.

## Basic Conventions

- Built-in modules are already registered as global tables and do not need `require`. Examples
  include `tmr`, `file`, `wifi`, and `http`.
- Prefer explicit `/sd/...` file paths. Paths without a prefix are normally resolved relative
  to the SD-card root.
- Network, key, timer, and HTTPD callbacks run inside the Lua runtime. Do not block for long
  periods inside callbacks.
- Prefer `tmr` for periodic work. In long loops, use `app.exiting()` or `sleep(ms)` to detect
  exit requests.
- A common return convention is `value | nil, err`. Some compatibility APIs instead return a
  Boolean, raise an error, or report a status code through a callback; see the summaries below.

## Minimal Examples

Timer:

```lua
local t = tmr.create()

t:alarm(1000, tmr.ALARM_AUTO, function()
  print("tick", tmr.time())
end)
```

Wi-Fi connection:

```lua
wifi.mode(wifi.STATION, false)
wifi.start()

wifi.sta.on("got_ip", function(_, info)
  print("ip:", info.ip)
end)

wifi.sta.config({
  ssid = "mywifi",
  pwd = "12345678"
}, false)

wifi.sta.connect()
```

HTTP request:

```lua
http.get("https://example.com/", {}, function(code, body)
  if code ~= 200 or not body then
    print("http failed:", code)
    return
  end

  print(body)
end)
```

## Events and Resource Cleanup

- `tmr.delay(us)` busy-waits and is suitable only for very short hardware-timing delays. Do
  not use it for long delays in network, UI, or file operations.
- Call `timer:unregister()` when a `tmr.ALARM_AUTO` timer is no longer needed.
- Unregister handlers added with `app.on("key", fn)`, `key.on(...)`,
  `wifi.sta.on(...)`, or `socket:on(...)` when exiting or rebuilding a page.
- Files opened by a dynamic HTTPD handler must be closed when `body` generation completes.
  Static file serving and the Lua VM may access the same file concurrently, so dynamic reads
  offer more control.

## Fully Compatible APIs

### tmr Timers

Constants: `tmr.ALARM_SINGLE`, `tmr.ALARM_AUTO`, `tmr.ALARM_SEMI`.

Common APIs:

- `tmr.create() -> timer`
- `tmr.delay(us)`
- `tmr.now() -> us`
- `tmr.time() -> s`
- `tmr.softwd(seconds[, callback])`
- `tmr.wdclr()`
- `timer:alarm(interval_ms, mode, callback) -> bool`
- `timer:register(interval_ms, mode, callback)`
- `timer:start() -> bool`
- `timer:stop() -> bool`
- `timer:unregister()`
- `timer:interval(interval_ms)`
- `timer:state() -> started, mode | nil`

### sjson

`sjson` uses an exception-raising convention. Wrap it in `pcall` when parsing external input.

- `sjson.encode(value[, opts]) -> string`
- `sjson.decode(text[, opts]) -> value`
- `sjson.encoder(value[, opts]) -> encoder`
- `encoder:read([size]) -> string|nil`
- `sjson.decoder([opts]) -> decoder`
- `decoder:write(chunk) -> value|nil`
- `decoder:result() -> value`

### time

- `time.get() -> sec, usec`
- `time.set(sec[, usec])`
- `time.getlocal() -> table`
- `time.settimezone(timezone)`
- `time.initntp([server])`
- `time.ntpenabled() -> bool`
- `time.ntpstop()`
- `time.epoch2cal(sec) -> table`
- `time.cal2epoch(calendar) -> sec`

### wifi

A foreground app receives the complete `wifi` module. A background Service receives only the
read-only `wifi.sta.getmac()` API; all other Wi-Fi APIs and constants are unavailable there.

Common modes: `wifi.NULLMODE`, `wifi.STATION`, `wifi.SOFTAP`, `wifi.STATIONAP`.

- `wifi.mode(mode[, save])`
- `wifi.start()`
- `wifi.stop()`
- `wifi.getmode() -> mode`
- `wifi.getchannel() -> primary, secondary`
- `wifi.sta.config(cfg[, save])`
- `wifi.sta.connect()`
- `wifi.sta.disconnect()`
- `wifi.sta.getip() -> ip, netmask, gateway | nil`
- `wifi.sta.getmac() -> mac`
- `wifi.sta.scan(cfg, callback)`
- `wifi.sta.on(event, callback_or_nil)`
- `wifi.ap.config(cfg[, save])`
- `wifi.ap.getip() -> ip, netmask, gateway | nil`
- `wifi.ap.on(event, callback_or_nil)`

Common station events: `"start"`, `"stop"`, `"connected"`, `"disconnected"`, `"got_ip"`.

### net TCP/UDP

Constants: `net.TCP`, `net.UDP`. Common events: `"connection"`, `"receive"`, `"sent"`,
`"disconnection"`, `"dns"`.

- `net.createConnection([type[, secure]]) -> socket|udpsocket`
- `net.createServer([type[, timeout]]) -> server|udpsocket`
- `net.createUDPSocket() -> udpsocket`
- `net.dns.resolve(host, callback)`
- `socket:on(event, callback_or_nil)`
- `socket:connect(port, host)`
- `socket:send(data[, callback])`
- `socket:close()`
- `server:listen([port][, ip], callback)`
- `udpsocket:listen([port][, ip])`
- `udpsocket:send(port, ip, data)`

### httpd HTTP Server

`httpd` provides an HTTP server on the device. Static files are served from `webroot`, while
dynamic routes return response tables from Lua handlers.

- `httpd.start(config)`
- `httpd.stop()`
- `httpd.static(route, content_type) -> nil|err`
- `httpd.dynamic(method, route, handler) -> nil|err`
- `httpd.unregister(method, route) -> 1|nil`

Common `config` fields: `webroot`, `auto_index`, `max_handlers`.

Common dynamic-handler `req` fields: `method`, `uri`, `query`, `headers`, `getbody()`.

Common response-table fields: `status`, `type`, `headers`, `body`, `getbody`. Use either
`body` or `getbody`, not both.

### i2s

- `i2s.start(i2s_num, cfg[, callback])`
- `i2s.stop(i2s_num)`
- `i2s.read(i2s_num, size[, wait_ms]) -> string`
- `i2s.write(i2s_num, data)`
- `i2s.mute(i2s_num)`

Common `cfg` fields: `mode`, `rate`, `bits`, `channel`, `format`, `buffer_count`,
`buffer_len`, `data_out_pin`.

### uart Serial Input

`uart` is available only to foreground apps, and the serial-port ID is currently fixed at `0`.
`uart.read()` is nonblocking and returns `nil` when no data is available:

```lua
uart.setup(0, 115200)

local data = uart.read(0)       -- Read all data currently available
local part = uart.read(0, 32)   -- Read at most 32 bytes
local all  = uart.read(0, "*a") -- Read all data currently available
local line = uart.read(0, "*l") -- Read through newline or the currently available fragment
```

You can also receive data asynchronously through a newline delimiter. Callback data includes the
trailing `\n`:

```lua
uart.on("data", "\n", function(data)
  print("uart:", data)
end)

-- Stop listening
uart.on("data")
```

`uart.read()` and `uart.on()` consume the same serial input; do not use them at the same time.

### mqtt

Common events: `"connect"`, `"connfail"`, `"offline"`, `"message"`, `"suback"`,
`"unsuback"`, `"puback"`.

- `mqtt.Client(clientid, keepalive[, username[, password[, cleansession]]]) -> client`
- `client:on(event, callback_or_nil)`
- `client:connect(host[, port[, secure[, autoreconnect]]][, on_connect[, on_fail]]) -> bool`
- `client:publish(topic, payload, qos, retain[, callback]) -> bool`
- `client:subscribe(topic_or_table, qos_or_callback[, callback]) -> bool`
- `client:unsubscribe(topic_or_table[, callback]) -> bool`
- `client:lwt(topic, message[, qos[, retain]])`
- `client:close()`

## Extended APIs

### ram — shared PSRAM

Launcher, foreground apps and services share one in-memory store. Values survive app exits and disappear on restart or power loss. Prefix keys with your app ID and keep secrets out of the store. Every script can read and change any key.

```lua
local ok, err = ram.set("demo.page", 3)
local page = ram.get("demo.page") or 1
print(page, ram.info().free)
ram.remove("demo.page")
```

- `ram.set(key, value)` returns `true` on success. Values can be binary-safe strings, integers, floats or booleans. Use `json.encode` for tables.
- `ram.get(key)` returns the original value or `nil` for a missing key. Test `value == nil` to distinguish a missing key from `false`.
- `ram.remove(key)` returns `true` if it removed the key and `false` if it was absent.
- `ram.info()` returns the entry `count` and the payload quota in bytes (`used`, `free`, `limit`). Keys and record overhead are excluded. Actual free PSRAM may be lower.

Use string keys of 1–64 bytes. Up to 64 entries share a 256 KiB value quota, with a 64 KiB limit per value. Allocation is on demand. Invalid arguments, quota errors and allocation failures return `nil, err` and leave existing values intact. Each operation is atomic. Other scripts may write between calls.

Check `ram and ram.get and ram.set` on older firmware. Launcher saves the selected app ID in `launcher.selected` and uses `/sd/apps/.launcher-selected` only when those APIs are absent.

### file

`file` retains common NodeMCU file APIs and adds directory iteration, file status, and whole-file
reads and writes. Prefer `/sd/...` paths.

Core APIs:

- `file.open(path[, mode]) -> fd|nil`
- `file.close([fd])`
- `file.read([fd][, n_or_char]) -> string|nil`
- `file.readline([fd]) -> string|nil`
- `file.write([fd], data) -> true|nil`
- `file.writeline([fd], data) -> true|nil`
- `file.seek([fd][, whence[, offset]]) -> pos|nil`
- `file.flush([fd]) -> true|nil`
- `file.exists(path) -> bool`
- `file.list([pattern]) -> table`
- `file.mkdir(path) -> bool`
- `file.rmdir(path) -> bool`
- `file.remove(path)`
- `file.rename(old, new) -> bool`
- `file.fsinfo() -> remain, used, total`

Extended APIs:

- `file.listdir([dir]) -> array`
- `file.stat(path) -> table|nil`
- `file.getcontents(path) -> string|nil`
- `file.putcontents(path, contents) -> true|nil`

Common `mode` values: `"r"`, `"w"`, `"a"`, `"r+"`, `"w+"`, `"a+"`. Common `whence`
values: `"set"`, `"cur"`, `"end"`.

```lua
local fd = file.open("/sd/test.txt", "w+")
if fd then
  fd:writeline("hello")
  fd:seek("set", 0)
  print(fd:readline())
  fd:close()
end

for _, e in ipairs(file.listdir("/sd")) do
  print(e.name, e.size, e.is_dir)
end
```

### http Requests

`http` is a convenience request layer. Without a `callback`, it synchronously returns
`code, body, headers`. With a `callback`, it asynchronously calls
`callback(code, body, headers)`.

- `http.get(url[, options][, callback])`
- `http.post(url, options, body[, callback])`
- `http.put(url, options, body[, callback])`
- `http.delete(url[, options][, body][, callback])`
- `http.request(url, method[, options][, body][, callback])`
- `http.createConnection(url[, method][, options]) -> connection`

Common `options` fields: `headers`, `timeout`, `max_redirects`, `cert`, `bufsz`.

```lua
local code, body = http.get("http://example.com")
print("sync:", code, body)

http.post("https://httpbin.org/post", {
  headers = { ["Content-Type"] = "text/plain" }
}, "hello", function(code)
  print("post:", code)
end)
```

Connection objects are useful for streamed reads, connection reuse, or delayed acknowledgments:

- `connection:on(event[, callback])`
- `connection:request()`
- `connection:setmethod(method)`
- `connection:seturl(url)`
- `connection:setheader(name[, value])`
- `connection:setbody([data])`
- `connection:ack()`
- `connection:close()`

Event names: `"connect"`, `"headers"`, `"data"`, `"complete"`.

### websocket

- `websocket.createClient() -> client`
- `client:config(params)`
- `client:connect(url)`
- `client:on(event, callback_or_nil)`
- `client:send(message[, opcode]) -> nil|err`
- `client:close()`

Constants: `websocket.TEXT`, `websocket.BINARY`. Event names: `"connection"`,
`"receive"`, `"close"`.

### zlib Compression

- `zlib.isgzip(data) -> bool`
- `zlib.gunzip(data) -> string|nil, err`
- `zlib.inflate(data) -> string|nil, err`
- `zlib.crc32(data[, crc]) -> integer`

### np Array Computation

`np` provides simple array, matrix, FFT, and related computation. Direct array access uses Lua's
`1-based` indexing, while `viper.buf` remains `0-based`.

Creation and conversion:

- `np.array(table_or_array[, dtype]) -> array`
- `np.zeros(shape[, dtype]) -> array`
- `np.empty(shape[, dtype]) -> array`
- `np.frombuffer(buffer[, dtype[, count[, offset]]]) -> array`
- `np.shape(array) -> table`
- `array:shape() -> table`
- `array:to_table() -> table`
- `array:fill(value)`

Common computations:

- `np.add(a, b[, out])`
- `np.multiply(a, b[, out])`
- `np.divide(a, b[, out])`
- `np.sqrt(a[, out])`
- `np.square(a[, out])`
- `np.clip(a, min, max[, out])`
- `np.where(cond, x, y[, out])`
- `np.sum(a[, axis_or_options[, out]])`
- `np.matmul(a, b[, out])`
- `np.convolve2d(src, kernel[, out_or_options[, options]])`
- `np.hanning(M) -> array`
- `np.fft.rfft(a[, n]) -> re, im`
- `np.fft.rfftfreq(n[, d]) -> array`

```lua
local a = np.array({1, 2, 3})
local b = np.array({10, 20, 30})
local out = np.empty(np.shape(a))

np.add(a, b, out)
np.multiply(out, 2, out)

print(out:to_table()[1])
```

### viper Hot-Path Functions

`viper` compiles small C-like functions to machine code for use from Lua. Hot loops can run more
than 10 times faster than equivalent direct Lua code. The viper library is open source at
https://github.com/clocteck/esp32-viper.

- `viper.compile_c(source[, opts]) -> fn`
- `viper.buf(size) -> buffer`
- `buffer:len() -> bytes`
- `buffer:get8(index) / buffer:set8(index, value)`
- `buffer:get16(index) / buffer:set16(index, value)`
- `buffer:get32(index) / buffer:set32(index, value)`
- `buffer:getf32(index) / buffer:setf32(index, value)`

Buffer indexes are `0-based`. Pointer parameters accept `viper.buf` by default.

```lua
local src = [=[
uint32_t sum8(uint8_t *buf, int32_t n) {
  uint32_t sum = 0;
  for (int32_t i = 0; i < n; i = i + 1) {
    sum = sum + buf[i];
  }
  return sum;
}
]=]

local fn = viper.compile_c(src)
local buf = viper.buf(16)
buf:set8(0, 10)
buf:set8(1, 20)
print(fn(buf, buf:len()))
```

### app Management

`app` interacts with the application manager. Regular apps most often use it to detect or
request an exit, launch another app, and register app-level events.

- `app.exiting() -> bool`: Check for an exit request inside a long-running loop.
- `app.exit() -> true|nil, err`: Request that the current app exit.
- `app.on(name, callback_or_nil)`: Register or unregister an app event.
- `app.list() -> array`: Get the app list.
  - `app.list({icons=false})` skips icon-file probes and returns an empty `icon` field;
    other app fields remain available. The default retains icon paths and BMP fallback.
    Rescanning invalidates the icon cache.
- `app.current() -> table|nil`: Get information about the current app.
- `app.launch(id) -> true|nil, err`: Launch a specific app.
- `app.last_error() -> string|nil`: Read the most recent app error.
- `app.rescan() -> true|nil, err`: Rescan the app list.

`app.on(name, fn)` registers an app-level event. Registering the same `name` again replaces the
old callback. Use `app.on(name, nil)` or `app.on(name)` to unregister it. Unregister handlers
created by the page before the page or app exits.

Common events:

- `app.on("key", function(name, evt_type, evt_code, ts_ms) ... end)`: Generic key event.
  `name` is always `"key"`, and `evt_type`/`evt_code` correspond to constants in the `key`
  module. Prefer `key.on()` for ordinary key handling.
- `app.on("imu", function(name, roll, pitch, gx, gy, gz, ts_ms) ... end)`: IMU orientation
  event. `roll` and `pitch` are zero-calibrated degrees. The current source publishes only
  `roll` and `pitch`; `gx`, `gy`, and `gz` are reserved and normally `0`.

`app.on` is a lightweight generic event channel. If Lua has not dispatched an event yet, only
the newest pending data for the same event name is retained. Do not block for long periods in a
callback. For high-rate events, update state in the callback and perform expensive work in the
main loop or a timer.

```lua
app.on("imu", function(_, roll, pitch, gx, gy, gz, ts_ms)
  print("tilt:", roll, pitch, ts_ms)
end)

-- Unregister before destroying the page or exiting the app
app.on("imu", nil)
```

### imu Raw Samples

Apps and Services can read the latest successful sample without `require` or a new I2C read:

```lua
local ax, ay, az, gx, gy, gz, timestamp_ms, seq = imu.raw()
if ax == nil then
  print(ay) -- "not_ready"
else
  print(ax, ay, az, gx, gy, gz, timestamp_ms, seq)
end
```

The six axes are signed 16-bit register counts, not calibrated orientation values.
At the current ranges, divide acceleration by 4096 for g and gyro by 64 for degrees/second.
The existing task attempts sampling about every 60 ms. Failed/paused sampling retains the old
sample: use changes in `seq` and sample age to detect freshness. Timestamp and sequence are
32-bit wrapping counters, exposed as signed Lua integers; do not compare sequence magnitude.
On older firmware, check `imu and imu.raw` before calling it.

## BLE Services, Controllers, and IPC

The low-level `ble` module is registered only for background Services. API names and IRQ numbers
follow MicroPython, including `ble.gap_scan()`, `ble.gap_connect()`, `ble.gattc_*()`, and
`ble.irq()`. A foreground app does not scan for or connect to BLE directly; it consumes the
normalized controller state published by a Service.

Only one Lua BLE owner or Host BLE session may own the transport system-wide, including within
the same Service. This is a central/GATT-client subset inspired by MicroPython, not its complete
Bluetooth API; it does not expose advertising or GATT-server APIs.

| Lua API | Purpose |
| --- | --- |
| `ble.active([enabled])`, `ble.config(table_or_key)` | Controller activation / configuration |
| `ble.irq(fn_or_nil)` | Register/remove `fn(irq, data)`; data has named fields and array entries |
| `ble.gap_scan(ms[, interval_us[, window_us[, active]]])` | Start scanning; `ble.gap_scan(nil)` stops it |
| `ble.gap_connect(addr_type, addr[, timeout_ms])` | Start connecting; default timeout 5000 ms |
| `ble.gap_disconnect(conn)`, `ble.gap_pair(conn[, async])` | Disconnect / pair (asynchronous by default) |
| `ble.gattc_discover_services(conn[, uuid])` | Discover services |
| `ble.gattc_discover_characteristics(conn, start_handle, end_handle[, uuid])` | Discover characteristics |
| `ble.gattc_discover_descriptors(conn, start_handle, end_handle)` | Discover descriptors |
| `ble.gattc_read(conn, value_handle)` | Start reading; receive data through IRQ |
| `ble.gattc_write(conn, value_handle, data[, mode])` | Binary-string write; mode 0=no response, 1=with response |
| `ble.gattc_exchange_mtu(conn)` | Request MTU exchange |

Most operations return `true` when accepted or `nil, err` on failure; completion is reported by
IRQ, not by the initial return. Invalid argument types/ranges may raise Lua errors. `active()`
returns a Boolean; successful `irq()` registration/removal returns no values. Callbacks run on
the owning Lua task, not in an ISR. Configuration keys include `mtu`, `rxbuf`, `bond`, `mitm`,
`le_secure`, `io`, `addr_mode`, and `gap_name`; `mac` is a read-only query.
Addresses returned in events are text such as `AA:BB:CC:DD:EE:FF`; connection input also accepts
a six-byte binary string. UUID input accepts integers or short/full UUID strings.

Long read/write, connection-parameter updates, bond removal and connected RSSI are currently
Host-only, not Lua `ble` functions. See [BLE ABI](README_HOST_ABI.md#ble-abi-quick-reference).

When subscribing to notifications, use `ble.gattc_discover_descriptors()` to find UUID `0x2902`.
After receiving `IRQ_GATTC_DESCRIPTOR_RESULT=13`, write the CCCD through
`ble.gattc_write()`. Do not assume the descriptor handle is the characteristic value handle
plus one.

Write `string.char(1, 0)` for Notify or `string.char(2, 0)` for Indicate, normally with mode 1
so `IRQ_GATTC_WRITE_DONE` confirms completion. Mode 0 does not produce that completion event.
Notify and Indicate both arrive as `IRQ_GATTC_NOTIFY=18`; `data.indication` distinguishes them.
Read/Notify data is a binary string in `data.data`; check `data.truncated` before decoding.

A Service publishes state through `controller.publish`, which exists only in a Service:

```lua
controller.publish("ble-main", {
  connected = true,
  buttons = 0x00000001,
  lx = 0, ly = 0, rx = 0, ry = 0,
  lt = 0, rt = 0,
  name = "My Controller",
  device_id = "AA:BB:CC:DD:EE:FF",
})
```

If `pressed/released` is omitted, the lower layer computes edges from the previous `buttons`
value. Only one Service may publish each source. When a Service exits, it automatically publishes
`connected=false` once and releases all buttons.

A foreground app reads or subscribes to state as follows:

```lua
local state = controller.state("ble-main")

controller.on("ble-main", function(source, event)
  if event.pressed ~= 0 then
    print(source, event.buttons, event.pressed)
  end
end)

-- Unregister when the page or app is destroyed
controller.on("ble-main", nil)
```

State fields include `seq/timestamp_ms/connected/buttons/pressed/released`, dual sticks
`lx/ly/rx/ry`, triggers `lt/rt`, and `name/device_id/source`. `controller.sources()` returns
the list of currently published sources.

Stick values are `-32768..32767`; triggers are `0..65535`. Button-bit meaning is defined by the
publishing Service, not by BLE. For example, hidpad uses `ble-main` and publishes calibrated,
mapped input; its `.so` handles BLE/HID while Lua handles Web/IPC and `controller.publish`.
Those module commands and Web routes are application APIs, not built-in `ble` functions.

The mapping page and Service communicate through binary-safe IPC. Endpoints are globally unique
and each payload is limited to 1024 bytes. A mapping can be transferred with
`json.encode/decode`:

```lua
-- BLE Service
ipc.listen("ble-controller", function(topic, payload, timestamp_ms)
  if topic == "set_mapping" then
    local mapping = json.decode(payload)
    -- Validate and save the mapping, then apply it before subsequent publishes.
  end
end)

-- Settings page
local ok, err = ipc.send("ble-controller", "set_mapping", json.encode(mapping))

-- Release the owned endpoint when the Service/page exits
ipc.listen("ble-controller", nil)
```

`ipc.endpoints()` lists current endpoints. If an endpoint with the same name is owned by another
Lua state, `ipc.listen()` returns `nil, err`.

When an app, Service, or Launcher changes state, the application manager sends an event to the
fixed `app-lifecycle` endpoint. Entering an app produces `launcher.stopped` followed by
`app.started`; exiting produces `app.stopped` followed by `launcher.started`. Services use
`service.started` and `service.stopped`. The payload is JSON containing `id` and
`instance_id`. Launcher always uses `{"id":"launcher","instance_id":0}`:

```lua
ipc.listen("app-lifecycle", function(topic, payload, timestamp_ms)
  local event = json.decode(payload)
  print(topic, event.id, event.instance_id, timestamp_ms)
end)
```

Use the service and WebUI APIs as needed: `app.services()`, `app.start_service(id)`,
`app.stop_service(id_or_instance)`, `app.route_base()`, and `app.set_home_exit(enabled)`.
The lower layer detects WebUI availability from whether the current app registers the
`route_base .. "/"` home route.

If a Service with the same ID is already running, `app.start_service(id)` restarts the old
instance. A Service whose manifest sets `autostart_service=true` is considered persistent. If it
exits or is stopped, the application manager starts it again after about two seconds. To disable
it for an extended period, turn off that manifest option or uninstall the corresponding Service.

### Service Canvas

Only a background Service has `service_ui`. It owns at most one RGB565 chroma-key Canvas on
the system overlay layer; it cannot use the foreground widget tree.

| API | Result / behavior |
| --- | --- |
| `service_ui.acquire(x, y, w, h)` | `canvas_id` or `nil, err`; initially hidden and transparent |
| `service_ui.show(id)` | Boolean; show and bring the Canvas to the front |
| `service_ui.hide(id)` | Boolean; hide without releasing its buffer |
| `service_ui.clear(id)` | No return values; fill with the transparent color, without hiding |
| `service_ui.is_visible(id)` | Boolean visibility state |
| `service_ui.release(id)` | Boolean; release the Canvas and invalidate its ID |

The area must fit the 320x240 display (`x/y >= 0`, `w/h > 0`). Reacquiring the same area returns
the existing ID; to move/resize, release it first. Non-owned/stale IDs raise Lua errors.
`service_ui.TRANSPARENT_COLOR` (also `SERVICE_UI_TRANSPARENT_COLOR`) is the color key, not alpha.
Service teardown releases its Canvas automatically; explicitly release it when no longer needed.

After successful acquisition, the Service gets a restricted drawing set: `lv_canvas_frame_begin/end`,
`fill_bg`, `set_px_color`, `blit_rgb565`, `draw_rect/line/arc/text` (all with the `lv_canvas_` prefix).
It does not get `lv_canvas_create`, widget-tree APIs, image-handle drawing, transform or blur.
Only draw into the owned ID; bracket each frame and stop timers before releasing it.

```lua
local canvas, err = service_ui.acquire(0, 0, 320, 40)
if not canvas then print(err); return end
lv_canvas_frame_begin(canvas)
service_ui.clear(canvas)
lv_canvas_draw_text(canvas, 8, 8, 304, "Service ready", {color=0xFFFFFF, font_size=14})
lv_canvas_frame_end(canvas)
service_ui.show(canvas)
-- When finished: stop drawing timers, then service_ui.release(canvas).
```

### Service UI and HOME

HOME is routed only to the owner of the topmost visible Service Canvas. If that Service registered
a matching `key.on(key.HOME, ...)` or `app.on("key", ...)` handler, the complete HOME gesture is
delivered to the Service; its Canvas remains visible and the foreground app does not also receive
the gesture. If there is no listener, the firmware hides the Canvas.

```lua
local canvas, err = service_ui.acquire(0, 0, 320, 240)
if not canvas then print(err); return end
service_ui.show(canvas)

key.on(key.HOME, function(evt_type, timestamp_ms)
  if evt_type == key.SHORT then
    -- The Service handles it. Call service_ui.hide(canvas) explicitly when appropriate.
    service_ui.hide(canvas)
  end
end)

-- After unregistering, HOME returns to firmware-controlled Canvas hiding.
key.off(key.HOME)
```

A Service may receive `key.START`, `key.SHORT`, `key.LONG_START`, `key.LONG_REPEAT`, and
`key.LONG_END`. Even when `key.on()` specifies only one event type, the Service takes ownership
of the complete HOME gesture. The callback runs asynchronously in the Service's Lua task; the
firmware does not wait synchronously for Lua to return.

### device Credentials

Both foreground apps and background Services can use `device.credentials`. The device ID and
device key are stored together as one NVS record, and a system worker performs Flash access.

```lua
local ok, err = device.credentials.set({
  device_id = "device-001",
  device_key = "secret-key"
})

local credentials, load_err = device.credentials.get()
if credentials then
  print(credentials.device_id)
elseif load_err then
  print("load failed", load_err)
else
  -- First boot or credentials already cleared
end

local cleared, clear_err = device.credentials.clear()
```

- `set(credentials) -> true | nil, err`: `device_id` and `device_key` must both be strings of
  at least one byte, with limits of 64 and 256 bytes respectively.
- `get() -> credentials | nil [, err]`: Returns only `nil` on first boot or after clearing;
  storage errors return `nil, err`.
- `clear() -> true | nil, err`: Returns `true` even when no credentials exist.

### sys Device Control

`sys` provides device-level status and simple controls. Avoid repeatedly changing brightness,
CPU frequency, or the LED inside a high-frequency loop.

- Version and status: `sys.version()`, `sys.usage()`.
- Screen brightness: `sys.setbrightness(level)`, `sys.getbrightness()`.
- Master volume: `sys.getvolume() -> 0..100`, `sys.setvolume(integer) -> true | nil, err`.
- Volume persistence: `sys.getvolumestate() -> {volume, revision, pending, saved, error}`.
- CPU frequency: `sys.setcpufreq(mhz)`, `sys.getcpufreq()`.
- RGB LED: `sys.setled(r, g, b)`, `sys.setled("#RRGGBB")`, `sys.setled()`,
  `sys.getled()`.

#### Master-volume behavior (firmware 1.213)

The getter reads cached firmware memory, without accessing SD. At startup, the firmware reads
`volume` from `/sd/apps/settings.json` once; the default is 25, and 0 means mute.
The setter accepts integers from 0 to 100, updates the cache immediately, and coalesces saves
after about 500 ms without changes. It preserves other settings fields.

Available in both foreground apps and Services. An out-of-range integer returns `nil, err`;
an argument that cannot be checked as a Lua integer raises a Lua argument error. Check
`getvolumestate()` after a successful setter rather than treating acceptance as durable saving.

`true` means the update was accepted, not that it was persisted. `getvolumestate()` returns:

- `volume`: the current value; `revision`: the in-memory change revision.
- `pending`: whether a save is pending; `saved`: whether the current value has been saved.
- `error`: an empty string when no error is reported, otherwise the persistence error.

On SD save failure, `pending` remains true and saving is retried after about 5 seconds.
Malformed settings JSON is not overwritten. Do not replace the JSON file to change the active
volume; use the setter. The firmware's `.tmp`/`.bak` files are recovery helpers, not independent
settings sources.

HTTP equivalents: `GET /audio/api/settings` and `POST /audio/api/settings?volume=35`.
Responses include `ok`, `api_version=1`, and the state fields above. Invalid parameters return
400; unsupported methods return 405.

POST takes `volume` from the query string, not a JSON body. `HEAD` is also supported for reads.
The route is firmware-owned and does not require the DevTools service.

The firmware stores the shared setting but does not scale PCM. Each audio app must apply it
once to its own gain. Polling every 200 ms and applying only changed values is sufficient;
unregister the timer on exit. Feature-detect `getvolume`/`setvolume` for older firmware.
See [the shared adapter](mjpeg_player/package/volume.lua) and the
[README example](README.md#firmware-master-volume).

### key Input

`key` handles physical-key events for the current Lua app. Prefer this module for key input.

- `key.on(code, fn)`: Listen to one key; the callback is `fn(evt_type, ts_ms)`.
- `key.on(fn)`: Listen to all keys; the callback is `fn(code, evt_type, ts_ms)`.
- `key.off(code)`: Stop listening to a specific key.
- `key.off()`: Remove all key listeners registered by the current app.
- `key.off(code, type)`: Unregister one event type precisely; most scripts rarely need this.

Key constants: `key.LEFT`, `key.RIGHT`, `key.UP`, `key.DOWN`, `key.HOME`.
Event constants: `key.START`, `key.SHORT`, `key.LONG_START`, `key.LONG_REPEAT`,
`key.LONG_END`, `key.EXIT`.

Event meanings:

- `key.START`: Press started.
- `key.SHORT`: Released after a short press.
- `key.LONG_START`: Long-press threshold reached; currently about `800ms`.
- `key.LONG_REPEAT`: Repeated during a long press; currently about every `200ms`.
- `key.LONG_END`: Released after a long press.
- `key.EXIT`: System exit event; regular apps normally do not handle it separately.

```lua
key.on(key.LEFT, function(evt_type, ts_ms)
  if evt_type == key.SHORT then
    print("left short", ts_ms)
  elseif evt_type == key.LONG_REPEAT then
    print("left repeat", ts_ms)
  end
end)

key.on(key.HOME, function(evt_type)
  if evt_type == key.SHORT then
    app.exit()
  end
end)
```

### Global Helper Functions

- `millis() -> integer`
- `sleep(ms) -> bool`
- `print(...)`
- `lv_lvgl_monitor_reset()`
- `lv_lvgl_monitor_get() -> render_cnt, time_sum_ms, px_sum, last_time_ms, last_px`

### UI

Lua UI code directly uses global `lv_*` functions and LVGL constants. See
[README_LVGL.md](README_LVGL.md) for the unified reference covering widgets, layouts, styles,
events, animations, GIFs, canvas, and related APIs.

---

# Lua 使用说明

[English](#lua-usage-guide) | [简体中文](#lua-使用说明)

本文只说明 Lua 脚本中常用接口的写法。LVGL 控件、样式、布局和动画接口见 `README_LVGL.md`。

## 与 NodeMCU 的关系

本项目的 Lua 接口尽量沿用 NodeMCU 的模块命名和事件驱动风格。遇到细节不确定时，优先参考 NodeMCU ESP32 文档：

- NodeMCU ESP32 文档：https://nodemcu.readthedocs.io/en/dev-esp32/

本文按学习成本分成两类：

- `完全兼容接口`：名称、调用风格和 NodeMCU ESP32 基本一致，可以直接按官方模块文档理解。
- `扩展接口`：本项目新增模块，或在 NodeMCU 风格上做了便捷扩展；这些接口以本文为准。
- 有问题可以联系q群 780412532 反馈

## 兼容速查


- 完全兼容：`tmr`、`sjson`、`time`、`wifi`、`net`、`httpd`、`i2s`、`mqtt`。
- 扩展接口：`ram`、`file`、`http`、`websocket`、`zlib`、`np`、`viper`、`app`、`sys`、`key`、`imu`、`device`、`controller`、`ipc`；`ble` 和 `service_ui` 仅供 Service 使用。

## 基本约定

- 内置模块已经注册为全局表，不需要 `require`，例如 `tmr`、`file`、`wifi`、`http`。
- 文件路径建议显式使用 `/sd/...`。未写前缀时通常按 SD 根目录处理。
- 网络、按键、定时器、HTTPD 等回调都在 Lua 运行时里执行，回调中不要长时间阻塞。
- 周期任务优先使用 `tmr`。长循环里要用 `app.exiting()` 或 `sleep(ms)` 判断是否退出。
- 常见返回风格是 `value | nil, err`，但部分兼容接口使用 `bool`、抛错或回调状态码，见下方返回值速查。


## 最小示例

定时器：

```lua
local t = tmr.create()

t:alarm(1000, tmr.ALARM_AUTO, function()
  print("tick", tmr.time())
end)
```

WiFi 连接：

```lua
wifi.mode(wifi.STATION, false)
wifi.start()

wifi.sta.on("got_ip", function(_, info)
  print("ip:", info.ip)
end)

wifi.sta.config({
  ssid = "mywifi",
  pwd = "12345678"
}, false)

wifi.sta.connect()
```

HTTP 请求：

```lua
http.get("https://example.com/", {}, function(code, body)
  if code ~= 200 or not body then
    print("http failed:", code)
    return
  end

  print(body)
end)
```



## 事件与资源释放

- `tmr.delay(us)` 是忙等，只适合很短的硬件时序等待；网络、UI、文件操作中不要用它做长延时。
- `tmr.ALARM_AUTO` 定时器不用时调用 `timer:unregister()`。
- `app.on("key", fn)`、`key.on(...)`、`wifi.sta.on(...)`、`socket:on(...)` 注册后，退出或重建页面时要解绑。
- HTTPD 动态 handler 里打开的文件要在 `body` 生成结束时关闭。静态文件服务和 Lua VM 可能并发访问同一文件，动态读取更可控。

## 完全兼容接口

### tmr 定时器

常量：`tmr.ALARM_SINGLE`、`tmr.ALARM_AUTO`、`tmr.ALARM_SEMI`。

常用接口：

- `tmr.create() -> timer`
- `tmr.delay(us)`
- `tmr.now() -> us`
- `tmr.time() -> s`
- `tmr.softwd(seconds[, callback])`
- `tmr.wdclr()`
- `timer:alarm(interval_ms, mode, callback) -> bool`
- `timer:register(interval_ms, mode, callback)`
- `timer:start() -> bool`
- `timer:stop() -> bool`
- `timer:unregister()`
- `timer:interval(interval_ms)`
- `timer:state() -> started, mode | nil`

### sjson

`sjson` 按抛错风格使用，解析外部输入时建议配合 `pcall`。

- `sjson.encode(value[, opts]) -> string`
- `sjson.decode(text[, opts]) -> value`
- `sjson.encoder(value[, opts]) -> encoder`
- `encoder:read([size]) -> string|nil`
- `sjson.decoder([opts]) -> decoder`
- `decoder:write(chunk) -> value|nil`
- `decoder:result() -> value`

### time 时间

- `time.get() -> sec, usec`
- `time.set(sec[, usec])`
- `time.getlocal() -> table`
- `time.settimezone(timezone)`
- `time.initntp([server])`
- `time.ntpenabled() -> bool`
- `time.ntpstop()`
- `time.epoch2cal(sec) -> table`
- `time.cal2epoch(calendar) -> sec`

### wifi

前台 App 注册完整 `wifi` 模块；后台 Service 仅注册只读的 `wifi.sta.getmac()`，其它 WiFi 接口和常量均不可用。

常用模式：`wifi.NULLMODE`、`wifi.STATION`、`wifi.SOFTAP`、`wifi.STATIONAP`。

- `wifi.mode(mode[, save])`
- `wifi.start()`
- `wifi.stop()`
- `wifi.getmode() -> mode`
- `wifi.getchannel() -> primary, secondary`
- `wifi.sta.config(cfg[, save])`
- `wifi.sta.connect()`
- `wifi.sta.disconnect()`
- `wifi.sta.getip() -> ip, netmask, gateway | nil`
- `wifi.sta.getmac() -> mac`
- `wifi.sta.scan(cfg, callback)`
- `wifi.sta.on(event, callback_or_nil)`
- `wifi.ap.config(cfg[, save])`
- `wifi.ap.getip() -> ip, netmask, gateway | nil`
- `wifi.ap.on(event, callback_or_nil)`

常用 station 事件：`"start"`、`"stop"`、`"connected"`、`"disconnected"`、`"got_ip"`。

### net TCP/UDP

常量：`net.TCP`、`net.UDP`。常用事件：`"connection"`、`"receive"`、`"sent"`、`"disconnection"`、`"dns"`。

- `net.createConnection([type[, secure]]) -> socket|udpsocket`
- `net.createServer([type[, timeout]]) -> server|udpsocket`
- `net.createUDPSocket() -> udpsocket`
- `net.dns.resolve(host, callback)`
- `socket:on(event, callback_or_nil)`
- `socket:connect(port, host)`
- `socket:send(data[, callback])`
- `socket:close()`
- `server:listen([port][, ip], callback)`
- `udpsocket:listen([port][, ip])`
- `udpsocket:send(port, ip, data)`

### httpd HTTP 服务

`httpd` 用于设备端 HTTP 服务。静态文件从 `webroot` 下提供，动态路由由 Lua handler 返回响应 table。

- `httpd.start(config)`
- `httpd.stop()`
- `httpd.static(route, content_type) -> nil|err`
- `httpd.dynamic(method, route, handler) -> nil|err`
- `httpd.unregister(method, route) -> 1|nil`

`config` 常用字段：`webroot`、`auto_index`、`max_handlers`。

动态 handler 常用 `req` 字段：`method`、`uri`、`query`、`headers`、`getbody()`。

响应 table 常用字段：`status`、`type`、`headers`、`body`、`getbody`。`body` 和 `getbody` 二选一。


### i2s

- `i2s.start(i2s_num, cfg[, callback])`
- `i2s.stop(i2s_num)`
- `i2s.read(i2s_num, size[, wait_ms]) -> string`
- `i2s.write(i2s_num, data)`
- `i2s.mute(i2s_num)`

`cfg` 常用字段：`mode`、`rate`、`bits`、`channel`、`format`、`buffer_count`、`buffer_len`、`data_out_pin`。

### uart 串口读取

`uart` 仅供前台应用使用，当前串口 id 固定为 `0`。`uart.read()` 是非阻塞读取，
没有可用数据时返回 `nil`：

```lua
uart.setup(0, 115200)

local data = uart.read(0)       -- 读取当前全部可用数据
local part = uart.read(0, 32)   -- 最多读取 32 字节
local all  = uart.read(0, "*a") -- 读取当前全部可用数据
local line = uart.read(0, "*l") -- 读取到换行符或当前可用片段
```

也可以按换行符异步接收，回调数据包含结尾的 `\n`：

```lua
uart.on("data", "\n", function(data)
  print("uart:", data)
end)

-- 取消监听
uart.on("data")
```

`uart.read()` 和 `uart.on()` 会消费同一串口输入，不要同时使用。

### mqtt

常用事件：`"connect"`、`"connfail"`、`"offline"`、`"message"`、`"suback"`、`"unsuback"`、`"puback"`。

- `mqtt.Client(clientid, keepalive[, username[, password[, cleansession]]]) -> client`
- `client:on(event, callback_or_nil)`
- `client:connect(host[, port[, secure[, autoreconnect]]][, on_connect[, on_fail]]) -> bool`
- `client:publish(topic, payload, qos, retain[, callback]) -> bool`
- `client:subscribe(topic_or_table, qos_or_callback[, callback]) -> bool`
- `client:unsubscribe(topic_or_table[, callback]) -> bool`
- `client:lwt(topic, message[, qos[, retain]])`
- `client:close()`

## 扩展接口

### ram 共享 PSRAM

Launcher、前台应用和后台服务都能直接使用。退出应用后数据仍保留，重启或断电后清空。所有 Lua 脚本都能读写同一组键，建议用应用 ID 做前缀，不存密钥。

```lua
local ok, err = ram.set("demo.page", 3)
local page = ram.get("demo.page") or 1
print(page, ram.info().free)
ram.remove("demo.page")
```

- `ram.set(key, value)` 成功返回 `true`。支持字符串（含二进制）、整数、浮点数和布尔值。表可用 `json.encode` 转成字符串。
- `ram.get(key)` 返回原类型的值，键不存在时返回 `nil`。用 `value == nil` 区分缺失和 `false`。
- `ram.remove(key)` 删除成功返回 `true`，键不存在返回 `false`。
- `ram.info()` 返回 `count`（条数）、`used`、`free`、`limit`（值的已用、剩余、总配额，单位为字节）。配额不含键和管理开销，`free` 只表示配额余额。

键为 1–64 字节的字符串，最多 64 条，单值最多 64 KiB，值合计最多 256 KiB。按需分配 PSRAM。参数错误、超限或分配失败返回 `nil, err`，写入失败保留原值。单次操作受锁保护，多次调用之间其他脚本可修改同一个键。

兼容旧固件时检查 `ram and ram.get and ram.set`。Launcher 用 `launcher.selected` 记录选中的应用 ID，仅在接口缺失时使用 `/sd/apps/.launcher-selected`。

### file 文件

`file` 保留 NodeMCU 常用文件接口，同时增加目录遍历、文件状态和整文件读写。路径优先写 `/sd/...`。

核心接口：

- `file.open(path[, mode]) -> fd|nil`
- `file.close([fd])`
- `file.read([fd][, n_or_char]) -> string|nil`
- `file.readline([fd]) -> string|nil`
- `file.write([fd], data) -> true|nil`
- `file.writeline([fd], data) -> true|nil`
- `file.seek([fd][, whence[, offset]]) -> pos|nil`
- `file.flush([fd]) -> true|nil`
- `file.exists(path) -> bool`
- `file.list([pattern]) -> table`
- `file.mkdir(path) -> bool`
- `file.rmdir(path) -> bool`
- `file.remove(path)`
- `file.rename(old, new) -> bool`
- `file.fsinfo() -> remain, used, total`

扩展接口：

- `file.listdir([dir]) -> array`
- `file.stat(path) -> table|nil`
- `file.getcontents(path) -> string|nil`
- `file.putcontents(path, contents) -> true|nil`

`mode` 常用值：`"r"`、`"w"`、`"a"`、`"r+"`、`"w+"`、`"a+"`。`whence` 常用值：`"set"`、`"cur"`、`"end"`。

```lua
local fd = file.open("/sd/test.txt", "w+")
if fd then
  fd:writeline("hello")
  fd:seek("set", 0)
  print(fd:readline())
  fd:close()
end

for _, e in ipairs(file.listdir("/sd")) do
  print(e.name, e.size, e.is_dir)
end
```

### http 请求

`http` 是便捷请求层。无 `callback` 时同步返回 `code, body, headers`；有 `callback` 时异步调用 `callback(code, body, headers)`。

- `http.get(url[, options][, callback])`
- `http.post(url, options, body[, callback])`
- `http.put(url, options, body[, callback])`
- `http.delete(url[, options][, body][, callback])`
- `http.request(url, method[, options][, body][, callback])`
- `http.createConnection(url[, method][, options]) -> connection`

`options` 常用字段：`headers`、`timeout`、`max_redirects`、`cert`、`bufsz`。

```lua
local code, body = http.get("http://example.com")
print("sync:", code, body)

http.post("https://httpbin.org/post", {
  headers = { ["Content-Type"] = "text/plain" }
}, "hello", function(code)
  print("post:", code)
end)
```

连接对象适合流式读取、复用连接或延迟 ack：

- `connection:on(event[, callback])`
- `connection:request()`
- `connection:setmethod(method)`
- `connection:seturl(url)`
- `connection:setheader(name[, value])`
- `connection:setbody([data])`
- `connection:ack()`
- `connection:close()`

事件名：`"connect"`、`"headers"`、`"data"`、`"complete"`。

### websocket

- `websocket.createClient() -> client`
- `client:config(params)`
- `client:connect(url)`
- `client:on(event, callback_or_nil)`
- `client:send(message[, opcode]) -> nil|err`
- `client:close()`

常量：`websocket.TEXT`、`websocket.BINARY`。事件名：`"connection"`、`"receive"`、`"close"`。

### zlib 压缩

- `zlib.isgzip(data) -> bool`
- `zlib.gunzip(data) -> string|nil, err`
- `zlib.inflate(data) -> string|nil, err`
- `zlib.crc32(data[, crc]) -> integer`

### np 数组计算

`np` 用于简单数组、矩阵、FFT 等计算。数组直接访问是 Lua 风格 `1-based`，`viper.buf` 仍是 `0-based`。

创建与转换：

- `np.array(table_or_array[, dtype]) -> array`
- `np.zeros(shape[, dtype]) -> array`
- `np.empty(shape[, dtype]) -> array`
- `np.frombuffer(buffer[, dtype[, count[, offset]]]) -> array`
- `np.shape(array) -> table`
- `array:shape() -> table`
- `array:to_table() -> table`
- `array:fill(value)`

常用计算：

- `np.add(a, b[, out])`
- `np.multiply(a, b[, out])`
- `np.divide(a, b[, out])`
- `np.sqrt(a[, out])`
- `np.square(a[, out])`
- `np.clip(a, min, max[, out])`
- `np.where(cond, x, y[, out])`
- `np.sum(a[, axis_or_options[, out]])`
- `np.matmul(a, b[, out])`
- `np.convolve2d(src, kernel[, out_or_options[, options]])`
- `np.hanning(M) -> array`
- `np.fft.rfft(a[, n]) -> re, im`
- `np.fft.rfftfreq(n[, d]) -> array`

```lua
local a = np.array({1, 2, 3})
local b = np.array({10, 20, 30})
local out = np.empty(np.shape(a))

np.add(a, b, out)
np.multiply(out, 2, out)

print(out:to_table()[1])
```

### viper 热路径函数

`viper` 用于把短小的 C-like 函数编译成机器码后给 Lua 调用，热点循环比直接lua代码快10倍以上。
viper库已在github上开源，可以参考 https://github.com/clocteck/esp32-viper

- `viper.compile_c(source[, opts]) -> fn`
- `viper.buf(size) -> buffer`
- `buffer:len() -> bytes`
- `buffer:get8(index) / buffer:set8(index, value)`
- `buffer:get16(index) / buffer:set16(index, value)`
- `buffer:get32(index) / buffer:set32(index, value)`
- `buffer:getf32(index) / buffer:setf32(index, value)`

buffer 下标使用 `0-based`。指针参数默认传 `viper.buf`。

```lua
local src = [=[
uint32_t sum8(uint8_t *buf, int32_t n) {
  uint32_t sum = 0;
  for (int32_t i = 0; i < n; i = i + 1) {
    sum = sum + buf[i];
  }
  return sum;
}
]=]

local fn = viper.compile_c(src)
local buf = viper.buf(16)
buf:set8(0, 10)
buf:set8(1, 20)
print(fn(buf, buf:len()))
```

### app 应用管理

`app` 用于和应用管理器交互。普通 app 最常用的是判断退出、主动退出、启动其他 app、注册 app 级事件。

- `app.exiting() -> bool`：长循环里判断是否正在退出。
- `app.exit() -> true|nil, err`：请求退出当前 app。
- `app.on(name, callback_or_nil)`：注册或取消 app 事件。
- `app.list() -> array`：获取 app 列表。
  - `app.list({icons=false})` 跳过图标文件探测，返回空 `icon`，其余应用字段仍保留。
    默认调用保留图标路径和 BMP 回退；重扫会使图标缓存失效。
- `app.current() -> table|nil`：获取当前 app 信息。
- `app.launch(id) -> true|nil, err`：启动指定 app。
- `app.last_error() -> string|nil`：读取最近一次 app 错误。
- `app.rescan() -> true|nil, err`：重新扫描 app 列表。

`app.on(name, fn)` 用于注册 app 级事件；同一个 `name` 重复注册会替换旧回调。`app.on(name, nil)` 或 `app.on(name)` 用于解绑。退出页面或 app 前建议解绑自己注册的事件。

当前常用事件：

- `app.on("key", function(name, evt_type, evt_code, ts_ms) ... end)`：通用按键事件。`name` 固定为 `"key"`，`evt_type`/`evt_code` 对应 `key` 模块常量。普通按键交互优先用 `key.on()`。
- `app.on("imu", function(name, roll, pitch, gx, gy, gz, ts_ms) ... end)`：IMU 姿态事件。`roll`/`pitch` 单位为度，已做零点校正；当前事件源只推送 `roll`/`pitch`，`gx`/`gy`/`gz` 为预留值，通常是 `0`。

`app.on` 是轻量通用事件通道，同名事件在 Lua 未及时分发前只保留最新一条 pending 数据。回调里不要写长时间阻塞逻辑，高频处理建议只更新状态，耗时工作放到主循环或定时器里。

```lua
app.on("imu", function(_, roll, pitch, gx, gy, gz, ts_ms)
  print("tilt:", roll, pitch, ts_ms)
end)

-- 页面销毁或 app 退出前解绑
app.on("imu", nil)
```

### imu 原始采样

前台 App 和后台 Service 均可直接读取最后一次成功采样，无需 `require`，不触发 I2C：

```lua
local ax, ay, az, gx, gy, gz, timestamp_ms, seq = imu.raw()
if ax == nil then
  print(ay) -- "not_ready"
else
  print(ax, ay, az, gx, gy, gz, timestamp_ms, seq)
end
```

六轴为有符号 16 位寄存器计数，不是校准后的姿态值。当前量程下，加速度除以 4096
得到 g，角速度除以 64 得到度/秒。现有任务约每 60ms 尝试采样，失败或暂停时保留旧值；
用 `seq` 是否变化及样本年龄判断新鲜度。时间戳和序号均为 32 位回绕计数，在 Lua 中
按有符号整数返回，不要用序号大小比较先后。兼容旧固件时先检查 `imu and imu.raw`。

## BLE Service、controller 与 IPC

低层 `ble` 只在后台 Service 运行时注册。API 命名和 IRQ 编号参考 MicroPython：
`ble.gap_scan()`、`ble.gap_connect()`、`ble.gattc_*()`、`ble.irq()`。前台 app 不直接
扫描或连接 BLE，而是读取 Service 发布的标准化手柄状态。

全系统只允许一个 Lua BLE owner 或一个 Host BLE session 占用传输层，同一 Service 内
也不能同时占用。这里只是参考 MicroPython 的 central/GATT client 子集，不是完整的
Bluetooth API；未暴露广播和 GATT server 接口。

| Lua API | 用途 |
| --- | --- |
| `ble.active([enabled])`、`ble.config(table_or_key)` | 控制器启停 / 配置 |
| `ble.irq(fn_or_nil)` | 注册/移除 `fn(irq, data)`；data 同时有命名字段和数组项 |
| `ble.gap_scan(ms[, interval_us[, window_us[, active]]])` | 启动扫描；`ble.gap_scan(nil)` 停止 |
| `ble.gap_connect(addr_type, addr[, timeout_ms])` | 发起连接，默认超时 5000ms |
| `ble.gap_disconnect(conn)`、`ble.gap_pair(conn[, async])` | 断开 / 配对，配对默认异步 |
| `ble.gattc_discover_services(conn[, uuid])` | 发现服务 |
| `ble.gattc_discover_characteristics(conn, start_handle, end_handle[, uuid])` | 发现特征 |
| `ble.gattc_discover_descriptors(conn, start_handle, end_handle)` | 发现描述符 |
| `ble.gattc_read(conn, value_handle)` | 发起读取，数据由 IRQ 返回 |
| `ble.gattc_write(conn, value_handle, data[, mode])` | 二进制字符串写入，mode 0=无响应、1=有响应 |
| `ble.gattc_exchange_mtu(conn)` | 请求 MTU 交换 |

多数操作接受请求后返回 `true`，失败返回 `nil, err`；完成结果由 IRQ 报告，不由初始返回值
代表。参数类型/范围错误可能抛出 Lua 异常。`active()` 返回布尔值，`irq()` 成功注册/移除
不返回值。回调在所属 Lua 任务执行，不在 ISR 中执行。配置键包括 `mtu`、`rxbuf`、`bond`、
`mitm`、`le_secure`、`io`、`addr_mode`、`gap_name`；`mac` 为只读查询。
事件地址为 `AA:BB:CC:DD:EE:FF` 形式文本；连接参数也接受 6 字节二进制字符串。
UUID 输入接受整数、短 UUID 文本或完整 UUID 文本。

长读写、连接参数调整、删除配对和连接 RSSI 目前仅由 Host 提供，不是 Lua `ble` 函数。
见 [BLE ABI](README_HOST_ABI.md#ble-abi-速查)。

订阅通知时可用 `ble.gattc_discover_descriptors()` 查找 UUID `0x2902`，收到
`IRQ_GATTC_DESCRIPTOR_RESULT=13` 后再通过 `ble.gattc_write()` 写 CCCD；不要固定假设
descriptor 句柄等于特征 value handle 加一。

Notify 写 `string.char(1, 0)`，Indicate 写 `string.char(2, 0)`，通常使用 mode 1 并等待
`IRQ_GATTC_WRITE_DONE` 确认；mode 0 不产生该完成事件。Notify/Indicate 都通过
`IRQ_GATTC_NOTIFY=18` 返回，由 `data.indication` 区分。Read/Notify 的二进制内容位于
`data.data`，解码前检查 `data.truncated`。

Service 发布状态（`controller.publish` 只在 Service 中存在）：

```lua
controller.publish("ble-main", {
  connected = true,
  buttons = 0x00000001,
  lx = 0, ly = 0, rx = 0, ry = 0,
  lt = 0, rt = 0,
  name = "My Controller",
  device_id = "AA:BB:CC:DD:EE:FF",
})
```

若省略 `pressed/released`，底层会根据前一次 `buttons` 自动计算边沿。每个 source 只能由
一个 Service 发布；Service 退出时会自动发布一次 `connected=false`、释放全部按钮。

前台 app 读取或订阅：

```lua
local state = controller.state("ble-main")

controller.on("ble-main", function(source, event)
  if event.pressed ~= 0 then
    print(source, event.buttons, event.pressed)
  end
end)

-- 页面或 app 销毁时解绑
controller.on("ble-main", nil)
```

状态字段包括 `seq/timestamp_ms/connected/buttons/pressed/released`、双摇杆
`lx/ly/rx/ry`、扳机 `lt/rt`、`name/device_id/source`。`controller.sources()` 返回当前
已发布 source 列表。

摇杆范围为 `-32768..32767`，扳机为 `0..65535`。按钮位含义由发布 Service 定义，
不是 BLE 协议规定。例如 hidpad 使用 `ble-main` 发布校准、映射后的输入：`.so` 处理
BLE/HID，Lua 处理 Web/IPC 和 `controller.publish`；模块命令和 Web 路由不是内置 `ble` API。

映射页面与 Service 之间使用二进制安全 IPC。endpoint 全局唯一，单条 payload 最大
1024 字节；映射可用 `json.encode/decode` 传输：

```lua
-- BLE Service
ipc.listen("ble-controller", function(topic, payload, timestamp_ms)
  if topic == "set_mapping" then
    local mapping = json.decode(payload)
    -- 校验并保存 mapping，后续 publish 前应用。
  end
end)

-- 设置页面
local ok, err = ipc.send("ble-controller", "set_mapping", json.encode(mapping))

-- Service/页面退出时释放自己监听的 endpoint
ipc.listen("ble-controller", nil)
```

`ipc.endpoints()` 可查看当前 endpoint；同名 endpoint 被其它 Lua 状态机持有时，
`ipc.listen()` 返回 `nil, err`。

应用、Service 和 Launcher 切换时，应用管理器会向固定 endpoint `app-lifecycle`
发送事件。进入应用依次收到 `launcher.stopped`、`app.started`，退出应用依次收到
`app.stopped`、`launcher.started`；Service 使用 `service.started` 和
`service.stopped`。payload 是包含 `id` 和 `instance_id` 的 JSON，Launcher 固定为
`{"id":"launcher","instance_id":0}`：

```lua
ipc.listen("app-lifecycle", function(topic, payload, timestamp_ms)
  local event = json.decode(payload)
  print(topic, event.id, event.instance_id, timestamp_ms)
end)
```

服务和 WebUI 相关接口按需使用：`app.services()`、`app.start_service(id)`、`app.stop_service(id_or_instance)`、`app.route_base()`、`app.set_home_exit(enabled)`。WebUI 是否可用由底层根据当前 app 注册的 `route_base .. "/"` 首页路由自动识别。
`app.start_service(id)` 遇到同 id service 已运行时会重启旧实例。
manifest 设置 `autostart_service=true` 的 Service 会被视为常驻服务；退出或停止后，应用管理器会在约 2 秒内再次拉起。需要长期停用时应关闭该 manifest 配置或卸载对应 Service。

### Service Canvas 服务画布

只有后台 Service 有 `service_ui`，每个 Service 最多持有一张系统浮层上的 RGB565
色键透明 Canvas，不能操作前台 widget 对象树。

| 接口 | 返回值 / 行为 |
| --- | --- |
| `service_ui.acquire(x, y, w, h)` | `canvas_id` 或 `nil, err`；初始隐藏且透明 |
| `service_ui.show(id)` | 布尔值；显示并置于 Canvas 浮层前端 |
| `service_ui.hide(id)` | 布尔值；隐藏但不释放缓冲 |
| `service_ui.clear(id)` | 无返回值；填充透明色，不隐藏 |
| `service_ui.is_visible(id)` | 可见状态布尔值 |
| `service_ui.release(id)` | 布尔值；释放画布，原 ID 失效 |

区域须位于 320x240 屏幕内（`x/y >= 0`、`w/h > 0`）。相同区域再次 acquire 返回原 ID；
移动或改变尺寸须先 release。非所属/失效 ID 会抛出 Lua 异常。
`service_ui.TRANSPARENT_COLOR`（别名 `SERVICE_UI_TRANSPARENT_COLOR`）为色键，不是 alpha。
Service 退出时自动释放画布；不再使用时也应主动释放。

acquire 成功后才注册受限绘图子集：`lv_canvas_frame_begin/end`、`fill_bg`、`set_px_color`、
`blit_rgb565`、`draw_rect/line/arc/text`（均以 `lv_canvas_` 为前缀）。不提供
`lv_canvas_create`、对象树、图片 handle 绘制、transform 或 blur。
只向所属 ID 绘图，每帧配对 begin/end，释放前先停止绘图定时器。

```lua
local canvas, err = service_ui.acquire(0, 0, 320, 40)
if not canvas then print(err); return end
lv_canvas_frame_begin(canvas)
service_ui.clear(canvas)
lv_canvas_draw_text(canvas, 8, 8, 304, "Service ready", {color=0xFFFFFF, font_size=14})
lv_canvas_frame_end(canvas)
service_ui.show(canvas)
-- 用完后：先停绘图定时器，再 service_ui.release(canvas)。
```

### Service UI 与 HOME

HOME 只交给最上层可见 Service Canvas 的 owner。该 Service 注册了匹配的
`key.on(key.HOME, ...)` 或 `app.on("key", ...)` 时，整次 HOME 手势会投递给
Service，Canvas 保持显示且前台 App 不会同时收到；没有监听时由固件隐藏 Canvas。

```lua
local canvas, err = service_ui.acquire(0, 0, 320, 240)
if not canvas then print(err); return end
service_ui.show(canvas)

key.on(key.HOME, function(evt_type, timestamp_ms)
  if evt_type == key.SHORT then
    -- Service 自己处理；需要关闭时主动调用 service_ui.hide(canvas)。
    service_ui.hide(canvas)
  end
end)

-- 取消监听后，HOME 恢复为由固件隐藏 Canvas。
key.off(key.HOME)
```

Service 可收到 `key.START`、`key.SHORT`、`key.LONG_START`、`key.LONG_REPEAT` 和
`key.LONG_END`。即使 `key.on()` 只指定其中一种事件类型，Service 也会接管整次
HOME 手势；回调异步运行在 Service Lua 任务中，固件不会同步等待 Lua 返回。

### device 设备凭据

前台 App 和后台 Service 都可以使用 `device.credentials`。设备编号与设备密钥作为一条记录整体保存到 NVS，Flash 访问由系统 worker 执行。

```lua
local ok, err = device.credentials.set({
  device_id = "device-001",
  device_key = "secret-key"
})

local credentials, load_err = device.credentials.get()
if credentials then
  print(credentials.device_id)
elseif load_err then
  print("load failed", load_err)
else
  -- 首次开机或已经清除
end

local cleared, clear_err = device.credentials.clear()
```

- `set(credentials) -> true | nil, err`：`device_id`、`device_key` 必须同时为 1 字节以上的字符串，长度上限分别为 64、256 字节。
- `get() -> credentials | nil [, err]`：首次开机或已清除时只返回 `nil`；存储错误返回 `nil, err`。
- `clear() -> true | nil, err`：不存在凭据时也返回 `true`。

### sys 设备控制

`sys` 用于设备级状态和简单控制，不建议在高频循环里频繁调整亮度、CPU 频率或 LED。

- 版本和状态：`sys.version()`、`sys.usage()`。
- 屏幕亮度：`sys.setbrightness(level)`、`sys.getbrightness()`。
- 统一音量：`sys.getvolume() -> 0..100`、`sys.setvolume(integer) -> true | nil, err`。
- 音量保存状态：`sys.getvolumestate() -> {volume, revision, pending, saved, error}`。
- CPU 频率：`sys.setcpufreq(mhz)`、`sys.getcpufreq()`。
- RGB LED：`sys.setled(r, g, b)`、`sys.setled("#RRGGBB")`、`sys.setled()`、`sys.getled()`。

#### 统一音量行为（固件 1.213）

getter 只读取固件缓存，不访问 SD。启动时从 `/sd/apps/settings.json` 的 `volume`
字段读取一次，缺省为 25；0 为静音。setter 接受 0–100 的整数，立即更新内存，
连续变化停止约 500ms 后合并保存，保留设置文件中的其他字段。

前台 App 和后台 Service 均可使用。整数越界返回 `nil, err`，无法按 Lua 整数检查的参数
会抛出参数异常；setter 成功后应查询 `getvolumestate()`，不要把接受请求视为持久化完成。

返回 `true` 表示已接受，不代表已保存。`getvolumestate()` 返回：

- `volume`：当前音量；`revision`：内存中的设置修订号。
- `pending`：是否等待保存；`saved`：当前值是否已保存。
- `error`：无错误时为空字符串，否则为保存错误信息。

SD 保存失败时 `pending=true`，约 5 秒后重试；损坏的 JSON 不会被覆盖。
不要通过替换 JSON 文件修改运行中的音量，应调用 setter。固件的 `.tmp`/`.bak`
文件仅用于安全提交和失败恢复，不是独立的设置源。

HTTP 等价接口：`GET /audio/api/settings`、`POST /audio/api/settings?volume=35`。
响应包含 `ok`、`api_version=1` 及上述状态字段；非法参数返回 400，不支持的方法返回 405。

POST 从查询字符串读取 `volume`，不解析 JSON body；读取也支持 `HEAD`。
该路由由固件提供，不需要 DevTools 服务。

固件只维护共享设置，不自动缩放 PCM。音频 App 应把统一值映射到自己的增益，并且只应用一次。
可每 200ms 检查一次、仅在变化时更新；退出时注销定时器。兼容旧固件时检测
`getvolume`/`setvolume` 是否存在。参考[共享适配器](mjpeg_player/package/volume.lua)
和 [README 示例](README.md#固件统一音量)。

### key 按键

`key` 用于当前 Lua app 的物理按键事件。优先用 `key` 模块处理按键。

- `key.on(code, fn)`：监听指定按键，回调参数为 `fn(evt_type, ts_ms)`。
- `key.on(fn)`：监听所有按键，回调参数为 `fn(code, evt_type, ts_ms)`。
- `key.off(code)`：取消指定按键的监听。
- `key.off()`：取消当前 app 注册的全部按键监听。
- `key.off(code, type)`：按事件类型精确解绑，一般脚本很少需要。

按键常量：`key.LEFT`、`key.RIGHT`、`key.UP`、`key.DOWN`、`key.HOME`。
事件常量：`key.START`、`key.SHORT`、`key.LONG_START`、`key.LONG_REPEAT`、`key.LONG_END`、`key.EXIT`。

事件含义：

- `key.START`：按下开始。
- `key.SHORT`：短按释放。
- `key.LONG_START`：长按达到阈值，当前底层阈值约 `800ms`。
- `key.LONG_REPEAT`：长按期间重复触发，当前底层周期约 `200ms`。
- `key.LONG_END`：长按释放。
- `key.EXIT`：系统退出类事件，普通 app 通常不用单独处理。

```lua
key.on(key.LEFT, function(evt_type, ts_ms)
  if evt_type == key.SHORT then
    print("left short", ts_ms)
  elseif evt_type == key.LONG_REPEAT then
    print("left repeat", ts_ms)
  end
end)

key.on(key.HOME, function(evt_type)
  if evt_type == key.SHORT then
    app.exit()
  end
end)
```



### 全局辅助函数

- `millis() -> integer`
- `sleep(ms) -> bool`
- `print(...)`
- `lv_lvgl_monitor_reset()`
- `lv_lvgl_monitor_get() -> render_cnt, time_sum_ms, px_sum, last_time_ms, last_px`

### UI

Lua UI 直接使用全局 `lv_*` 函数和 LVGL 常量。控件创建、布局、样式、事件、动画、GIF、canvas 等接口统一查看 `README_LVGL.md`。

Device resources: [HoloCubic platform](https://clocteck.com/pages/holocubic) · [ClocTeck website](https://clocteck.com/)
