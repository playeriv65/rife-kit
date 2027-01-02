# <img src="app/icon/icon.svg" width="32" alt=""> RIFE Kit

[English](README.md)

RIFE 视频补帧的一站式解决方案：看视频、处理视频、给已有的播放器加上补帧，都在这里完成。支持 Windows、Linux、Android 和浏览器。

RIFE Kit 使用推理引擎 [rife.cpp](https://github.com/playeriv65/rife.cpp)，核显和手机也能实时补帧。

<img alt="播放器正在播放一部电影，帧率从 24 补到 60" src="docs/images/player.zh.jpg" width="800">

*影片：Tears of Steel，(CC) Blender Foundation | mango.blender.org，CC BY 3.0。*

## 下载

[测试版 0.1.0](https://github.com/playeriv65/rife-kit/releases)支持 Windows 和 Linux。也可以直接使用[网页版](https://rifecpp.playeriv65.com/kit/)，需要 Chrome 等支持 WebGPU 的浏览器。

## 体验引擎

- **播放器**：打开影片即可实时补帧，自动选择适合你 GPU 的档位。基于 [mpv](https://mpv.io)，支持的格式和快捷键与 mpv 一致。
- **测速**：查看你的 GPU 在 1080p、1440p 和 4K 下的速度。
- **对比**：同一段视频，左边补帧，右边是原片、光流法（DIS）或电视芯片采用的运动补偿（MEMC，按公开论文实现）。
- **转换**：把视频补帧或制作成慢动作，保存为新文件。

## 一键接入已有的播放器

在 Windows 上，点击一个按钮即可为以下播放器装好补帧，也可以随时还原：

- mpv-lazy（mpv 懒人包）
- 便携版 mpv
- PotPlayer

希望支持其他软件，请[提交 issue](https://github.com/playeriv65/rife-kit/issues)。

## 探索新的场景

- **网页视频**：Chrome 和 Edge 扩展，在线视频也能实时补帧。
- **手机**：Android 应用自带浏览器，网页视频由手机 GPU 实时补帧。
- **无需安装**：[网页版](https://rifecpp.playeriv65.com/kit/)直接在浏览器中运行。

有新的想法，欢迎提交 issue 或 PR。

## 已测试的设备

Linux 上的 NVIDIA GPU、Windows 上的 Radeon 780M、一加 15。Linux 版使用系统自带的 mpv（0.40 或更新版本）和 ffmpeg。

## 隐私

视频只在本地处理。测速结果和错误报告仅在你同意后发送：[发送的内容](docs/code_signing.md#privacy)。

## 编译

需要 rife.cpp 0.2.4 或更高版本、Flutter 3.47.7、Python 3.12、Node 24，Linux 上还要 GTK 3 的头文件。

```
python tools/engine.py get        # 下载 rife.cpp 的发布包，按 engine.json 里的哈希校验
cd app && flutter build linux     # 或 windows
```

把 `engine/program-<系统>` 里的 `rife` 和 `models` 复制到程序旁边的 `tools` 文件夹。要用 CUDA，把同版本 `engine/cuda-<系统>` 里的动态库也复制到 `tools`。Windows 上还要在 `player/rife.dll` 旁放一份。其他系统：[Windows](docs/windows.md)、[Android](docs/android.md)、[macOS](docs/macos.md)、[浏览器](web/README.md)。换成自己编译的引擎：[docs/release.md](docs/release.md#the-engine)。

## 许可证

Apache-2.0。用到的他人成果见 [NOTICE](NOTICE)。Windows 程序还没有签名：[代码签名政策](docs/code_signing.md)。
