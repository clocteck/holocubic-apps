# 三体运动时钟 1.3 · Three Body Motion Clock

作者 [WeijianL1](https://github.com/WeijianL1) · [English](#english)

![三体运动时钟桌面模拟预览](preview.gif)

将 `package/` 内的文件复制到 HoloCubic SD 卡上的 `/sd/apps/ThreeBodyClock/`，重新扫描应用。控制页跟随应用目录名。打开时以当前姿态作为正面。时钟使用系统时区及 12/24 小时制，设备 HOME 或手柄 HOME / SELECT 退出。

## 轨道选择与循环

默认单独展示选中的轨道。勾选「循环展示所有轨道」后从当前轨道开始，每运行一个完整周期按控制页顺序切换，最后一组回到第一组。循环由设备执行，关闭网页后继续运行。中途改变模拟速度会保留进度。取消勾选可停留在当前轨道，点击任一轨道则直接切换到该轨道并退出循环。

只有手动操作会写入偏好文件，自动切换不写卡。重启时从上次保存的轨道开始，保留循环开关。

## 全屏显示

星轨和天体使用整个 320×240 画布。时分、日期在最前方的固定图层，黑色透明键和细暗边让星光可以从笔画之间穿过。体感视角同时控制相机旋转和与深度有关的视差，远处星空只移动数个像素。

为加强小屏幕上的纵深感，星盘显示直径按透视倍率的平方缩放，光晕单独做较弱的缩放。背景星场亮度乘以 0.57。仅改变显示，不改变质量和力学计算。

## 体感

- 左右倾斜和前后俯仰控制镜头。绕竖直方向转动方块可环顾轨道。控制页支持关闭、自然、灵敏三档，角速度积分产生方向偏差时可用「以当前姿态为正面」回正。
- 从固件读取校准过的俯仰、横滚角，以及 `imu.raw()` 的六轴原始计数。用平滑后的重力方向投影陀螺仪角速度，处理零偏、死区、重复帧和时间戳回绕。旧固件没有原始采样时只使用倾角。
- 体感跟踪旋转，无法测量空间绝对位置或头部位置。透视投影、近远星盘缩放、交会时的遮光近似、轨迹和背景视差由相机产生。时钟固定，晃动不会给星体施加额外的力。

## 数值模型

三个等质量质点相互施加牛顿引力，单位取 G=m=1。显示周期可选 18、32、60 秒。星体尺寸、辐射色、光晕和时间比例均为显示设计。运行时相机有轻微自动运动。所有周期都指三颗星分别回到各自初始位置与速度所需的时间。

| 模式 | 运动 |
| --- | --- |
| 空间 1∶1、3∶4、4∶3 | 一对天体绕轴旋转，第三颗沿轴往返。比值分别给出绕轴周数与轴向振荡次数。三条轨迹不共用一个固定平面。 |
| 八字 | 三颗星相隔三分之一周期沿同一条八字曲线运行。 |
| 拉格朗日、欧拉 | 椭圆型中心构型。前者始终为正三角形，后者始终共线。 |
| 蝴蝶 I、阴阳 I | 平面周期解，含高速近距离交会。 |

空间等腰解取成对的水平坐标 ±r(cos θ,sin θ)，共同高度 z，第三颗位于高度 −2z 的轴上。初始 r=1，径向速度、z、θ 为零。用数值打靶调整角动量与竖向初速，使 z 首次达到极值时径向速度为零、转角为 πp/(2q)。求解和闭合验证见 `src/solutions.py`。参见[空间等腰周期解研究](https://www.aimsciences.org/article/doi/10.3934/dcds.2017169)。

八字解参见 [Chenciner 和 Montgomery](https://arxiv.org/abs/math/0011268)。蝴蝶与阴阳初值以 [Li 和 Liao 表 I](https://arxiv.org/abs/1312.6796) 为起点，对初速和周期作半周期对称性校正，让第三颗回到原点且另两颗速度相同。代码中的值为本项目数值修正结果。

`.orb` 只包含轨道周期、半径和 192 组位置与速度，均为小端单精度浮点数。设备端每帧按三个方向的实际引力做四阶 Yoshida 积分，近距离自动缩短步长。初次加载使用参考位置填充历史轨迹，随后记录积分结果。每 1/48 周期使用一次离线 DOP853 参考状态校正嵌入式浮点漂移。超过半秒的停顿只追赶半秒。轨道周期性有数值验证，未作解析证明。

## 1.3.0 退出测试

- [x] 已在 HoloCubic 真机上验证设备 HOME 键可退出应用。
- [x] 已使用 Xbox 无线手柄通过 HID Pad 在真机上验证退出。应用接受映射后的 HOME 或 SELECT。

## 重建

使用 Python 3、NumPy、SciPy、Pillow、Lupa、imageio-ffmpeg。仓库内 `package/` 是设备运行所需的全部文件。在本目录运行以下命令即可重建和检验。

```sh
python3 src/solutions.py
python3 src/assets.py
python3 src/icon.py
python3 src/thumbs.py
lua5.3 src/test.lua
lua5.3 src/test_motion.lua
lua5.3 src/test_cycle.lua
# 控制页测试另需 Node.js 与 jsdom 26
node src/test_control.cjs
python3 src/demo.py
python3 src/preview.py video
```

桌面预览使用设备端 Lua 和程序生成的 RGB565 图像，以 Pillow 近似 LVGL 混色。视频每四秒切换一种模式，使用模拟姿态输入与固定的示例时间。顺序与上表一致。真机不播放视频。

## English

Copy the contents of `package/` into `/sd/apps/ThreeBodyClock/` and rescan apps. The device clock follows the system time zone and 12/24-hour format. Use the control page to pick an orbit, cycle through all eight, adjust the simulation period and trails, or recenter the motion sensor. The display tracks orientation, not absolute position. Press HOME on the device or a mapped gamepad HOME / SELECT button to exit.

The embedded simulation uses three equal masses and Newtonian gravity. It advances with fourth-order steps between reference states. The three spatial isosceles solutions and five planar solutions are generated with `src/solutions.py`. The star field, radiance maps and digits are generated locally. The preview is a desktop simulation with sample time and virtual tilt.
