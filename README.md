# <img src="app/icon/icon.svg" width="32" alt=""> RIFE Kit

[中文](README.zh.md)

New frames for videos: 24 frames per second play as 60, and clips become slow motion. For Windows, Linux and Android, and in the browser.

RIFE Kit is a window for the engine [rife.cpp](https://github.com/playeriv65/rife.cpp), which runs the neural network [RIFE](https://github.com/hzwer/Practical-RIFE) on your GPU.

<img alt="The player with a film, its frame rate raised from 24 to 60" src="docs/images/player.jpg" width="800">

*Film: Tears of Steel, (CC) Blender Foundation | mango.blender.org, CC BY 3.0.*

## Download

There is no release yet. [In the browser](https://rifecpp.playeriv65.com/kit/) it runs without installation, in Chrome and others with WebGPU.

## What is in it

- **Player**: open a film and it plays with new frames; nothing to set up. The picture is that of [mpv](https://mpv.io), so it plays what mpv plays and knows mpv's keys.
- **Tools**: frame interpolation and slow motion make new files from yours; compare shows a video and its result together.
- **This device**: how fast your GPU is at 1080p, 1440p and 4K, and which levels smooth, balanced and quality are on it.
- **Videos in web pages**: an extension for Chrome and Edge, and a browser in the app for Android.
- **Other players**: one button puts the engine into mpv-lazy, a portable mpv or PotPlayer, and takes it out again (Windows).

A short demo comes along: new frames on the left, and on the right the film as it is, optical flow (DIS) or motion compensation as in TV chips (MEMC, from published papers).

It has run on NVIDIA under Linux, on a Radeon 780M under Windows and on a OnePlus 15. On Linux it uses the mpv (0.40 or newer) and ffmpeg of the system.

## Privacy

Videos stay on your computer, and nothing is sent before you say yes: [what a report contains](docs/code_signing.md#privacy).

## Build

Flutter 3.47.7, Python 3.12, Node 24; on Linux the headers of GTK 3.

```
python tools/engine.py get        # rife.cpp as released, checked by the hashes in engine.json
cd app && flutter build linux     # or windows
```

Copy `rife` with its `models` from `engine/program-<system>` into the folder `tools` beside the program. The other systems: [Windows](docs/windows.md), [Android](docs/android.md), [macOS](docs/macos.md), [browsers](web/README.md). To use an engine of your own: [docs/release.md](docs/release.md#the-engine).

## License

Apache-2.0. Parts of others: [NOTICE](NOTICE). The programs for Windows are not signed yet: [code signing policy](docs/code_signing.md).
