# HoloCubic 社区应用

应用源码和安装文件都在 [`community` 分支](https://github.com/clocteck/holocubic-apps/tree/community)。打开应用的「安装文件」链接，把 `package/` 里的内容复制到 SD 卡上的 `/sd/apps/<应用目录>/`，再回到启动器重新扫描应用。

## Ollama Usage · Ollama 云端用量监控

投稿人 [@Ragnarokkr-Xia](https://github.com/Ragnarokkr-Xia) · [原始投稿 #15](https://github.com/clocteck/holocubic-apps/pull/15)

> Ollama Cloud usage monitor.
>
> API key is read from /sd/apps/ollama_usage/api_key.txt (single line, no trailing newline).
> If the file is missing, the app shows an error hint instead of fetching.

屏幕显示当前会话和本周的 Ollama Cloud 用量。请保留目录名 `ollama_usage`，把 API 密钥写入该目录下的 `api_key.txt`，只写一行，末尾不要换行。

[安装文件](https://github.com/clocteck/holocubic-apps/tree/community/ollama_usage/package) · [原文与源码](https://github.com/clocteck/holocubic-apps/blob/community/ollama_usage/package/main.lua#L1-L6)

## 小精灵鱼缸 · Little Sprite Aquarium

投稿人 [@Bigbear1025](https://github.com/Bigbear1025) · 应用署名 Codex · [原始投稿 #18](https://github.com/clocteck/holocubic-apps/pull/18)

> 一只住在 HoloCubic 里的像素鱼缸。开缸时，五位霓虹小伙伴一起孵化。
>
> 观赏时短按 HOME 开始捞鱼。捞鱼时四向倾斜移动网口，按 HOME 提网。长按 HOME 可返回启动器。

安装到 `/sd/apps/glass_aquarium/`。升级时请保留目录中的 `progress.0` 和 `progress.1`，以免丢失养成进度。

[安装文件](https://github.com/clocteck/holocubic-apps/tree/community/glass_aquarium/package) · [操作与存档说明](https://github.com/clocteck/holocubic-apps/blob/community/glass_aquarium/README.md)

## 光景番茄钟 · Light Timer

投稿人 [@Bigbear1025](https://github.com/Bigbear1025) · 应用署名 光景番茄钟项目组 · [原始投稿 #19](https://github.com/clocteck/holocubic-apps/pull/19)

> 花园显示当前时间。轻倾逗小恐龙，按 HOME 选择专注时长，完成后小恐龙会给奇果树浇水。
>
> 短按 HOME 打开设置，默认为 45 分钟。左倾减五分钟，右倾加五分钟，可选 5 至 120 分钟。再短按 HOME 开始。

安装到 `/sd/apps/light_timer/`。

[安装文件](https://github.com/clocteck/holocubic-apps/tree/community/light_timer/package) · [操作说明与演示](https://github.com/clocteck/holocubic-apps/blob/community/light_timer/README.md)

## 星雪粒子钟 · Starry Snow Clock

作者兼投稿人 [@Bigbear1025](https://github.com/Bigbear1025) · [原始投稿 #20](https://github.com/clocteck/holocubic-apps/pull/20)

> 在 HoloCubic 上同时看北京和美国圣何塞的时间。点阵数字和星期留在左边，右边的雪花聚成银树，一只光鸟从树顶飞进时钟的金色冒号。红绒圣诞帽随后化作翡翠光带树，28 秒后回到雪花。
>
> 时钟读取设备的 UTC 时间。未校时时会显示「待校时」和短横线，请先在系统中同步时间。应用运行时只读取本地文件，无需联网。

安装到 `/sd/apps/starclock/`。

[安装文件](https://github.com/clocteck/holocubic-apps/tree/community/starclock/package) · [双时区说明与演示](https://github.com/clocteck/holocubic-apps/blob/community/starclock/README.md)
