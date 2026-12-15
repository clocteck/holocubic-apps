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
