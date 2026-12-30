# RIFE Kit

The application around [rife.cpp](https://github.com/playeriv65/rife.cpp): new frames for videos while they play or into files, on Windows, Linux, Android, macOS and in browsers. It is a window for the engine and has no knowledge of networks, codecs or GPUs.

| folder | |
|---|---|
| `app` | the app, Flutter, one for all systems; read `app/AGENTS.md` before a change there |
| `web` | the browser extension and the scripts for Android's browser, on the engine's package for npm (`web/README.md`) |
| `server` | `reports.py` receives the reports that people send: one file of Python's own library, with its units for systemd (docs/release.md) |
| `tools` | `engine.py` fetches the engine, `package.py` and `player.py` put the packages together, `ci.sh` has the checks |
| `docs` | why it is made as it is (`plan.md`), one file per system, releases, privacy |

- **The engine comes from its releases**, named in `engine.json` with their hashes, and lies unpacked in `engine/`. No copy of its code comes in here, and nothing reads files of it that are not in its packages or in its source as released. For work on both: `python tools/engine.py use <checkout>` (docs/release.md).
- What the command line can do is an action of `rife` and belongs into rife.cpp; what a person sees belongs here. A wrong picture, a slow level or a missing format is a fault of the engine.
- No option that nobody asked for, no code from GPL or AGPL projects; MIT, BSD and Apache with their notice in `NOTICE`.

## Build and test

```
python tools/engine.py get
tools/ci.sh lint | test | web | panel | page      # RIFE Kit alone, with a stand-in for the engine where one is needed
```

GitHub runs `check` for main and pull requests; `app` (Windows, Linux, our mpv and ffmpeg) and `macos` on main when something in them changed; `kit`, the release, and `webkit`, Safari, by hand. None computes the network on a GPU.

- What deserves a test: what a person relies on, and what lost data, crashed or stopped playback. Before writing one, name the fault that no other test finds. Not: texts, colours, sizes, positions, the stand-ins themselves. No test waits: the clock is passed in.
- Texts are short sentences in plain words, in Chinese and English (`app/lib/l10n`). `README.md` and `README.zh.md` say the same.
- Numbers in texts come from `docs/numbers.md` here or in rife.cpp.
- This repository is public: nothing about servers, accounts, paths or other people. The subject of a commit has at most 50 letters.
