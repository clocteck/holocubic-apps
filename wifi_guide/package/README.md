# WiFi 配网 2.3.1

这是供 HoloCubic 320 × 240 小电视使用的前台应用。整个 `wifi_guide` 目录对应 `/sd/apps/wifi_guide/`，其中 `app.info` 和 `main.lua` 直接位于包根目录。新文件 `ble_setup.lua` 必须与入口一起部署。

## 三种配网方式

1. **安卓蓝牙**。打开小电视的「WiFi 配网」，确认小电视右上角的蓝色圆点亮起，在安卓 HoloCubic App 中选择附近的小电视。按手机系统提示配对，选择家庭 WiFi，输入密码，等待小电视显示 IP。短名取自设备热点尾四位，兼容默认的 STA MAC 后缀。开发版固件默认使用无输入输出的系统配对，无需在设备端输入 PIN。配对加密不等于人工身份确认，请在可信环境中操作。
2. **设备热点**。手机或电脑连接屏幕上显示的热点，扫码或打开 192.168.18.1，选择家庭 WiFi。完成后将手机连回同一局域网。
3. **电脑 USB**。使用数据线连接电脑，在 PC Station 中选择串口。保留原有 `@CUBIC_WIFI/1 ` 前缀、换行分帧、hello 握手和 scan_format=items 逐项响应，也支持单次扫描结果。电脑与手机不能并发改写 WiFi，另一端会收到 busy。

连接成功后显示 SSID、信号强度、IP、设备域名与网页二维码。HOME 和手柄 HOME / Select 均可退出。简体中文与英语沿用原有字库，蓝牙开启时右上角显示蓝色圆点，不覆盖原有说明。

## 设备端要求

- 需固件开放前台 Lua 外设接口 `ble.gatts_register`、`ble.peripheral_poll` 及 `ble.link.peer_info` 等。旧固件缺失这些接口，或与其他蓝牙用途有资源冲突时，热点和 USB 串口仍可使用。蓝牙不是常驻后台服务。
- 经典蓝牙手柄占用控制器时，若注册返回 -8，右上角蓝点保持熄灭，每 3.6 秒重试注册。手动停用经典手柄并释放控制器后，无需重开配网页。其他注册错误不自动重试。配网页不会强制断开手柄。
- 仅应用打开期间广播。手机断开后取消旧请求、丢弃收发队列，仍停留在应用时重新广播。退出应用会清理计时器、断开蓝牙并注销服务。再次配对若系统提示原配对记录已失效，可从安卓系统中解除旧配对后重试。
- 使用现有原生 `wifi.sta.scan/config/connect` 和 WiFi 状态事件。系统 HTTP 接口保留作可用性后备。WiFi 的保存由设备原有配置接口完成，应用不把密码回显到屏幕、USB 或蓝牙响应。

## BLE 协议

| 功能 | UUID | 属性 |
| --- | --- | --- |
| Service | ba8c4301-2d51-49b6-bb94-90ff47f35b01 | 完整 UUID 与名称均在广播内 |
| RX | ba8c4302-2d51-49b6-bb94-90ff47f35b01 | WRITE，手机逐片等待响应 |
| TX | ba8c4303-2d51-49b6-bb94-90ff47f35b01 | NOTIFY，手机先订阅 |

UTF-8 JSON + LF，蓝牙不使用 UART 前缀。单片最多 20 字节，TX 每 30 ms 发送一片。请求行最大 512 字节，待发送队列最多 8 帧、合计 8192 字节。按字节拼接后解码，支持跨分片中文。超过上限或接收事件丢失时断开当前会话。

| cmd | 请求字段 | 响应状态 |
| --- | --- | --- |
| hello | id 为十进制数字字符串，每次新连接需要重新握手 | ready 同时返回 app=wifi_guide、device 和 encrypted=true |
| scan | id | scan_result，networks 含 ssid、rssi、auth |
| provision | id、ssid、pwd | connecting，然后 success 含 ip、ssid，或 error 含 message 及可用的 reason |
| status | id | idle、connecting 或 success |

未加密只能得到 pair_required。配网前再次确认当前连接的世代标识与加密状态。每个异步请求绑定原连接，断开重连时即便重复使用相同 id，过期结果也不会送到新会话。

## 本地验证

安装 Python 的 lupa 后，在设备目录上级运行 `python device/tests/test_wifi_guide.py`。测试用 Lua 5.3 执行实际入口与 BLE 模块，模拟 UART、WiFi、定时器及 GATT。运行测试不访问真机。固件 1.221 上已验证加密蓝牙恢复、USB 串口恢复、热点 HTTP 接口恢复和 Q36 共存。真机安卓配对与热点切换、屏幕观感仍待核验。

包内的 main.html、success.html、preview.html 是原有热点及联网页面的静态参考，运行时界面由 main.lua 绘制。
