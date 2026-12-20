# Host ABI Dynamic Module Interface

[English](#host-abi-dynamic-module-interface) | [简体中文](#host-abi-动态模块接口)

The Host ABI is designed for ESP32-S3 `.so` dynamic modules stored in an app's `modules/`
directory. It lets C/C++ modules directly use host capabilities such as files, I2S, tasks,
sockets, network-interface state, and mDNS. It is suitable for audio/video streaming, protocol
stacks, and other hot paths that should not be affected by fluctuations in foreground Lua
scheduling.

Only C functions, fixed-width integers, POD structures, and opaque handles cross the ABI
boundary. Arduino C++ objects do not. A module must not link directly against the firmware's
internal `SD`, `Serial`, LVGL, or lwIP symbols.

## Headers and Compatibility

Download the [standalone module_abi.h](xiaozhi/src/module_abi.h) and put it on the
module's include path. Use `#include "module_abi.h"` in C or C++. The file contains
the BLE and networking declarations. No additional project headers or firmware checkout
are needed. The SDK is a build dependency and stays out of `package/`.

Firmware maintainers generate `sdk/dynmod/module_abi.h` with
`python tools/dynmod/export_sdk.py`. The internal `src/dynmod/module_abi.h` depends
on sibling headers and cannot be copied alone. Updating the SDK requires no firmware
reflash. A device only exposes the functions implemented by its installed firmware.

The current ABI version is `MODULE_SDK_VERSION == 0x00030000`. Functions are resolved
individually through stable `MODULE_PROC_*` IDs. `module_host_api_v2` is only a module-local
cache table and is not passed as one complete structure across the `.so` boundary. The host can
therefore append optional capabilities without changing existing IDs.

## Module Directory and Loading

Example deployment:

```text
/sd/apps/my_app/
├── app.info
├── main.lua
└── modules/
    └── stream.so
```

Lua currently loads a module through an explicit absolute path:

```lua
local stream = require("/sd/apps/my_app/modules/stream.so")
```

## Required Exports

Every module exports the following four C symbols:

```c
const module_manifest_t *module_query_v1(void);

int32_t module_create_v2(module_host_resolve_v2_fn resolve,
                         void *resolve_ctx,
                         const module_open_info_t *info,
                         void **out_instance);

int32_t module_luaopen_v1(void *instance, lua_State *L);

void module_destroy_v1(void *instance);
```

The lifecycle order is:

```text
query -> create -> luaopen -> use the module from Lua -> destroy -> dlclose
```

- `module_query_v1()` returns a static `module_manifest_t`.
- `module_create_v2()` resolves the Host API, allocates an instance, and writes it to
  `out_instance`.
- `module_luaopen_v1()` returns `MODULE_OK` on success and leaves the module table on top of
  the Lua stack.
- `module_destroy_v1()` stops tasks, closes connections, unregisters mDNS/BLE, and releases the
  instance. No module code may execute after it returns.

Minimal C example. Export all four symbols with default visibility. For C++, use `extern "C"` linkage.

```c
#include "module_abi.h"

typedef struct demo_instance_t {
    module_host_api_v2 host;
    uint32_t owner;
} demo_instance_t;

static const module_manifest_t manifest = {
    MODULE_MANIFEST_MAGIC,
    MODULE_SDK_VERSION,
    sizeof(module_manifest_t),
    "demo",
    "0.1.0",
    "Host ABI demo",
    0,
    MODULE_BOOTSTRAP_ABI_VERSION,
};

const module_manifest_t *module_query_v1(void)
{
    return &manifest;
}

int32_t module_create_v2(module_host_resolve_v2_fn resolve,
                         void *resolve_ctx,
                         const module_open_info_t *info,
                         void **out_instance)
{
    demo_instance_t *instance;
    module_host_api_v2 host;
    int32_t err;

    if (!resolve || !out_instance) return MODULE_ERR_INVALID_ARG;
    *out_instance = NULL;

    err = module_sdk_resolve_host_v2(resolve, resolve_ctx, &host);
    if (err != MODULE_OK) return err;

    instance = (demo_instance_t *)host.heap.calloc(
        1, sizeof(*instance), MODULE_HEAP_INTERNAL | MODULE_HEAP_8BIT);
    if (!instance) return MODULE_ERR_NO_MEMORY;

    instance->host = host;
    if (info && info->size >= offsetof(module_open_info_t, owner_token) + sizeof(info->owner_token))
        instance->owner = info->owner_token;
    *out_instance = instance;
    return MODULE_OK;
}

int32_t module_luaopen_v1(void *instance, lua_State *L)
{
    demo_instance_t *demo = (demo_instance_t *)instance;
    demo->host.lua.newtable(L);
    return MODULE_OK;
}

void module_destroy_v1(void *instance)
{
    demo_instance_t *demo = (demo_instance_t *)instance;
    if (demo) demo->host.heap.free(demo);
}
```

The networking, BLE, directory, and synchronization groups are optional. Successful resolution
does not mean every optional function is available. Check function pointers before using them:

```c
if (!instance->host.socket.open || !instance->host.socket.poll) {
    return MODULE_ERR_UNSUPPORTED;
}
```

## Host API Groups

| Group | APIs | Description |
| --- | --- | --- |
| `serial` | `write/print/println/flush` | Serial logging and binary output |
| `sd` | `begin/mounted/mount_point/exists/mkdir/remove/rename/open` | SD filesystem entry points |
| `file` | `close/available/read/write/seek/position/size_bytes/flush/is_directory` | Opaque file handles |
| `display` | `width/height/get_caps/acquire/release/startWrite/pushImageDMA/endWrite/fillScreen/setAddrWindow/pushPixelsDMA/tryPushPixelsDMA/dmaBusy` | Exclusive direct RGB565 output; try-DMA/busy queries are optional |
| `audio` | `begin/write/available/end` | Reserved; a real PCM bridge is not connected yet |
| `time` | `millis/micros/delay/yield` | Time and task yielding |
| `heap` | `malloc/calloc/realloc/free/free_size/largest_free_block` | Allocation with Internal, PSRAM, DMA, and other capabilities |
| `task` | `create/remove/yield/delay/create_ex` | Host-managed module tasks |
| `lua` | `gettop/settop/type`, check/push, table/global, registry, closure, userdata, and more | Register a Lua table during `luaopen`; `newuserdata` is optional |
| `i2s` | `begin/write/read/availableForWrite/flush/mute/end` | Audio input and output |
| `diag` | `update_context/set_rom_path/heartbeat` | Diagnostic context after a crash |
| `dir` | `open/open_next/name/path/is_dir/size_bytes/close` | Optional directory iteration |
| `ble` | `open/close`, `gap_*`, `gattc_*`, `event_poll` | Optional for foreground apps and Services, subject to owner permissions |
| `sync` | `create_counting/create_mutex/take/give/destroy` | Optional opaque synchronization objects |
| `socket` | `open/bind/listen/accept/connect/recv/recvfrom/send/sendto/poll/setsockopt/getsockname/shutdown/close` | Optional IPv4 TCP/UDP |
| `netif` | `get_snapshot/wait_event` | Optional network-interface snapshots and race-free event waiting |
| `mdns` | `service_register/service_update_txt/service_unregister` | Optional service publication |
| `runtime` | `event_post/event_cancel` | Optional worker-to-Lua callback notification |
| `imu` | `readRaw` | Optional cached raw six-axis sample |
| `bt` | `open/gap_scan/event_poll/close` | Classic Bluetooth for authorized Services |
| `ble_link` | `connect/poll/subscribe/close` | Individual BLE links |
| `ble_peripheral` | `adv_start/gatts_register/peripheral_poll` | Advertising and GATT server |
| `mesh` | `start/join/info/get/set/poll/close` | BLE Mesh nodes |
| `net` | `resolve/open/accept/connect_timeout/close` | DNS, socket extensions and mDNS |
| `http` | `create/open/fetch_headers/read/close` | HTTP and HTTPS clients |
| `tls` | `connect/read/write/close` | TLS streams |
| `httpd` | `route/poll/send/unroute` | HTTP and WebSocket server routes |
| `ws` | `open/connected/send/poll/close` | WebSocket client |
| `mqtt` | `open/subscribe/publish/poll/close` | MQTT client |

These groups are optional. For calls taking an owner, save `info->owner_token` during
`module_create_v2`. Keep handles with that owner. Run blocking network calls on workers.
For WebSocket and MQTT, `open` starts the connection. Wait for `MODULE_NET_CLIENT_CONNECTED`
or a positive `connected` result before sending. Close handles before unloading.

Use the `module_abi.h` synchronized into the module project as the authority for exact
prototypes, structures, and constants. The following sections focus on the newer networking
interfaces and lifecycle rules that are easy to get wrong.

## Socket API

The Socket API is a blocking IPv4 API intended for worker tasks created through
`host->task.create/create_ex()`. Avoid blocking for long periods in `module_luaopen_v1()` or
on the Lua callback stack.

```c
int32_t open(uint32_t type, module_socket_handle_t *out_socket);
int32_t bind(module_socket_handle_t socket, const module_socket_addr_t *local_addr);
int32_t listen(module_socket_handle_t socket, uint32_t backlog);
int32_t accept(module_socket_handle_t listener,
               module_socket_handle_t *out_socket,
               module_socket_addr_t *out_peer_addr);
int32_t connect(module_socket_handle_t socket, const module_socket_addr_t *peer_addr);
int32_t recv(module_socket_handle_t socket, void *buf, size_t capacity,
             size_t *out_received);
int32_t recvfrom(module_socket_handle_t socket, void *buf, size_t capacity,
                 size_t *out_received, module_socket_addr_t *out_peer_addr);
int32_t send(module_socket_handle_t socket, const void *data, size_t len,
             size_t *out_sent);
int32_t sendto(module_socket_handle_t socket, const void *data, size_t len,
               const module_socket_addr_t *peer_addr, size_t *out_sent);
int32_t poll(module_socket_poll_item_t *items, size_t count,
             uint32_t timeout_ms, size_t *out_ready);
int32_t setsockopt(module_socket_handle_t socket, uint32_t option, int32_t value);
int32_t getsockname(module_socket_handle_t socket,
                    module_socket_addr_t *out_local_addr);
int32_t shutdown(module_socket_handle_t socket, uint32_t how);
int32_t close(module_socket_handle_t socket);
```

### Types and Addresses

```c
MODULE_SOCKET_TYPE_STREAM       /* TCP */
MODULE_SOCKET_TYPE_DGRAM        /* UDP */
MODULE_SOCKET_INVALID           /* -1 */
```

`module_socket_addr_t.address[4]` stores bytes in dotted-decimal order. For example,
`192.168.1.20` is `{192, 168, 1, 20}`. `port` uses host byte order; do not call
`htons()`. Zero-initialize every size-versioned ABI structure, then set
`size = sizeof(struct)`:

```c
module_socket_addr_t peer = {0};
peer.size = sizeof(peer);
peer.address[0] = 192;
peer.address[1] = 168;
peer.address[2] = 1;
peer.address[3] = 20;
peer.port = 7000;
```

The current interface accepts numeric IPv4 addresses only and does not provide DNS hostname
resolution.

### Poll Events

```c
MODULE_SOCKET_POLL_READ
MODULE_SOCKET_POLL_WRITE
MODULE_SOCKET_POLL_ERROR
MODULE_SOCKET_POLL_HANGUP
```

Populate `size/socket/events` in every `module_socket_poll_item_t`; the host writes back
`revents`. A timeout is not an error: `poll()` returns `MODULE_OK` with
`out_ready == 0`. `count` must not exceed the current firmware's lwIP socket limit. A module
must not hard-code a larger array count.

### Socket Options

```c
MODULE_SOCKET_OPT_REUSE_ADDR
MODULE_SOCKET_OPT_BROADCAST
MODULE_SOCKET_OPT_KEEP_ALIVE
MODULE_SOCKET_OPT_TCP_NO_DELAY
MODULE_SOCKET_OPT_RECV_TIMEOUT_MS
MODULE_SOCKET_OPT_SEND_TIMEOUT_MS
```

For `setsockopt()`, use `0/1` for Boolean options and milliseconds for timeout options.
Use `MODULE_SOCKET_SHUTDOWN_READ/WRITE/BOTH` to select the shutdown direction.

### Send and Receive Conventions

- `send/sendto` may send only part of the buffer. On success, advance by `out_sent` and loop;
  never assume the entire buffer was sent in one call.
- For TCP, `recv()` returning `MODULE_OK` with `out_received == 0` means the peer performed
  an orderly shutdown.
- A buffer is only loaned to the host for the duration of a call. The host does not retain its
  pointer after the call returns.
- Close every socket created on every path. To wake a blocked worker, call `shutdown()` before
  `close()` when needed.

Typical code for sending a complete buffer:

```c
static int32_t send_all(const module_socket_api_t *socket_api,
                        module_socket_handle_t socket,
                        const uint8_t *data,
                        size_t len)
{
    size_t offset = 0;
    while (offset < len) {
        size_t sent = 0;
        int32_t err = socket_api->send(socket, data + offset, len - offset, &sent);
        if (err != MODULE_OK) return err;
        if (sent == 0) return MODULE_ERR_IO;
        offset += sent;
    }
    return MODULE_OK;
}
```

## Netif API

The former `get_state/get_ipv4/get_mac/get_link_generation` calls have been combined into one
atomic snapshot. This reduces the number of calls and prevents state changes between separate
reads:

```c
int32_t get_snapshot(uint32_t netif, module_netif_snapshot_t *out_snapshot);

int32_t wait_event(uint32_t netif,
                   uint32_t observed_generation,
                   uint32_t timeout_ms,
                   module_netif_snapshot_t *out_snapshot);
```

Network interfaces:

```c
MODULE_NETIF_DEFAULT
MODULE_NETIF_WIFI_STA
MODULE_NETIF_WIFI_AP
```

`snapshot.state` is a combination of these bits:

```c
MODULE_NETIF_STATE_STARTED
MODULE_NETIF_STATE_LINK_UP
MODULE_NETIF_STATE_IPV4_READY
```

Correct race-free waiting sequence:

```c
module_netif_snapshot_t snapshot = {0};
snapshot.size = sizeof(snapshot);

int32_t err = host->netif.get_snapshot(MODULE_NETIF_WIFI_STA, &snapshot);
while (err == MODULE_OK && running) {
    uint32_t generation = snapshot.generation;

    if (snapshot.state & MODULE_NETIF_STATE_IPV4_READY) {
        /* Use snapshot.ipv4 and snapshot.mac. */
    }

    snapshot.size = sizeof(snapshot);
    err = host->netif.wait_event(MODULE_NETIF_WIFI_STA,
                                 generation,
                                 10000,
                                 &snapshot);
    if (err == MODULE_ERR_BUSY) {
        err = MODULE_OK; /* Timeout only; continue checking the stop flag. */
    }
}
```

If `observed_generation` is stale, `wait_event()` returns the latest snapshot immediately.
Otherwise, it waits for the next start, link, or IPv4 change. A timeout returns
`MODULE_ERR_BUSY`; `MODULE_WAIT_FOREVER` means wait indefinitely.

## mDNS API

```c
int32_t service_register(const char *instance,
                         const char *service_type,
                         const char *protocol,
                         uint16_t port,
                         const module_mdns_txt_record_t *txt_records,
                         size_t txt_count,
                         module_mdns_service_handle_t *out_handle);

int32_t service_update_txt(module_mdns_service_handle_t handle,
                           const module_mdns_txt_record_t *txt_records,
                           size_t txt_count);

int32_t service_unregister(module_mdns_service_handle_t handle);
```

RAOP example:

```c
module_mdns_txt_record_t txt[] = {
    {"txtvers", "1"},
    {"ch", "2"},
};
module_mdns_service_handle_t handle = NULL;

int32_t err = host->mdns.service_register("Cubic Player",
                                           "_raop",
                                           "_tcp",
                                           7000,
                                           txt,
                                           sizeof(txt) / sizeof(txt[0]),
                                           &handle);
```

`register/update_txt` copies the instance, service, protocol, key, and value strings before
returning, so the module may release temporary strings after the call. A handle is a host object
and may only be passed back to update or unregister. It must be unregistered before the module is
destroyed. Insufficient resources or an unavailable system mDNS service returns the corresponding
error; never assume registration will succeed.

## Memory, Tasks, and Unloading

Common heap capabilities:

```c
MODULE_HEAP_DEFAULT
MODULE_HEAP_INTERNAL
MODULE_HEAP_PSRAM
MODULE_HEAP_DMA
MODULE_HEAP_EXEC
MODULE_HEAP_8BIT
MODULE_HEAP_32BIT
```

- Prefer `MODULE_HEAP_PSRAM | MODULE_HEAP_8BIT` for large network and decoding buffers.
- Use `MODULE_HEAP_INTERNAL | MODULE_HEAP_DMA | MODULE_HEAP_8BIT` for DMA buffers.
- Release memory allocated through the Host with the same Host API.
- Background tasks must be created through `host->task` and registered to their owner. The host
  cannot safely unload the `.so` while module code is still executing in a task.
- `module_destroy_v1()` should set the stop flag and wake blocked calls first, then wait for or
  remove tasks, and finally release sockets, files, mDNS, BLE, synchronization objects, and
  instance memory.

## Runtime Callbacks, IMU, and try-DMA

These functions are optional; check each function pointer after resolving with the current SDK.

- `runtime.event_post(L, lua_ref) -> int32_t`: enqueue a no-argument registry callback on
  `L`'s owning Lua task and wake it. Repeated pending posts for the same `(L, lua_ref)` coalesce;
  `MODULE_ERR_BUSY` means the pending queue is full. This is a notification, not a lossless
  report queue. Keep shared data in module-owned storage protected by synchronization; the
  worker must not directly call Lua APIs. Stop/join the worker, call `event_cancel(L, lua_ref)`,
  then unref on the Lua task before destroying the instance. Cancellation removes pending
  work; it does not interrupt a callback already executing.
- `imu.readRaw(module_imu_raw_v1 *out) -> int32_t`: initialize `out->size = sizeof(*out)`.
  Returns cached `ax/ay/az/gx/gy/gz` (int16 raw counts), `timestamp_ms`, and `seq` (uint32).
  No I2C access or allocation; no sample returns `MODULE_ERR_NOT_FOUND`, invalid pointer/size
  returns `MODULE_ERR_INVALID_ARG`, and failures leave output unchanged. V1 is 24 bytes.
  Old samples remain during failed/paused sampling; see [Lua IMU](README_LUA.md#imu-raw-samples)
  for units and freshness checks.
- `display.tryPushPixelsDMA(surface, pixels, pixel_count) -> int32_t` and
  `display.dmaBusy(surface, int32_t *out_busy) -> int32_t`: use one task for
  `acquire → startWrite → setAddrWindow → submit/query → endWrite → release`.
  Pixels must be RGB565, 4-byte aligned, in internal DMA RAM; count must be even and in
  `2..16384` (pixels, not bytes). No PSRAM/Flash buffer conversion or automatic splitting.
  `MODULE_OK` from submit means queued, not completed; `MODULE_ERR_BUSY` means this block was
  not queued. Do not modify/free submitted buffers until a successful busy query reports 0,
  or the owning task successfully finishes `endWrite`. Query failure/BUSY is not permission
  to reuse buffers. Only try-submit and busy-query avoid DMA/queue waits; other calls may block.
  Yield when busy; do not use from an ISR or concurrently across tasks.

There is no Host ABI master-volume getter/setter group. Use the Lua
[`sys` volume APIs](README_LUA.md#sys-device-control) and pass gain to the audio module.
Neither the reserved `audio` group nor I2S automatically applies the shared volume.

## BLE ABI Quick Reference

Foreground apps and background Services can use BLE with their own `info->owner_token`.
Call `host->ble.open(owner, NULL, &session)` to reuse the current configuration.
Foreground apps cannot change global security settings or delete bonds. Only a Service
can start or provision a Mesh node. Use `ble_link` for explicit connections,
`ble_peripheral` for advertising and GATT server operations, and `mesh` for Mesh.
The table below covers `host->ble`.

| Group | Host calls |
| --- | --- |
| Session | `open(owner_token, cfg, &session)`, `close(session)` |
| GAP | `gap_scan/gap_scan_stop/gap_connect/gap_disconnect/gap_pair` |
| GATT client | `gattc_discover_services/characteristics/descriptors`, `gattc_read/write`, `gattc_exchange_mtu` |
| Additional operations | `gap_set_connection_params`, `gap_forget_device`, `gap_clear_bonds`, `gattc_read_long`, `gattc_write_long`, `gap_get_rssi` |
| Events | `event_poll(session, &event)` |

Initialize the `size` field on configuration, scan and event structures; check every required
pointer, even though SDK resolution succeeds. `open(..., NULL, ...)` reuses the current configuration;
a supplied zeroed config does not mean all defaults (set security/IO fields explicitly).
Scanning uses milliseconds for duration and microseconds for interval/window; connection
intervals use 1.25 ms units and supervision timeout uses 10 ms units. Addresses and UUIDs in
the Host API use text. See `module_abi.h` for complete prototypes and constants.

NimBLE callbacks copy POD events; modules drain `event_poll()` from their worker/poll loop.
Set `event.size = sizeof(event)` before polling. `MODULE_OK` returns one event;
`MODULE_ERR_NOT_FOUND` means no event currently queued. Invalid sessions return
`MODULE_ERR_BAD_STATE`. For asynchronous GAP/GATT operations, initial success means the request
was started: inspect the completion IRQ and its `status` (BLE status, not a `MODULE_ERR_*` code).
Important IRQs include scan 5/6, connect/disconnect 7/8, service 9/10, characteristic 11/12,
descriptor 13/14, read 15/16, write 17, notify 18, MTU 21 and encryption 28.

Discover CCCD UUID `0x2902`; never assume `value_handle + 1`. Write `01 00` for Notify or
`02 00` for Indicate, usually with `MODULE_BLE_WRITE_WITH_RESPONSE` and wait for WRITE_DONE.
No-response writes do not emit WRITE_DONE. Both notification types use IRQ 18 with `indication`.
`gattc_read_long` emits ordered READ_RESULT chunks then READ_DONE; accumulate them for Report Map
parsing. `gattc_write_long` accepts 1..512 bytes. Current events hold at most 244 data bytes;
check `data_len/data_truncated`. The queue can drop events when full, so drain it
promptly and use operation timeouts. `rxbuf` does not resize these fixed capacities.

hidpad illustrates the split: Host BLE → `.so` HID state machine/decoder → Lua calibration and
mapping → `controller.publish("ble-main", ...)` → foreground apps. Its `start/poll/on_event`
and Web/IPC commands are application interfaces, not firmware BLE calls. `runtime.event_post`
can wake Lua to read module state; do not register a raw module callback with NimBLE. Stop
workers and close the session before unload; the loader also releases resources by owner.
See the [Lua BLE overview](README_LUA.md#ble-services-controllers-and-ipc) for Lua differences.

## Display Restrictions

`display` is an exclusive, high-frequency RGB565 output interface that bypasses LVGL. Use it only
when a module explicitly takes over the display. It currently does not support general pixel
formats, arbitrary images with stride, or full `fillScreen` color capability. Regular app UIs
should continue to use Lua LVGL; background overlays should use `service_ui`.

## Error Codes

| Error code | Meaning |
| --- | --- |
| `MODULE_OK` | Success |
| `MODULE_ERR_FAILED` | Unclassified failure |
| `MODULE_ERR_INVALID_ARG` | Invalid argument or structure `size` |
| `MODULE_ERR_NO_MEMORY` | Insufficient memory or fixed resources |
| `MODULE_ERR_NOT_FOUND` | Target not found |
| `MODULE_ERR_UNSUPPORTED` | The current host does not provide this optional capability |
| `MODULE_ERR_BUSY` | Resource busy or wait timed out |
| `MODULE_ERR_IO` | I/O failure |
| `MODULE_ERR_BAD_STATE` | The current lifecycle/state does not allow this operation |
| `MODULE_ERR_VERSION` | Incompatible ABI version |

Unused Host ABI functions do not run by themselves and do not create ongoing CPU overhead.
Resolving and storing function pointers when loading a module only adds a small amount of
per-instance memory. Sockets, netif events, mDNS, and similar resources are created only after the
module calls the corresponding APIs. Any background cost ultimately depends on whether the module
itself creates tasks, timers, connections, or service registrations.

---

# Host ABI 动态模块接口

[English](#host-abi-dynamic-module-interface) | [简体中文](#host-abi-动态模块接口)

Host ABI 用于放在 app `modules/` 目录中的 ESP32-S3 `.so` 动态模块。它让 C/C++
模块直接使用宿主的文件、I2S、任务、Socket、网卡状态和 mDNS 等能力，适合音视频流、
协议栈和其它不应受 Lua 前台调度波动影响的热路径。

ABI 边界只传 C 函数、定长整数、POD 结构和 opaque handle，不传 Arduino C++ 对象。
模块不能直接链接固件内部的 `SD`、`Serial`、LVGL 或 lwIP 符号。

## 头文件和兼容性

下载[单文件 module_abi.h](xiaozhi/src/module_abi.h)，放入模块的头文件搜索目录。
C 和 C++ 源码只需 `#include "module_abi.h"`。文件已包含 BLE 和网络声明，
无需另取其他项目头文件或固件源码。头文件只在构建时使用，无需放进 `package/`。

固件维护者在固件仓库运行 `python tools/dynmod/export_sdk.py`，发布生成的
`sdk/dynmod/module_abi.h`。内部的 `src/dynmod/module_abi.h` 依赖同目录的分文件，
不能单独复制。更新 SDK 无需重刷固件，设备可用的接口仍取决于已安装的固件。

当前 ABI 版本为 `MODULE_SDK_VERSION == 0x00030000`。函数通过稳定的
`MODULE_PROC_*` ID 逐项解析；`module_host_api_v2` 只是模块本地缓存表，不作为一个
整体结构跨 `.so` 边界传递。因此宿主可以在不改变已有 ID 的前提下追加可选能力。

## 模块目录和加载

部署示例：

```text
/sd/apps/my_app/
├── app.info
├── main.lua
└── modules/
    └── stream.so
```

Lua 当前使用显式绝对路径加载：

```lua
local stream = require("/sd/apps/my_app/modules/stream.so")
```

## 必须导出的入口

每个模块导出以下四个 C 符号：

```c
const module_manifest_t *module_query_v1(void);

int32_t module_create_v2(module_host_resolve_v2_fn resolve,
                         void *resolve_ctx,
                         const module_open_info_t *info,
                         void **out_instance);

int32_t module_luaopen_v1(void *instance, lua_State *L);

void module_destroy_v1(void *instance);
```

生命周期顺序为：

```text
query -> create -> luaopen -> Lua 使用模块 -> destroy -> dlclose
```

- `module_query_v1()` 返回静态 `module_manifest_t`。
- `module_create_v2()` 解析 Host API、分配实例并写入 `out_instance`。
- `module_luaopen_v1()` 成功时返回 `MODULE_OK`，并把模块 table 留在 Lua 栈顶。
- `module_destroy_v1()` 停任务、关连接、注销 mDNS/BLE、释放实例；返回后不能再执行模块代码。

最小 C 示例。四个入口都要使用默认符号可见性，C++ 还需要 `extern "C"`。

```c
#include "module_abi.h"

typedef struct demo_instance_t {
    module_host_api_v2 host;
    uint32_t owner;
} demo_instance_t;

static const module_manifest_t manifest = {
    MODULE_MANIFEST_MAGIC,
    MODULE_SDK_VERSION,
    sizeof(module_manifest_t),
    "demo",
    "0.1.0",
    "Host ABI demo",
    0,
    MODULE_BOOTSTRAP_ABI_VERSION,
};

const module_manifest_t *module_query_v1(void)
{
    return &manifest;
}

int32_t module_create_v2(module_host_resolve_v2_fn resolve,
                         void *resolve_ctx,
                         const module_open_info_t *info,
                         void **out_instance)
{
    demo_instance_t *instance;
    module_host_api_v2 host;
    int32_t err;

    if (!resolve || !out_instance) return MODULE_ERR_INVALID_ARG;
    *out_instance = NULL;

    err = module_sdk_resolve_host_v2(resolve, resolve_ctx, &host);
    if (err != MODULE_OK) return err;

    instance = (demo_instance_t *)host.heap.calloc(
        1, sizeof(*instance), MODULE_HEAP_INTERNAL | MODULE_HEAP_8BIT);
    if (!instance) return MODULE_ERR_NO_MEMORY;

    instance->host = host;
    if (info && info->size >= offsetof(module_open_info_t, owner_token) + sizeof(info->owner_token))
        instance->owner = info->owner_token;
    *out_instance = instance;
    return MODULE_OK;
}

int32_t module_luaopen_v1(void *instance, lua_State *L)
{
    demo_instance_t *demo = (demo_instance_t *)instance;
    demo->host.lua.newtable(L);
    return MODULE_OK;
}

void module_destroy_v1(void *instance)
{
    demo_instance_t *demo = (demo_instance_t *)instance;
    if (demo) demo->host.heap.free(demo);
}
```

网络、BLE、目录和同步分组是 optional。解析成功不代表每个可选函数都存在，使用前要
检查函数指针：

```c
if (!instance->host.socket.open || !instance->host.socket.poll) {
    return MODULE_ERR_UNSUPPORTED;
}
```

## Host API 分组

| 分组 | 接口 | 说明 |
| --- | --- | --- |
| `serial` | `write/print/println/flush` | 串口日志和二进制输出 |
| `sd` | `begin/mounted/mount_point/exists/mkdir/remove/rename/open` | SD 文件系统入口 |
| `file` | `close/available/read/write/seek/position/size_bytes/flush/is_directory` | opaque 文件句柄 |
| `display` | `width/height/get_caps/acquire/release/startWrite/pushImageDMA/endWrite/fillScreen/setAddrWindow/pushPixelsDMA/tryPushPixelsDMA/dmaBusy` | 独占式 RGB565 直出；try-DMA/busy 查询为 optional |
| `audio` | `begin/write/available/end` | 已预留，当前真实 PCM bridge 未接通 |
| `time` | `millis/micros/delay/yield` | 时间和任务让出 |
| `heap` | `malloc/calloc/realloc/free/free_size/largest_free_block` | 可指定 Internal、PSRAM、DMA 等能力 |
| `task` | `create/remove/yield/delay/create_ex` | 宿主管理的模块任务 |
| `lua` | `gettop/settop/type`、check/push、table/global、registry、closure、userdata 等 | 在 `luaopen` 中注册 Lua table；`newuserdata` 为 optional |
| `i2s` | `begin/write/read/availableForWrite/flush/mute/end` | 音频输入输出 |
| `diag` | `update_context/set_rom_path/heartbeat` | 崩溃后诊断上下文 |
| `dir` | `open/open_next/name/path/is_dir/size_bytes/close` | optional 目录遍历 |
| `ble` | `open/close`、`gap_*`、`gattc_*`、`event_poll` | 前台 App 和后台 Service 按各自权限使用 |
| `sync` | `create_counting/create_mutex/take/give/destroy` | optional opaque 同步对象 |
| `socket` | `open/bind/listen/accept/connect/recv/recvfrom/send/sendto/poll/setsockopt/getsockname/shutdown/close` | optional IPv4 TCP/UDP |
| `netif` | `get_snapshot/wait_event` | optional 网卡快照和无竞态事件等待 |
| `mdns` | `service_register/service_update_txt/service_unregister` | optional 服务发布 |
| `runtime` | `event_post/event_cancel` | optional，worker 向 Lua 投递回调通知 |
| `imu` | `readRaw` | optional，原始六轴缓存 |
| `bt` | `open/gap_scan/event_poll/close` | 授权 Service 的经典蓝牙接口 |
| `ble_link` | `connect/poll/subscribe/close` | 按连接管理 BLE |
| `ble_peripheral` | `adv_start/gatts_register/peripheral_poll` | 广播与 GATT 服务端 |
| `mesh` | `start/join/info/get/set/poll/close` | BLE Mesh 节点 |
| `net` | `resolve/open/accept/connect_timeout/close` | DNS、Socket 扩展和 mDNS |
| `http` | `create/open/fetch_headers/read/close` | HTTP 和 HTTPS 客户端 |
| `tls` | `connect/read/write/close` | TLS 数据流 |
| `httpd` | `route/poll/send/unroute` | HTTP 和 WebSocket 服务端路由 |
| `ws` | `open/connected/send/poll/close` | WebSocket 客户端 |
| `mqtt` | `open/subscribe/publish/poll/close` | MQTT 客户端 |

以上新增分组均按需检查函数指针。需要 owner 的接口使用 `module_create_v2` 期间保存的
`info->owner_token`，句柄不能跨 owner 使用。阻塞网络操作放在工作任务中。
WebSocket 和 MQTT 的 `open` 只发起连接，收到 `MODULE_NET_CLIENT_CONNECTED`
或 `connected` 返回 1 后再发送，卸载前关闭句柄。

具体原型、结构和常量以同步到模块工程的 `module_abi.h` 为准。以下重点说明新增的网络
接口及容易出错的生命周期规则。

## Socket API

Socket API 是阻塞式 IPv4 API，设计给模块通过 `host->task.create/create_ex()` 创建的
worker task 使用，不建议在 `module_luaopen_v1()` 或 Lua 回调栈里长时间阻塞。

```c
int32_t open(uint32_t type, module_socket_handle_t *out_socket);
int32_t bind(module_socket_handle_t socket, const module_socket_addr_t *local_addr);
int32_t listen(module_socket_handle_t socket, uint32_t backlog);
int32_t accept(module_socket_handle_t listener,
               module_socket_handle_t *out_socket,
               module_socket_addr_t *out_peer_addr);
int32_t connect(module_socket_handle_t socket, const module_socket_addr_t *peer_addr);
int32_t recv(module_socket_handle_t socket, void *buf, size_t capacity,
             size_t *out_received);
int32_t recvfrom(module_socket_handle_t socket, void *buf, size_t capacity,
                 size_t *out_received, module_socket_addr_t *out_peer_addr);
int32_t send(module_socket_handle_t socket, const void *data, size_t len,
             size_t *out_sent);
int32_t sendto(module_socket_handle_t socket, const void *data, size_t len,
               const module_socket_addr_t *peer_addr, size_t *out_sent);
int32_t poll(module_socket_poll_item_t *items, size_t count,
             uint32_t timeout_ms, size_t *out_ready);
int32_t setsockopt(module_socket_handle_t socket, uint32_t option, int32_t value);
int32_t getsockname(module_socket_handle_t socket,
                    module_socket_addr_t *out_local_addr);
int32_t shutdown(module_socket_handle_t socket, uint32_t how);
int32_t close(module_socket_handle_t socket);
```

### 类型和地址

```c
MODULE_SOCKET_TYPE_STREAM       /* TCP */
MODULE_SOCKET_TYPE_DGRAM        /* UDP */
MODULE_SOCKET_INVALID           /* -1 */
```

`module_socket_addr_t.address[4]` 按点分十进制顺序保存，例如 `192.168.1.20` 为
`{192, 168, 1, 20}`；`port` 使用宿主字节序，不需要 `htons()`。所有带 `size` 的 ABI
结构都先清零并填写 `size = sizeof(struct)`：

```c
module_socket_addr_t peer = {0};
peer.size = sizeof(peer);
peer.address[0] = 192;
peer.address[1] = 168;
peer.address[2] = 1;
peer.address[3] = 20;
peer.port = 7000;
```

当前接口只接收数值 IPv4 地址，不包含 DNS 域名解析接口。

### poll 事件

```c
MODULE_SOCKET_POLL_READ
MODULE_SOCKET_POLL_WRITE
MODULE_SOCKET_POLL_ERROR
MODULE_SOCKET_POLL_HANGUP
```

每个 `module_socket_poll_item_t` 都要填写 `size/socket/events`，宿主写回 `revents`。
超时不是错误：`poll()` 返回 `MODULE_OK`，同时 `out_ready == 0`。`count` 不能超过当前
固件的 lwIP socket 上限，模块不应写死一个更大的数组数量。

### Socket options

```c
MODULE_SOCKET_OPT_REUSE_ADDR
MODULE_SOCKET_OPT_BROADCAST
MODULE_SOCKET_OPT_KEEP_ALIVE
MODULE_SOCKET_OPT_TCP_NO_DELAY
MODULE_SOCKET_OPT_RECV_TIMEOUT_MS
MODULE_SOCKET_OPT_SEND_TIMEOUT_MS
```

`setsockopt()` 的 `value` 对布尔项使用 `0/1`，超时项使用毫秒。关闭方向使用
`MODULE_SOCKET_SHUTDOWN_READ/WRITE/BOTH`。

### 收发约定

- `send/sendto` 允许部分发送；成功时按 `out_sent` 前移指针并循环，不能假设一次发完。
- TCP `recv()` 返回 `MODULE_OK` 且 `out_received == 0` 表示对端有序关闭。
- 调用期间 buffer 只是借给宿主，调用返回后宿主不再保留指针。
- 任何路径都要关闭已创建的 socket；需要唤醒阻塞 worker 时可先 `shutdown()` 再 `close()`。

发送完整缓冲区的典型写法：

```c
static int32_t send_all(const module_socket_api_t *socket_api,
                        module_socket_handle_t socket,
                        const uint8_t *data,
                        size_t len)
{
    size_t offset = 0;
    while (offset < len) {
        size_t sent = 0;
        int32_t err = socket_api->send(socket, data + offset, len - offset, &sent);
        if (err != MODULE_OK) return err;
        if (sent == 0) return MODULE_ERR_IO;
        offset += sent;
    }
    return MODULE_OK;
}
```

## Netif API

原来分散的 `get_state/get_ipv4/get_mac/get_link_generation` 合并为一次原子快照，减少
调用数，并避免分别读取时状态已经变化：

```c
int32_t get_snapshot(uint32_t netif, module_netif_snapshot_t *out_snapshot);

int32_t wait_event(uint32_t netif,
                   uint32_t observed_generation,
                   uint32_t timeout_ms,
                   module_netif_snapshot_t *out_snapshot);
```

网卡：

```c
MODULE_NETIF_DEFAULT
MODULE_NETIF_WIFI_STA
MODULE_NETIF_WIFI_AP
```

`snapshot.state` 是以下位的组合：

```c
MODULE_NETIF_STATE_STARTED
MODULE_NETIF_STATE_LINK_UP
MODULE_NETIF_STATE_IPV4_READY
```

正确的无竞态等待顺序：

```c
module_netif_snapshot_t snapshot = {0};
snapshot.size = sizeof(snapshot);

int32_t err = host->netif.get_snapshot(MODULE_NETIF_WIFI_STA, &snapshot);
while (err == MODULE_OK && running) {
    uint32_t generation = snapshot.generation;

    if (snapshot.state & MODULE_NETIF_STATE_IPV4_READY) {
        /* 使用 snapshot.ipv4 和 snapshot.mac。 */
    }

    snapshot.size = sizeof(snapshot);
    err = host->netif.wait_event(MODULE_NETIF_WIFI_STA,
                                 generation,
                                 10000,
                                 &snapshot);
    if (err == MODULE_ERR_BUSY) {
        err = MODULE_OK; /* 仅超时，可继续检查停止标志。 */
    }
}
```

如果 `observed_generation` 已过期，`wait_event()` 立即返回最新快照；否则等待下一次
启动、链路或 IPv4 变化。超时返回 `MODULE_ERR_BUSY`，`MODULE_WAIT_FOREVER` 表示无限等待。

## mDNS API

```c
int32_t service_register(const char *instance,
                         const char *service_type,
                         const char *protocol,
                         uint16_t port,
                         const module_mdns_txt_record_t *txt_records,
                         size_t txt_count,
                         module_mdns_service_handle_t *out_handle);

int32_t service_update_txt(module_mdns_service_handle_t handle,
                           const module_mdns_txt_record_t *txt_records,
                           size_t txt_count);

int32_t service_unregister(module_mdns_service_handle_t handle);
```

RAOP 示例：

```c
module_mdns_txt_record_t txt[] = {
    {"txtvers", "1"},
    {"ch", "2"},
};
module_mdns_service_handle_t handle = NULL;

int32_t err = host->mdns.service_register("Cubic Player",
                                           "_raop",
                                           "_tcp",
                                           7000,
                                           txt,
                                           sizeof(txt) / sizeof(txt[0]),
                                           &handle);
```

`register/update_txt` 会在返回前复制 instance、service、protocol、key 和 value，模块可在
调用后释放临时字符串。handle 是宿主对象，只能传回 update/unregister；模块销毁前必须
注销。资源不足或系统 mDNS 不可用时会返回对应错误码，不能假设注册必然成功。

## 内存、任务和卸载

常用 heap capability：

```c
MODULE_HEAP_DEFAULT
MODULE_HEAP_INTERNAL
MODULE_HEAP_PSRAM
MODULE_HEAP_DMA
MODULE_HEAP_EXEC
MODULE_HEAP_8BIT
MODULE_HEAP_32BIT
```

- 大块网络/解码缓冲优先 `MODULE_HEAP_PSRAM | MODULE_HEAP_8BIT`。
- DMA buffer 使用 `MODULE_HEAP_INTERNAL | MODULE_HEAP_DMA | MODULE_HEAP_8BIT`。
- 通过 Host 分配的内存应通过同一 Host API 释放。
- 后台任务必须由 `host->task` 创建并登记归属。模块代码还在任务中执行时，宿主不会安全卸载 `.so`。
- `module_destroy_v1()` 先置停止标志并唤醒阻塞调用，再等待/删除任务，最后释放 socket、文件、mDNS、BLE、同步对象和实例内存。

## Runtime 回调、IMU 和 try-DMA

以下均为 optional；使用当前 SDK 解析后，逐项检查函数指针。

- `runtime.event_post(L, lua_ref) -> int32_t`：将无参数 registry 回调投递给 `L` 所属
  Lua 任务并唤醒它。同一 `(L, lua_ref)` 的 pending 通知会合并，队列满返回
  `MODULE_ERR_BUSY`；这不是逐报告无损队列。共享数据保存在模块内并用同步对象保护，
  worker 不直接调用 Lua API。销毁前停止并等待 worker 退出，调用
  `event_cancel(L, lua_ref)`，再在 Lua 任务中 unref，最后释放实例。
  cancel 只移除 pending 通知，不会中断已执行的回调。
- `imu.readRaw(module_imu_raw_v1 *out) -> int32_t`：先填 `out->size = sizeof(*out)`。
  返回缓存的 `ax/ay/az/gx/gy/gz`（int16 原始计数）、`timestamp_ms` 和 `seq`（uint32）。
  不访问 I2C、不分配内存；无样本返回 `MODULE_ERR_NOT_FOUND`，指针/size 无效返回
  `MODULE_ERR_INVALID_ARG`，失败不修改输出。V1 为 24 字节。采样失败/暂停会保留旧值，
  单位和新鲜度判断见 [Lua IMU](README_LUA.md#imu-原始采样)。
- `display.tryPushPixelsDMA(surface, pixels, pixel_count) -> int32_t` 和
  `display.dmaBusy(surface, int32_t *out_busy) -> int32_t`：同一任务内按
  `acquire → startWrite → setAddrWindow → 提交/查询 → endWrite → release` 调用。
  RGB565 缓冲须为内部 DMA RAM、4 字节对齐，数量为 `2..16384` 的偶数，单位是像素
  而非字节；不转换 PSRAM/Flash 缓冲，不自动拆块。提交 `MODULE_OK` 只表示已入队，
  `MODULE_ERR_BUSY` 表示本块完全未入队。只有 busy 查询成功且返回 0，或所属任务
  `endWrite` 成功后，才能修改/释放已提交缓冲；查询失败/BUSY 都不是复用许可。
  只有 try 提交和 busy 查询不等待 DMA/队列，其余操作仍可能阻塞。忙时让出 CPU，
  不用于 ISR，不跨任务并发操作。

Host ABI 没有独立的统一音量 getter/setter 分组。通过 Lua
[`sys` 音量接口](README_LUA.md#sys-设备控制) 读取后向音频模块传入增益；预留的
`audio` 分组和 I2S 都不会自动应用共享音量。

## BLE ABI 速查

前台 App 和后台 Service 均可使用自己的 `info->owner_token` 访问 BLE。
使用 `host->ble.open(owner, NULL, &session)` 复用当前配置。前台不能修改全局安全配置
或删除绑定。只有后台 Service 可以启动 Mesh 节点或发起入网。多连接使用 `ble_link`，
广播和 GATT 服务端使用 `ble_peripheral`，Mesh 操作使用 `mesh`。下表列出 `host->ble`。

| 分组 | Host 接口 |
| --- | --- |
| Session | `open(owner_token, cfg, &session)`、`close(session)` |
| GAP | `gap_scan/gap_scan_stop/gap_connect/gap_disconnect/gap_pair` |
| GATT client | `gattc_discover_services/characteristics/descriptors`、`gattc_read/write`、`gattc_exchange_mtu` |
| 扩展操作 | `gap_set_connection_params`、`gap_forget_device`、`gap_clear_bonds`、`gattc_read_long`、`gattc_write_long`、`gap_get_rssi` |
| 事件 | `event_poll(session, &event)` |

配置、扫描和事件结构必须初始化 `size`；SDK 解析成功后仍要检查所需函数指针。
`open(..., NULL, ...)` 复用当前配置；传入清零配置不等于全部默认值，应显式设置安全和
IO 字段。扫描 duration 单位为毫秒、interval/window 为微秒；连接 interval 单位为
1.25ms，supervision timeout 为 10ms。Host 的地址和 UUID 使用文本。
完整原型和常量以 `module_abi.h` 为准。

NimBLE 回调只复制 POD 事件，模块在 worker/poll 中消费 `event_poll()`。轮询前设置
`event.size = sizeof(event)`；`MODULE_OK` 表示取出一条事件，`MODULE_ERR_NOT_FOUND`
表示当前队列为空，无效 session 返回 `MODULE_ERR_BAD_STATE`。异步 GAP/GATT 操作初始成功
只表示已发起，要检查完成 IRQ 及 `status`（BLE 状态码，不是 `MODULE_ERR_*`）。
常用 IRQ：扫描 5/6、连接/断开 7/8、服务 9/10、特征 11/12、描述符 13/14、
读取 15/16、写入 17、通知 18、MTU 21、加密 28。

必须发现 CCCD UUID `0x2902`，不能猜 `value_handle + 1`。Notify 写 `01 00`，Indicate
写 `02 00`，通常使用 `MODULE_BLE_WRITE_WITH_RESPONSE` 并等 WRITE_DONE；无响应写不产生
WRITE_DONE。两类通知均使用 IRQ 18，以 `indication` 区分。`gattc_read_long` 按顺序输出
多个 READ_RESULT，最后 READ_DONE，可拼接后解析 Report Map；`gattc_write_long` 接受
1..512 字节。目前单事件最多携带 244 字节，检查 `data_len/data_truncated`。
队列满时可能丢失事件，应及时消费并设置操作超时；`rxbuf` 不会改变这些固定容量。

hidpad 的分工是：Host BLE → `.so` HID 状态机/解码 → Lua 校准映射 →
`controller.publish("ble-main", ...)` → 前台 App。其 `start/poll/on_event` 和 Web/IPC
命令属于应用接口，不是固件 BLE API。可用 `runtime.event_post` 唤醒 Lua 读取模块状态，
不要向 NimBLE 注册裸模块回调。卸载前停止 worker 并 close session；加载器另有按 owner
释放资源的兜底。Lua 差异见 [Lua BLE 概述](README_LUA.md#ble-servicecontroller-与-ipc)。

## Display 限制

`display` 是绕开 LVGL 的独占式高频 RGB565 输出接口，只适合明确接管显示的模块。
当前不支持通用像素格式、带 stride 的任意图像和完整的 `fillScreen` 颜色能力。普通 app
界面仍使用 Lua LVGL；后台浮层使用 `service_ui`。

## 错误码

| 错误码 | 含义 |
| --- | --- |
| `MODULE_OK` | 成功 |
| `MODULE_ERR_FAILED` | 未分类失败 |
| `MODULE_ERR_INVALID_ARG` | 参数或结构 `size` 无效 |
| `MODULE_ERR_NO_MEMORY` | 内存/固定资源不足 |
| `MODULE_ERR_NOT_FOUND` | 目标不存在 |
| `MODULE_ERR_UNSUPPORTED` | 当前宿主没有此 optional 能力 |
| `MODULE_ERR_BUSY` | 资源忙或等待超时 |
| `MODULE_ERR_IO` | I/O 失败 |
| `MODULE_ERR_BAD_STATE` | 生命周期/状态不允许当前操作 |
| `MODULE_ERR_VERSION` | ABI 版本不兼容 |

未使用的 Host ABI 函数不会主动运行，也不会产生持续 CPU 开销。只有加载模块时解析并保存
函数指针会增加少量实例内存；Socket、netif 事件和 mDNS 等资源在模块实际调用对应接口后
才创建。是否有后台消耗最终取决于模块自己是否创建任务、定时器、连接或注册服务。
