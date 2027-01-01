# RIFE Kit on Android

The engine on phones, its clock and its numbers: [docs/android.md](https://github.com/playeriv65/rife.cpp/blob/main/docs/android.md) of rife.cpp, which also has `bench/`.

`app/tool/build_android.sh` builds the app: Android 12 and later, arm64, target API 36, signed with the debug key of the computer that builds it.

```
python tools/engine.py get program-android-arm64 program-linux-x64 npm source
ANDROID_NDK=<r29> engine/source/players/mpv/build_android.sh <work folder> <player>
(cd web && npm ci && npm run build)      # web/README.md
ANDROID_HOME=<SDK> ANDROID_NDK=<r29> JAVA_HOME=<JDK 17> app/tool/build_android.sh <player>
```

The SDK needs the platform 36, the build tools and the same NDK as `ndk/29.0.14206865` (a link will do), else Gradle loads it. Programs and libraries of others in the package:

| | version | license |
|---|---|---|
| mpv as `libmpv.so`, with libass, FreeType, FriBidi, HarfBuzz, Little CMS, libplacebo and uchardet in it | [sources.txt](https://github.com/playeriv65/rife.cpp/blob/main/players/mpv/sources.txt), with our patches | LGPL 2.1 or later; the libraries LGPL, FTL, ISC and MIT |
| FFmpeg: seven libraries `libav*.so`, `libsw*.so`, and the programs `libffmpeg.so`, `libffprobe.so`, with dav1d and Mbed TLS | the same | LGPL 3 or later, without GPL parts (version 3 because of Mbed TLS); BSD; Apache 2.0 |
| Flutter and its packages | 3.47.7 and `app/pubspec.lock` | BSD, Apache 2.0 |
| androidx.webkit | `app/android/app/build.gradle.kts` | Apache 2.0 |

Built with `-Dgpl=false`, mpv is under the LGPL on Android as on Windows. There it runs in the process of the app, which stays under the Apache License: `libmpv_host.so` and mpv's filter only load `libmpv.so` and `librife.so` as shared
libraries. So whoever passes the APK on

- keeps mpv and FFmpeg as files of their own, which can be exchanged: replace them in the APK (`lib/arm64-v8a`), `zipalign`, sign it with a key of one's own and install it. Nothing in the app checks its signature;
- gives the texts of the licenses with it: they are in the APK (`assets/program/licenses`), and the app shows them ("View licenses" in its "About");
- offers the sources as they were compiled, with the patches and the script that builds them: `mpv-sources.tar.xz`, which `build_android.sh` makes, beside the APK in the release.

## Why it is made as it is

The same panel, actions and tests as on the desktop. What differs lies behind the ports of `app/lib/src/ports`.

**The film has a surface of its own, below a transparent Flutter view.** The widgets leave a hole where the film is, so they draw on it as anywhere else; the way over `OnPicture` and mpv is only for the desktop.

| | drawn by the GPU per frame, behind the network | Flutter, while only the film moves | HDR | pace |
|---|---|---|---|---|
| **surface of its own** | once, by mpv | rests | as it is: the surface has the colour space of the film | mpv's, and the surface asks the screen for 60 Hz |
| texture in Flutter | twice: mpv into the texture, Flutter onto the screen | draws every frame of the film | lost, Flutter's surface is SDR with 8 bits | that of Flutter's frames |
| platform view | once, as the first in the best case ([Hybrid Composition++](https://docs.flutter.dev/platform-integration/android/platform-views), experimental, API 34, Vulkan only); on other phones twice | rests, or shares the main thread | as the first | as the first |

No frame crosses the CPU: the decoder's `AHardwareBuffer` goes to the network, its output to mpv's OpenGL (`players/mpv/patches/0003` of rife.cpp, as all of our mpv).

**HDR10 and HLG reach the screen as they are** (below, "HDR"): for such a film mpv's OpenGL context makes a surface with 10 bits and the film's colour space (`players/mpv/patches/0005`), as
[Media3](https://github.com/androidx/media/blob/release/libraries/common/src/main/java/androidx/media3/common/util/GlUtil.java) does for its effects. Decided 2026-12-27 between

| | values | drawn by the GPU per frame | subtitles | what it needs |
|---|---|---|---|---|
| **OpenGL surface with the colour space of the film** | those of the film, dithered to 10 bits | once, as for SDR | mpv's, white at 203 cd/m² | 200 lines in mpv's Android context |
| Vulkan swapchain with `vo=gpu-next` | the same | once | the same | libplacebo with Vulkan, and a new way for the decoder's buffers |
| the network's buffers straight to the display (`ASurfaceTransaction`, as `bench/screen`) | those of the film | none | on a second surface | a video output of its own for mpv; also takes less power, for SDR too |

**mpv runs in the process of the app**, because no other process can draw into its window; Dart starts it with FFI (`app/native/mpv_host.c`, 100 lines, which also hand over the surface when it comes and goes). They speak over mpv's JSON
connection, a socket in the app's private folder, as on the desktop: `MpvPlayer`, its states and its tests are the same code. Calls of `mpv_command` would need a second translation of every command and event, for a few messages per second.

**`rife` and FFmpeg stay programs.** Android lets an app start programs from the folder of its own libraries, so they are packed as `librife_program.so` and `libffmpeg.so`, and `ProcessRife` is that of the desktop: progress,
cancelling by closed input, and a crash of a driver that does not take the app with it. The encoder is MediaCodec. While a file is worked on, a foreground service of the type for media processing holds the app, with the progress and "cancel" in its
notification. Such a service may run [6 hours a day](https://developer.android.com/develop/background-work/services/fgs/timeout), counted anew whenever the app is opened.

**Files** come from the system's picker, "Open with" and "Share" as `content://` addresses; the player needs no permission. mpv opens these addresses itself (FFmpeg's protocol `content`), and the permission is kept, so that the
list of the last films works later. `rife` is another process and cannot open them: when a tool is used for the first time the app asks for the permission to read videos and passes on their paths. Android lets an app write new videos into the usual folders, so the
result lies beside its source as on the desktop, and the gallery is told about it.

## HDR

A film in HDR10 (PQ) or HLG gets a surface with 10 bits, BT.2020 and its transfer function, and its static metadata go along; nothing is mapped, the display does that. This needs Android 13 and a screen that names the kind among its
HDR types; mpv maps it to SDR otherwise, as before. A film in SDR has the surface that it always had. Dolby Vision and the changing metadata of HDR10+ are not passed on. `FilmView.kt` asks the screen, mpv's option `android-surface-hdr` hears it.

Seen on a OnePlus 15 (Android 16, screen with HDR10, HLG, HDR10+ and Dolby Vision) on 2026-12-27:

- `dumpsys SurfaceFlinger`: the film's layer is `BT2020_PQ` with `hdr metadata types=3` (mastering display and light level), format RGBA_1010102, composed by the display itself (`DEVICE`). While it is there the panel goes from 21 to 103 nits for SDR white
  of the film, and the system dims the controls of the app by the same factor (`dimmingRatio` 0.2), so they stay as bright as before. A film in SDR has `V0_SRGB` and no dimming.
- Values, of 1023: patches of 32 greys and 16 colours at most 0.5 off, 0.9 in frames that the network passes on, and 1.7 in new ones: the filter of the output (`coefficients.slang`) computes in fp16, which moves 6% of the codes of 10 bits to the next one, and none of 8 bits; a ramp through all codes keeps every code. Frames of a film that the network only passes on are 0.3 off in the mean, P99 1.3.
- 24 to 60 frames per second at 1080p, 720 lines, 5 blocks, 3671 pictures in 61 s: 16.7 ms apart in the mean, P90, P95 and P99 16.6, max 33. The 20 longer ones are none of the network's: the screen runs at 60.2 Hz, so one refresh in 4.4 s
  has no new picture, and the test film has a cut in its time stamps every 10 s. The same film mapped to SDR: 19 and 20.
- Power of the whole phone at that level, a dark film: 1.9 W in HDR and 2.1 W mapped to SDR, 5 passes each. Two more passes in HDR took 3.0 W from beginning to end, without late frames.
  That was the GPU at 1200 MHz in spite of its limit (see [The clock](https://github.com/playeriv65/rife.cpp/blob/main/docs/android.md#the-clock)), not HDR. Without new frames: 0.7 W in HDR, 0.8 to 0.9 W mapped to SDR, one pass each for a dark and a bright film.
- 4K at 24 frames per second plays with 60 as well; with the preset "Balanced" the player goes down to 480 lines there, in SDR as in HDR.

`app/test/android/pixels` checks this on a phone without showing anything: the surface is one that can be read, and patches of known values are compared with what the system would get.

```
app/test/android/pixels/build.sh app/build/android/lib/arm64-v8a <player>/include out
python app/test/android/pixels/pixels.py out engine/program-linux-x64/models/rife-4.25-lite-enhanced.gguf
```

## Links

`https://` works in "Open link", from "Share" (a text with a link in it) and from "Open with" (a link to a video). FFmpeg checks the certificate against the authorities that Android trusts, and the app says when it is wrong. Android keeps
these in a folder with one file each, `/system/etc/security/cacerts`, since Android 14 `/apex/com.android.conscrypt/cacerts`. FFmpeg gives Mbed TLS only a file, so the app writes one from Android's own list of them (`AndroidCAStore`)
whenever it starts; authorities that the user has switched off are missing there, and those that the user has added are left out, as in other apps.
After a break mpv connects again, for 11 seconds; it holds 64 MB of the film ahead and 16 MB behind (mpv-android: 64 and 64).

`app/test/android/links_test.dart` opens links with the libraries of the APK without a phone: in QEMU, with the system's libraries from an [image of Android for its emulator](https://developer.android.com/studio/run/managing-avds) for arm64
(`system.img` in it, unpacked with 7-Zip: `/system/lib64`, `/system/bin/linker64`, `/system/etc/security` and the parts in `/system/apex`, each to `/apex/<name>`; plus an `/system/etc/hosts` with `localhost`). `test/android/native/mpv_main.c`, linked
with `libmpv_host.so`, is the program; `KIT_MPV_PROGRAM` is a script that starts it:

```
exec qemu-aarch64-static -L <image> -E ANDROID_DNS_MODE=local -E LD_LIBRARY_PATH=<libraries of the APK>:/apex/com.android.{art,i18n,os.statsd,neuralnetworks,media}/lib64 mpv_main "$@"    # one path for each
```

## Browser

A film that plays goes on in a small window when the user goes to the home screen (`SmallWindow.kt`, picture in picture that Android enters by itself), in the player and in the browser, where our picture fills the window and the page keeps its
size behind it. The settings have a switch for it. Android asks nobody at that moment, so it is told whenever something begins or ends to play.

Browsers on Android take no extension of ours, so "Browser" in the bar is one with new frames in the videos of web sites: the code of the browser extension (`web/webview`, [web/README.md](../web/README.md)) in Android's WebView. It has
tabs, incognito tabs, bookmarks, history, search suggestions, downloads, the page for computers, icons on the home screen, and a first page with sites (`web/webview/sites`).

| | |
|---|---|
| `ui/browser` | the interface; history, bookmarks, downloads and tabs are pages of Flutter, never web pages, so no site can read them |
| `state/browsing.dart` | the tabs, and what the user wants of each site |
| `state/web_library.dart` | what is kept, in `browser.json` |
| `android/web_look_ups.dart` | what the app itself asks: suggestions of Bing, and the signs of the sites on the first page |
| `WebPages.kt`, `WebTab.kt` | all pages, of which one is seen, and the page of a tab |
| `PageLink.kt` | the way between a page and the app |
| `WebFilm.kt`, `FilmPlayer.kt`, `MpvClient.kt` | the video of a page in our own player: the view with its surface, how it keeps step with the page (tested without a phone), and mpv through `native/mpv_client.c` |
| `FilmParts.kt`, `FilmClock.kt` | the pieces of a stream, and the two clocks |
| `Incognito.kt`, `WebFiles.kt`, `WebShortcuts.kt` | the profile of incognito tabs, downloads by Android's own DownloadManager, icons on the home screen |

- **The page lies in the window, as the film does**, and Flutter leaves a hole there: a view inside of Flutter's would be drawn by Flutter once more, or wait for it with every picture. For the fingers it is above Flutter's view, but while a menu, a dialog or another page of ours is open (`WebPages.cover`).
- **Pages cannot reach our code.** Scripts and the way to the app are in a JavaScript world of their own (`addJavaScriptOnEvent`, `addWebMessageListener`; feature `JS_INJECTION_IN_FRAME_AND_WORLD`). An older WebView shows the page without new
  frames, and the app says so.
- **The video of a page is shown by our own player wherever that is possible**, below the WebView, which gets a transparent hole there (`web/webview/native`). The page's <video> goes on unseen: it has the sound, the time, the browser's own controls and the
  words of a <track>. The player follows its clock with small changes of speed. While the page scrolls, jumps or changes its size, and whenever the player fails, the hole closes and the page's own picture is there. mpv loads the same address, with the
  referrer, name and cookies of the browser; from a stream (Media Source Extensions) it gets the pictures that the page hands to its own player, fragmented MP4 or WebM, as they come: `fragments.js` and `clusters.js`
  make small fragments of their own of them, which begin at every key frame, as live pages cut theirs anywhere. mpv decodes from the key frame to where the page is (`players/mpv/patches/0007` of rife.cpp).
- **WebGPU in the page makes the frames where the player cannot**: videos in a frame of another page, `http:` and `data:` addresses, streams that a worker of the page makes, mirrored or turned ones, those that mpv cannot open, that show nothing within 5 s or fall
  behind twice in that time. An address that does not answer or whose connection breaks is asked once more.
  Nobody has to choose. Before the first new frames the browser holds the clock of the GPU at 700 MHz for the process of the app, see [the engine's docs](https://github.com/playeriv65/rife.cpp/blob/main/docs/android.md#the-clock).
- The player has the levels of RIFE Kit's speed test, WebGPU times itself. A tab that is not seen has no player: it stops its video and gives the memory back. Opening the browser ends a speed test and pauses the film of the player.
- **What a page can get from it, if its process were taken over:** the engine, the model, preset, language and monitor, and that our player opens an `https:` address. It can change nothing but the times that the engine keeps of itself.
- **The rules of the page (CSP) hold for our scripts too**, other than in an extension. So each script is one file that the app runs, model and `plan.wasm` come as messages, and the worker is started from its text; where a page forbids that, the page
  itself draws. A page that forbids WebAssembly gets no new frames.
- **Page for computers**: some sites lead people with a phone to their app. `web/webview/sites` says which open as on a computer, and what they wear to fit the window; a button does it for any other site. The browser still says that it is a WebView.
- **The page for computers is 1280 wide** (`web/webview/wide.js`), or most sites would show their narrow layout, some with a smaller video.
- **Four pages stay in memory**; another tab loads its page again when it is chosen, as all do after a start.
- **Incognito tabs** have a WebView profile of their own (feature `MULTI_PROFILE`; without it there are none). It is emptied with the last of them and deleted at the next start. They come into no list, what is typed there is sent nowhere before it is
  a search, and what is chosen for a site there is forgotten.
- What is typed goes to Bing for suggestions, where it is searched for too; addresses do not.
- A page opens a new tab only after a touch. A file is loaded after a yes.
- `JavaScriptReplyProxy.executeJavaScript` needs a receiver: WebView 159 calls it also when it is null, and the app falls (`PageLinkTest.kt`).
- https only; no file access, no camera, no microphone. The WebView's statistics for Google are off, and sites are not told the name of the app where the WebView allows that.
- Google refuses its login in a WebView ([its rule](https://developers.google.com/identity/protocols/oauth2/policies)), so YouTube works without an account only.
- Films with copy protection stay as they are.
- The debug build opens an address by `am start -n com.playeriv65.rife_kit/.MainActivity -a com.playeriv65.rife_kit.SITE -d <address>`, as an icon on the home screen does; its pages have a debugger then.

## Power

### RIFE Kit with the DSP

A film with sound (Tears of Steel, 24 frames per second, cut to 16:9) in the app itself on 2026-12-29, 50 s per row, the level set by hand; the GPU was seen at 646 MHz at the beginning and the end of every row. ms per source frame, of
which there are 41.7; W of the whole phone on its battery, by the current that it reports:

| film, level | | mean | P90 | P95 | P99 | max | late | GPU busy | W |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1080p, 720-5, to 60, two rows each | GPU alone | 23.1 | 25.8 | 26.4 | 28.5 | 47.8 | 4 of 2401 | 52% | 2.55 |
| | GPU and DSP | **14.4** | 16.4 | 16.9 | 20.4 | 27.7 | 0 of 2400 | 35% | 2.34 |
| 4K, 1080-4, to 60 | GPU alone | 27.1 | 31.3 | 32.4 | 36.6 | 46.3 | 5 of 1202 | 63% | 3.23 |
| | GPU and DSP | **20.6** | 23.4 | 24.1 | 26.4 | 34.1 | 0 of 1200 | 50% | 2.91 |
| 1080p, 720-4, to 120 | GPU alone | 24.9 | 26.4 | 27.1 | 29.3 | 45.3 | 5 of 1201 | 53% | 2.80 |
| | GPU and DSP | **19.8** | 20.9 | 21.4 | 25.6 | 27.6 | 0 of 1202 | 40% | 2.85 |
| 4K, 1080-4, to 120 | GPU alone | 31.3 | 32.8 | 34.6 | 38.7 | 65.4 | 8 of 1202 | 69% | 3.85 |
| | GPU and DSP | **27.8** | 30.3 | 30.9 | 34.0 | 41.5 | 0 of 1200 | 61% | 3.65 |

- On the screen both look alike at 60: 1% of the distances between two pictures are longer than one refresh with the DSP and without it, as the filter keeps some frames ahead. 120 needed a changed build: the app asks the screen for 60 Hz
  and offers no 120 on phones, and the screen went on at 60 Hz.
- The DSP computes the levels that the presets take. A level named by hand beside them, such as all lines of a 1080p film (`full-5`), runs on the GPU alone: 30 ms, P99 38, 8 of 1201 late.
- The process on the DSP was ended in the middle of a film: 0.7 s without new frames when the kernels for the GPU alone were cached, 5.7 s when they were not. The film played on, and the next one used the DSP again.

### What the app adds to the engine

One film (1080p, 24 frames per second, sound at volume 0), the same 120 s of it, 720-5 on GPU and DSP to 60 per second, fixed brightness, clock at 726 MHz or below, no charger, 2026-12-29. Two rows each, in turns, 0.01 to 0.07 W apart. W of the whole phone,
from the battery's current, scaled to its charge counter. ms per source frame, of 41.7; no frame was late:

| | without new frames | with | difference | ms: mean, P95, P99, max | GPU alone: difference |
|---|---:|---:|---:|---|---:|
| engine alone, frames in memory, black screen (`bench --play`) | 0.48 | 1.46 | **0.98** | 9.6, 11.0, 12.1, 12 | 1.18 |
| decoder, engine and display (`bench/screen`) | 0.56 | 1.87 | **1.31** | 12.0, 13.1, 14.2, 38 | |
| RIFE Kit's player | 0.76 | 2.20 | **1.44** | 13.8, 16.6, 18.7, 31 | 1.71 |
| RIFE Kit's browser, a page on the phone, full screen | 0.75 | 2.32 | **1.57** | 14.5, 17.5, 19.6, 32 | |

So the player takes 0.46 W more for new frames than the engine alone:

- 0.13 W: 60 pictures per second on the display instead of 24. The decoder's buffers shown again (`bench/screen --again`), no work for the GPU.
- 0.20 W: frames in and out of buffers of the system, which `bench/screen` has too. Copies in place of the new frames take 0.42 W by themselves, though the GPU works for less than a tenth of the time.
- 0.13 W: what the player does beyond that. The GPU is busy a third of the time, not a sixth: mpv draws every picture once more. The display composes everything itself (no frame by the system's GPU), and Flutter draws once a second.

The browser takes 0.14 W more than the player: the page's own video goes on unseen, so two decoders run, with 0.25 s more of CPU time per second.
The screen ran at 90 Hz in these rows; at 60 Hz the player took the same in 20 s each (0.76 and 2.21 W).

These rows are from before mpv drew less: it draws a film with its own pixels, or as large as on a screen of 1920 x 1080 if it is smaller, and the display scales that to the 1272 lines of the screen (`FilmSurface.kt`), in the player and in the browser: 1.96 W with new frames, 0.17 less, no late frame (1080p, 720-5, 30 s each, A B A B, the same day). A 4K film is still drawn with all lines of the screen.
