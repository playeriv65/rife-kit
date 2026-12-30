# <img src="app/icon/icon.svg" width="32" alt=""> RIFE Kit

[English](README.md)

给视频补帧：24 帧的影片按 60 帧播放，也能做慢动作。支持 Windows、Linux、Android 和浏览器。

RIFE Kit 是引擎 [rife.cpp](https://github.com/playeriv65/rife.cpp) 的图形界面，用你的显卡运行神经网络 [RIFE](https://github.com/hzwer/Practical-RIFE)。

<img alt="播放器正在播放一部电影，帧率从 24 补到 60" src="docs/images/player.zh.jpg" width="800">

*影片：Tears of Steel，(CC) Blender Foundation | mango.blender.org，CC BY 3.0。*

## 下载

还没有发布安装包。[网页版](https://rifecpp.playeriv65.com/kit/)不用安装，用 Chrome 等支持 WebGPU 的浏览器打开就行。

## 功能

- **播放器**：打开影片就边放边补帧，不用设置。画面由 [mpv](https://mpv.io) 播放，mpv 能放的它都能放，按键也和 mpv 一样。
- **工具**：补帧和慢动作把视频做成新文件，对比把原视频和结果放在一起看。
- **本机**：你的显卡在 1080p、1440p 和 4K 下有多快，流畅、平衡、画质各用哪一级。
- **网页视频**：Chrome 和 Edge 用插件，Android 版自带浏览器。
- **接入其他播放器**：一个按钮把引擎装进 mpv-lazy、便携版 mpv 或 PotPlayer，也能还原（Windows）。

自带一小段演示：左边补帧，右边是原片、光流法（DIS）或电视芯片那类运动补偿（MEMC，按公开论文实现）。

在 Linux 上的 NVIDIA 显卡、Windows 上的 Radeon 780M 和一加 15 上运行过。Linux 版使用系统里的 mpv（0.40 或更新）和 ffmpeg。

## 隐私

视频不会离开你的电脑，你同意之前什么都不发送：[报告里有什么](docs/code_signing.md#privacy)。

## 编译

需要 Flutter 3.47.7、Python 3.12、Node 24，Linux 上还要 GTK 3 的头文件。

```
python tools/engine.py get        # 下载 rife.cpp 的发布包，按 engine.json 里的哈希校验
cd app && flutter build linux     # 或 windows
```

把 `engine/program-<系统>` 里的 `rife` 和 `models` 复制到程序旁边的 `tools` 文件夹。其他系统：[Windows](docs/windows.md)、[Android](docs/android.md)、[macOS](docs/macos.md)、[浏览器](web/README.md)。换成自己编译的引擎：[docs/release.md](docs/release.md#the-engine)。

## 许可证

Apache-2.0。用到的他人成果见 [NOTICE](NOTICE)。Windows 程序还没有签名：[代码签名政策](docs/code_signing.md)。
