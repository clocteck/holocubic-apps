# 赛博鱼缸的天气时钟

在「投喂」下方打开「天气时钟」，点击字样选择字体。四种鱼缸共用时钟开关和字体设置。安装或从旧配置升级时，时钟默认关闭。关闭时不加载时钟模块、字体或天气缓存，也不发起天气请求。

## 运行方式

- `main.lua` 在进入画布帧之前加载模块、处理时间和天气、准备字形。先绘制背景和时钟，再绘制鱼和气泡。日期、星期和天气使用固定屏幕坐标，水波只影响大号数字。
- `sky.lua` 从设备本地时间生成日期和星期。每 15 秒检查系统配置，跟随天气地址、语言、时区、12/24 小时制和温度单位。没有天气地址时只显示日期和时间。
- 开启后通过固件的 Cubic 服务获取天气。优先复用与地址和语言匹配的系统城市 ID。需要解析地点时查询 `/v1/weather/cities`，再用返回的 ID 查询 `/v1/weather/now`。应用不修改系统配置文件。
- 实况每 15 分钟刷新，单次请求等待最多 90 秒。应用目录中的 `weather-cache.json` 包含查询地址、地点、语言、温度、天气和时间戳，仅供本机使用。数据超过一小时后显示 `--`。关闭时钟或切换城市后，未完成的旧请求不能覆盖当前内容。
- `clock_faces.lua` 仅加载选中的字形。轻线和双线用 `tide-light.lua` 和 `tide.lua` 绘制。其余五款使用按数字独立压缩的 RGB565 字形。线条模式使用黑底预混合数据，另外三种模式通过透明色画布合成，避免挡住背景图。

## 资源与重建

大号时钟数字和控制页预览由项目内的路径与几何算法生成。轻线和双线的路径保存在 Lua 文件中。圆角断线和渐变网点沿轻线的中心线生成，运动方框、七段数码和几何分别使用独立的折线、数码管和多边形规则。生成器无需外部图片或字体。

### 日期与天气文字

随包的四个 `weather_ui_*_16.bin` 是 Noto Sans CJK Medium 2.004 的 LVGL 位图子集，按 SIL OFL 1.1 单独分发。版权和完整许可见 [OFL-NotoSansCJK.txt](../package/font/OFL-NotoSansCJK.txt)。

| 语言 | 包内后缀 | 对应仓库文件 | 字体源文件 |
| --- | --- | --- | --- |
| 英文、德文 | latin | weather_ui_de_16.bin | NotoSansCJKsc-Medium.otf |
| 简体中文 | zh_cn | weather_ui_zh_cn_16.bin | NotoSansCJKsc-Medium.otf |
| 繁体中文 | zh_tw | weather_ui_zh_tw_16.bin | NotoSansCJKtc-Medium.otf |
| 日文 | ja | weather_ui_ja_16.bin | NotoSansCJKjp-Medium.otf |

表中仓库文件位于 `weather/package/font/`。本次使用 [Noto CJK 固定版本](https://github.com/notofonts/noto-cjk/tree/f8d157532fbfaeda587e826d4cd5b21a49186f7c/Sans/OTF) 复核过四份文件。按 `tools/build_i18n_fonts.ps1` 的参数，用 lv_font_conv 1.5.3 转换为 16 像素、2 bpp 的 bin 文件，包含 0x20–0x7F 及对应的 `tools/charset_*.txt`，禁用字距调整。调用 `launcher/src/align-fonts.py` 中的 `align(data)` 对齐字形头后，所得文件与表中对应文件逐字节一致。更新时请同步核对字源、许可和字符覆盖。

### 生成数字与运行测试

在仓库根目录执行以下命令。生成器使用 Python 3、Lupa 的 Lua 5.3 后端、Shapely、NumPy 和 Pillow。测试过的版本分别为 Lupa 2.9、Shapely 2.0.7、NumPy 2.0.2 和 Pillow 11.3.0。

```sh
python3 CyberAquarium/src/build_clock_faces.py
node CyberAquarium/src/test_espresso_web.cjs
lua5.3 CyberAquarium/src/test_sky.lua
lua5.3 CyberAquarium/src/test_faces.lua
```

`test_faces.lua` 需要 lua-zlib 或预先提供的 `zlib.inflate`。与原有的 `test_aquarium.lua`、`test_advanced.lua`、`test_fishing.lua` 一起运行。

## 真机复核

1. 把 `package/` 复制到独立目录。确认首次启动不显示时钟，旧存档继续生效。
2. 开启时钟，切换四种风格和七款字体。检查水下数字、日期、星期、天气和前景鱼群。切换后重启应用，确认配置保留。
3. 核对控制页的实时预览与屏幕。更换天气地址，检查上一城市的数据不会显示为新地址的天气。
4. 关闭时钟，验证投喂和钓鱼，按发布清单复核退出和音频资源释放。
