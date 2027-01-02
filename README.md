# <img src="app/icon/icon.svg" width="32" alt=""> RIFE Kit

[中文](README.zh.md)

The all-in-one kit for RIFE video frame interpolation: watch films with new frames, convert videos, and add interpolation to the player you already use. For Windows, Linux, Android and the browser.

RIFE Kit runs on the inference engine [rife.cpp](https://github.com/playeriv65/rife.cpp), which interpolates in real time even on integrated GPUs and phones.

<img alt="The player with a film, its frame rate raised from 24 to 60" src="docs/images/player.jpg" width="800">

*Film: Tears of Steel, (CC) Blender Foundation | mango.blender.org, CC BY 3.0.*

## Download

[Test version 0.1.0](https://github.com/playeriv65/rife-kit/releases) for Windows and Linux. [In the browser](https://rifecpp.playeriv65.com/kit/) it runs without installation, in Chrome and others with WebGPU.

## See what the engine can do

- **Player**: open a film and it plays with new frames, at the level that suits your GPU. Built on [mpv](https://mpv.io), with its formats and its keys.
- **Speed test**: how fast your GPU is at 1080p, 1440p and 4K.
- **Compare**: the same video with new frames on the left, and on the right the original, optical flow (DIS) or motion compensation as in TV chips (MEMC, from published papers).
- **Convert**: save a video with a higher frame rate or as slow motion.

## Add it to the player you already use

On Windows, one button sets up interpolation in these players, and another takes it out again:

- mpv-lazy
- portable mpv
- PotPlayer

Want another program supported? [Open an issue](https://github.com/playeriv65/rife-kit/issues).

## Try new uses

- **Videos on the web**: an extension for Chrome and Edge interpolates online videos in real time.
- **Phones**: the Android app has a browser of its own, and the phone's GPU interpolates the videos in it.
- **No installation**: the [web version](https://rifecpp.playeriv65.com/kit/) runs in the browser.

Ideas for other uses are welcome, as an issue or a pull request.

## Tested devices

NVIDIA GPUs on Linux, a Radeon 780M on Windows, and a OnePlus 15. On Linux it uses the system's mpv (0.40 or newer) and ffmpeg.

## Privacy

Videos are processed on your device only. Speed test results and error reports are sent only if you agree: [what is sent](docs/code_signing.md#privacy).

## Build

rife.cpp 0.2.4 or later, Flutter 3.47.7, Python 3.12, Node 24; on Linux the headers of GTK 3.

```
python tools/engine.py get        # rife.cpp as released, checked by the hashes in engine.json
cd app && flutter build linux     # or windows
```

Copy `rife` with its `models` from `engine/program-<system>` into the folder `tools` beside the program. For CUDA, copy the shared library from the matching `engine/cuda-<system>` into `tools` too. On Windows put a copy beside `player/rife.dll` as well. The other systems: [Windows](docs/windows.md), [Android](docs/android.md), [macOS](docs/macos.md), [browsers](web/README.md). To use an engine of your own: [docs/release.md](docs/release.md#the-engine).

## License

Apache-2.0. Parts of others: [NOTICE](NOTICE). The programs for Windows are not signed yet: [code signing policy](docs/code_signing.md).
