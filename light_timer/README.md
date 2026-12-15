# 光景番茄钟 · Light Timer

一个住在 HoloCubic 小电视里的专注花园。平时看时间、和小恐龙玩；按下 HOME，随机走进七套光景之一。等海上日出、霓虹电车进站，一轮专注也就完成了。小恐龙会为山丘上的种子浇水，陪它从嫩芽长成开花结果的世界树，共有 30 个成长阶段。

[![实机外观与屏幕演示，点击观看 36 秒短片](promo/poster.jpg)](https://bigbear1025.github.io/holocubic-light-timer/)

[在线观看演示](https://bigbear1025.github.io/holocubic-light-timer/) · [下载 4K 原片](https://github.com/Bigbear1025/holocubic-light-timer/releases/download/v0.4.3/light-timer-demo-4k.mp4) · [下载设备安装包](https://github.com/Bigbear1025/holocubic-light-timer/releases/download/v0.4.3/light-timer-0.4.3.zip)

## 在小电视上使用

1. 解压安装包，将完整的 `light_timer` 文件夹复制到 SD 卡的 `/sd/apps/` 下。复制后应有 `/sd/apps/light_timer/app.info`。
2. 在启动器重新扫描应用并打开「光景番茄钟」。花园显示北京时间，采用 24 小时制。
3. 轻轻前倾摸小恐龙的头，后仰和它打招呼。左右倾会引来小花，回正后可以再次互动。
4. 短按 HOME 打开设置，默认为 45 分钟。左倾减五分钟，右倾加五分钟，可选 5 至 120 分钟。再短按 HOME 开始。
5. 到点会响铃并浇水，短按 HOME 可提前收声，铃声也会在约五秒后停止。倒计时中短按 HOME 可提前退出，这一轮不计入成长。长按机身 HOME，或按 HID 手柄的 SELECT / HOME，可返回启动器。

调试时，在倒计时中后仰、回正、再后仰。两次后仰间隔在 1.6 秒内，即可预览完整的到点、响铃和浇水流程。此操作会计入成长。

七套光景是晚风面包店、海盐日出、极光观星台、珊瑚邮局、晴窗花事、霓虹电车和水晶宫殿。

## 性能与验证

主题在进入设置时分片加载，普通跳秒复用已载入的场景。0.4.3 为默认时长分配五组灯芯与辉光，首次选到 100 分钟以上才增配第六组。默认少占 23,292 字节原生像素缓冲，按画布尺寸计算。

本版通过 11 套 Lua 本地回归及七主题资源检查。模拟连续八轮 45 分钟后，文件、定时器和画布全部释放。另名安装与成长存档重启回读也已验证。此前 0.4.0 的设备记录中，Home 事件处理为 3 毫秒，加载分片 P95 为 22 毫秒，计时中整幅换景峰值为 332 毫秒。0.4.3 的物理手柄与真机耗时尚未复测。

官方仓库内的 `light_timer/package/` 是完整运行包。把该目录里的内容复制到 SD 卡的 `/sd/apps/light_timer/` 即可。投稿附带的 [36 秒预览](promo/light-timer-demo.mp4) 可独立观看。
