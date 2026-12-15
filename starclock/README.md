# 星雪粒子钟 · Starry Snow Clock

在 HoloCubic 上同时看北京和美国圣何塞的时间。点阵数字和星期留在左边，右边的雪花聚成银树，一只光鸟从树顶飞进时钟的金色冒号。红绒圣诞帽随后化作翡翠光带树，28 秒后回到雪花。

[观看 20 秒竖屏宣传片](https://bigbear1025.github.io/holocubic-starclock/) · [下载原片](https://github.com/Bigbear1025/holocubic-starclock/releases/download/v0.1.2/starclock-portrait.mp4) · [下载 v0.1.2 安装包](https://github.com/Bigbear1025/holocubic-starclock/releases/download/v0.1.2/starclock-0.1.2.zip) · [源码与离线测试](https://github.com/Bigbear1025/holocubic-starclock)

## 安装和使用

解压后，把完整的 `starclock` 文件夹复制到 SD 卡的 `/sd/apps/` 目录。确认入口位于 `/sd/apps/starclock/main.lua`。若从源码安装，将 `package/` 内的 7 个文件直接放入同一目录。回到启动器重扫应用，选择「星雪粒子钟」。

- 左侧为北京时间与中文星期，地球旁为圣何塞时间。两地均采用 24 小时制，圣何塞时间按美国太平洋时区现行夏令时规则自动换算。
- 时钟读取设备的 UTC 时间。未校时时会显示「待校时」和短横线，请先在系统中同步时间。应用运行时只读取本地文件，无需联网。
- 按设备 **HOME** 退出。蓝牙手柄通过 `ble-main` 接收已映射的 **SELECT** 或 **HOME**。支持按键事件和状态轮询两种接入方式。
- 时钟界面为中文，应用名称、简介和商店详情提供中英文。设备端静音，不使用扬声器或麦克风。

## 运行说明

应用编号为 `starclock`，分类为 `clock`，归属 `community`。设备动画按 12 帧/秒读取本地背景，实时时钟独立绘制。视频采用合成桌景和加速的粒子动画，配乐仅用于短片，不随设备安装包分发。
