# Why RIFE Kit is made as it is

One app for all systems: everything to do with new frames for videos, for people who do not program. It is a window for the engine [rife.cpp](https://github.com/playeriv65/rife.cpp) and takes it as its releases have it (`tools/engine.py`): the program `rife` with its table of actions
([cli.md](https://github.com/playeriv65/rife.cpp/blob/main/docs/cli.md)), on Android and in mpv the library, in a browser the package for npm. Folders and ports: `app/AGENTS.md`.

## On Android

The same panel, actions and tests as on the desktop (decided 2026-12-23). What differs lies behind the ports of `app/lib/src/ports`. Android 12 and later, arm64; target API 36, which Google Play asks for
[since 2026-08-31](https://developer.android.com/google/play/requirements/target-sdk).

**The film has a surface of its own, below a transparent Flutter view.** The widgets leave a hole where the film is, so they draw on it as anywhere else; the way over `OnPicture` and mpv is only for the desktop.

| | drawn by the GPU per frame, behind the network | Flutter, while only the film moves | HDR | pace |
|---|---|---|---|---|
| **surface of its own** | once, by mpv | rests | as it is: the surface has the colour space of the film | mpv's, and the surface asks the screen for 60 Hz |
| texture in Flutter | twice: mpv into the texture, Flutter onto the screen | draws every frame of the film | lost, Flutter's surface is SDR with 8 bits | that of Flutter's frames |
| platform view | once, as the first in the best case ([Hybrid Composition++](https://docs.flutter.dev/platform-integration/android/platform-views), experimental, API 34, Vulkan only); on other phones twice | rests, or shares the main thread | as the first | as the first |

No frame crosses the CPU: the decoder's `AHardwareBuffer` goes to the network, its output to mpv's OpenGL (`players/mpv/patches/0003` of rife.cpp, as all of our mpv). What `bench/screen` of rife.cpp shows is still to be won: it hands the
network's buffers to the display without drawing and takes 1.9 W for the whole phone (1080p, 24 to 60) where a player takes 2.2 W (`docs/android.md`, "What the app adds to the engine"). That needs a video output of mpv that does the same, with subtitles on a second surface, and only a surface of its own
allows it.

**HDR10 and HLG reach the screen as they are** (`docs/android.md`, "HDR"): for such a film mpv's OpenGL context makes a surface with 10 bits and the film's colour space (`players/mpv/patches/0005`), as
[Media3](https://github.com/androidx/media/blob/release/libraries/common/src/main/java/androidx/media3/common/util/GlUtil.java) does for its effects. Decided 2026-12-27 between

| | values | drawn by the GPU per frame | subtitles | what it needs |
|---|---|---|---|---|
| **OpenGL surface with the colour space of the film** | those of the film, dithered to 10 bits | once, as for SDR | mpv's, white at 203 cd/m² | 200 lines in mpv's Android context |
| Vulkan swapchain with `vo=gpu-next` | the same | once | the same | libplacebo with Vulkan, and a new way for the decoder's buffers |
| the network's buffers straight to the display (`ASurfaceTransaction`, as `bench/screen`) | those of the film | none | on a second surface | a video output of its own for mpv; also saves the power named above, for SDR too |

**mpv runs in the process of the app**, because no other process can draw into its window; Dart starts it with FFI (`app/native/mpv_host.c`, 100 lines, which also hand over the surface when it comes and goes). They speak over mpv's JSON
connection, a socket in the app's private folder, as on the desktop: `MpvPlayer`, its states and its tests are the same code. Calls of `mpv_command` would need a second translation of every command and event, for a few messages per second.

**`rife` and FFmpeg stay programs.** Android lets an app start programs from the folder of its own libraries, so they are packed as `librife_program.so` and `libffmpeg.so`, and `ProcessRife` is that of the desktop: progress,
cancelling by closed input, and a crash of a driver that does not take the app with it. The encoder is MediaCodec. While a file is worked on, a foreground service of the type for media processing holds the app, with the progress and "cancel" in its
notification. Such a service may run [6 hours a day](https://developer.android.com/develop/background-work/services/fgs/timeout), counted anew whenever the app is opened.

**Files** come from the system's picker, "Open with" and "Share" as `content://` addresses; the player needs no permission. mpv opens these addresses itself (FFmpeg's protocol `content`), and the permission is kept, so that the
list of the last films works later. `rife` is another process and cannot open them: when a tool is used for the first time the app asks for the permission to read videos and passes on their paths. Android lets an app write new videos into the usual folders, so the
result lies beside its source as on the desktop, and the gallery is told about it.

## On macOS

As on Android: mpv in the process of the app, drawing into a view of its own below a transparent Flutter view, with `rife` and FFmpeg as programs beside it (decided 2026-12-27). What was compared, how it is built and how it opens: [macos.md](macos.md). There is no package to download yet: it has run on a Mac of GitHub, whose
GPU is a virtual one, and no person has used it.

## In a browser

The player, the comparison, "This device" and the models are there (`app/AGENTS.md`, "In a browser"); nothing is published. The site for it (`site/` of rife.cpp) holds the models too, since pages cannot read GitHub's releases.
Open: how smooth it is on a real screen, Firefox and Safari, a phone's gestures (a finger only calls the bars so far), 120 per second, a check of the pictures in the speed test as `rife` does it.

**The tools** make files as `rife` does ([web/README.md](https://github.com/playeriv65/rife.cpp/blob/main/web/README.md#files) of rife.cpp). Chrome could write straight to a chosen file (`showSaveFilePicker`); all browsers keep the result in the page's own files first, up to its quota, and save it from there.
