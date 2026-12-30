# RIFE Kit in browsers

New frames over the videos of other pages: the browser extension, and the scripts that the app for Android puts into pages. The network, the player on a `<video>` and the tools for files are the engine's, [rife.cpp for browsers](https://github.com/playeriv65/rife.cpp/blob/main/web/README.md); they come as its package
for npm (`tools/engine.py`), and `src/` uses what that exports, `rife.cpp/player` and others. The page itself is the app: `app/lib/start_web.dart`.

|                 |                                                                                                                                                                                                                                                                                                                                                                          |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `src/cover.ts`  | `new Cover(files, told)`: new frames over the video of a page that knows nothing of them                                                                                                                                                                                                                                                                                 |
| `src/panel.ts`  | what the popup shows; `src/monitor.ts` is the performance monitor on the video, `src/words.ts` is what both say                                                                                                                                                                                                                                                          |
| `src/page.ts`   | which video of a page is meant, whether it can be read, where in the page something belongs that lies over it                                                                                                                                                                                                                                                            |
| `src/record.ts` | what the extension writes down about the video of a page for a report: the name of the site, size and rate of the film, level, times, late pictures and why, errors; no address, no title. `extension/records.js` keeps the last five pages                                                                                                                              |
| `src/log.ts`    | the log of RIFE Kit in a browser, which goes along with a report: what the browser and its GPU are, what is allocated, what takes long, what fails, and what the app writes. `/kit/?log` shows it over the page, for phones without a debugger                                                                                                                           |
| `extension/`    | Manifest V3. The popup of its button puts a canvas over the largest video of the page. Its home page is RIFE Kit                                                                                                                                                                                                                                                         |
| `webview/`      | the extension's code for the browser of RIFE Kit on Android (docs/android.md, "Browser"): `chrome.js` and `files.js` stand in for the browser and the package, `start.js` waits for a video in every frame, `wide.js` gives pages for computers their width, `native/` lets the app show the video through a hole in the page, `sites/` has the sites and what they wear |
| `src/kept.ts`   | what RIFE Kit keeps of a person's choice, as the extension reads it                                                                                                                                                                                                                                                                                                      |

`build.mjs` puts both into `dist/`, as one folder of modules, where `rife.cpp/player` has become `./player.js`: extension, page and app serve this folder as `engine/`. The kernels are in the modules there and not in files of their own, since a script in the page of others may not be allowed to fetch.

## Build

Node 24.

```
python tools/engine.py get npm source program-linux-x64
cd web && npm ci && npm run build && npm test
../app/tool/build_page.sh                      # the home page of the extension: Flutter, uv
node extension/build.mjs FOLDER MODEL.gguf     # then "Load unpacked" in chrome://extensions. A model: ../engine/program-linux-x64/models
```

`RIFE_CHROME` names the browser for the tests; without `RIFE_CHROME_FLAGS` WebGPU runs on the processor.

`tests/extension.mjs MODEL` uses the extension's popup on pages like those of others and looks at pictures of them. It needs a GPU, ffmpeg (`RIFE_FFMPEG`) and a screen, for which Xvfb will do: `RIFE_CHROME_WINDOW=1`, and with
NVIDIA's driver the flags `--enable-features=Vulkan --use-angle=vulkan --disable-vulkan-surface`. With `RIFE_PLAYERS`, a folder with `npm install video.js@8 hls.js dplayer artplayer artplayer-plugin-danmuku plyr media-chrome`,
also pages with these players.
`node webview/build.mjs FOLDER` writes the scripts for Android's WebView, and `tests/webview.mjs FOLDER MODEL` tries them without a phone: in Chrome, in a world of their own, on pages with the strictest rules (CSP, trusted types), with video from
MediaSource and from another site. The tests `film*` are about `native/`: green lies below the page there, so a picture shows where the hole is. It needs `openssl` and `RIFE_FFMPEG`.
`tests/kit.mjs FOLDER VIDEO` uses RIFE Kit as a web page (the folder that `app/tool/build_web.sh` wrote), or as the home page of the extension (its folder), with mouse and files.
`tests/webkit.mjs FOLDER` tries the same page in Safari on a Mac, with what its compiler says to every kernel. The workflow `webkit`, started by hand, does so on GitHub's machines: run it after a change of the
kernels or of Slang, because Safari refuses WGSL that Chrome takes. What we know of that is in `web/tests/kernels.test.mjs` of rife.cpp.
`tests/phone.mjs FOLDER` uses that page on what looks like a phone, with fingers, without full screen, and with a GPU that has little memory or goes away.

## The extension

One way for all pages, nothing for single sites. The button opens a popup, and its switch chooses the largest video that can be seen, in all frames of the page; from then on the extension follows the page: to another video, source or size, to the next one of a
list that scrolls. If the page shows no video yet, it waits for one.

- **Place.** An element `rife-frames` lies on the video, with its position, size and styles. Behind a positioned `<video>` in the document it is the next thing to be drawn, so controls, subtitles and bullet comments of the page stay above. A
  `<video>` without a position is drawn before all that has one; then the element goes in front of the first positioned thing over the video (`place` in `src/page.ts`).
- **Full screen.** Most players put a container on full screen, and nothing changes. When the `<video>` itself is on full screen, only the browser's top layer is seen: the element becomes a popover and gets into it.
- **The browser's own controls and subtitles** are drawn inside of the video. While the mouse moves over a video with `controls` the lowest 96 pixels stay free; the text of a `<track>` is written again above our picture.
- **Frames of other sites.** `activeTab` opens the page and its frames of the same site. For a video in a frame of another site the popup names the site and asks for it alone (`optional_host_permissions`).
- **While the page is held up** by its own scripts, styles or many moving texts, the browser goes on with the `<video>`, but a canvas of the page would stand still. So the network runs in a worker and draws on the canvas from there (`OffscreenCanvas`). The page hands over every frame of the video, which costs 0.1 ms, and asks
  for no picture itself while a video plays: on a page with much on it every picture that somebody asks for is work. Frames of the time in which the page is held up are lost, because the browser tells of them in the page alone. So the picture runs further behind the film, by what the page has needed in the last 10 s and at most
  250 ms, slowly (1%) and with the sound, and comes back when the page is quiet (`Slack` in the engine's `timing.ts`). Where the sound cannot follow, it stays where it is. When frames run out all the same, the canvas becomes transparent after 64 ms and the original is seen.
- **Without a worker:** an extension may start none on a page whose rules for scripts forbid it, as YouTube, nor where a worker has no WebGPU or no pictures to draw. Then all of it runs in the page. An animation of the canvas's opacity, which does not need the page, takes it away after 64 ms, and every picture of the page begins it anew
  (`away` in its `player.ts`). The monitor says which of the two it is.
- **When the original is shown:** until the first level is compiled, while the video pauses, seeks or waits for data, in picture in picture, below 10 frames per second, when it has as many as the screen, and whenever nothing new was
  drawn for a quarter of a second or four frames.
- **Left alone:** protected videos, videos from another site without CORS, pages without https (no WebGPU there).
- **A start knows the last one:** `play` keeps the times of all levels and the level that was used last (`known`; the extension has them in its storage, by GPU, browser, version and size of the video). Then only that level is compiled before the first new frame and nothing is measured;
  a day later the levels are timed again while the video plays. Chrome keeps the compiled kernels by the site of the page, so on another site they are compiled once more.

**The performance monitor** (`src/monitor.ts`), a switch of the popup, writes on a corner of the video what the player says of itself (`Status` of `rife.cpp/player`), also on full screen: the pictures that were drawn per second, the level, the time of the GPU per new frame, how many pictures were late per second
because the page had no turn or because the GPU was still at work, how far the picture is behind the film, and whether it is drawn in a worker. The text changes once a second in a box of a fixed size that is closed off (`contain: strict`), and the mouse goes through it.

**The panel** (`src/panel.ts`) is what the popup of the button shows: no engine, no Flutter, no model, and opening it starts nothing. Whether new frames are on, and how, is known in the page alone (`content.js`); the panel asks twice a second while it is open, and
all that it does goes to the service worker (`acts` in `background.js`), which also asks the browser for permissions. The preset is the one that RIFE Kit keeps. So popup and home page follow each other, and the last one that was used counts;
the browser closes the popup when somebody clicks in the page. The button of the toolbar has its colours while there are new frames on the page, and is grey otherwise. Texts that RIFE Kit has too, among them the names of presets and levels, are taken from `app/lib/l10n` by `build.mjs`; its own ones are in `src/words.ts`, in English and Chinese.

**Sites on which they start by themselves.** The last switch of the panel asks for the exact host of the page, and for that of a frame with the video if it is another one. `background.js` registers `sites.js` for these addresses, https only, and in such a page `content.js` waits for a video that plays.
Taking a site back, in the panel or in the settings of the home page, ends that and gives the permission back; the present page goes on. New frames that were turned off by hand stay off until the page is loaded again. Nothing starts before RIFE Kit has timed the device.
The exact host and not the whole site, because which part of a name that is needs a list (`github.io`, `co.uk`).

**The home page** is RIFE Kit (`app/lib/start_web.dart`) in the package of the extension; it opens with the page "This device", which has the choice of the preset. "Options" in the button's menu opens it, and the first installation does. It times this GPU at its first start and looks briefly at every later one, as the program does. Smooth, balanced, quality or a level by hand:
the choice and the times lie in `chrome.storage.local` under `rife-kit`, as the JSON that the page of the site keeps in `localStorage`, and `rife.cpp/choice` makes the level for a video of them. The panel writes the same choice. A video that plays and an open home page follow a change at once. A preset gets faster while
the GPU does not keep up; a level by hand stays. Engine and model are in the package once, for both. Of Flutter it has only what Chrome uses, `skwasm` and WebAssembly; of the letters for names of files those for Chinese, which cover 98% of the common Japanese ones and 94% of the traditional ones, and for Korean.
28 MB: model 11, Flutter 11.5 with 5.3 of letters, engine 3.8.

**Sound.** Sound and picture are as far apart as without the extension. The element lets its sound start early by what the sound device takes, and loses that when the sound goes through an `AudioContext`, the only way to delay it. So the sound
waits for the delay of our picture less what the device takes (`getOutputTimestamp`); if the device takes longer, as wireless headphones do, frames are kept and the picture waits. Changes are followed at 1% (sound) and 2% (picture). Chrome
does not give an element its own output back: after switching off, the sound stays late by what the device takes until the page is loaded again; the popup then says so. If the page uses the sound itself, or nobody has clicked in it yet, the sound is not touched.

## Traps

- WebAssembly in a page of an extension needs `'wasm-unsafe-eval'` in the manifest, and the Cache API takes no `chrome-extension:` address: a model in the package is read from there each time.
- An extension may ask for a site only at the very beginning of a click: after an `await` the click no longer counts.
- Chrome without a window shows no WebGPU canvas on Linux and reads none back.
