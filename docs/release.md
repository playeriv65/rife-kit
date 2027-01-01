# How to release RIFE Kit

What **you**, the owner, have to do by hand is marked. Everything else is done by the workflow `kit`, which only makes a draft: nothing is public until **you** press "Publish".

# The engine

RIFE Kit has no code of the engine. `engine.json` names a release of [rife.cpp](https://github.com/playeriv65/rife.cpp) and the SHA-256 of every package that is used; `python tools/engine.py get` downloads them into `engine/`, which git does not hold.

- A newer engine: `python tools/engine.py pin <tag>` (`v<version>`), the tests, a commit of `engine.json`. Read its notes first: the actions of `rife` ([cli.md](https://github.com/playeriv65/rife.cpp/blob/main/docs/cli.md)) and the entries of the package for npm are what we build on. The stand-in of the tests, `app/test/support/fake_rife.dart`, follows the actions.
- Use rife.cpp 0.2.4 or later. On Windows and Linux x64 the program supplies the model. A full `get` includes the matching `cuda-<system>` archive. For a build without CUDA start with an empty `engine/` and name the packages to get, omitting CUDA. The signed update carries its own files and uses the model from the original installation.
- Installed programs take a newer engine by themselves, see "Updates of the engine".
- An engine of one's own beside it, for work on both: `python tools/engine.py use ../rife.cpp`. It takes the source, what `cmake --build build` made there for this computer, and `web/package` (`npm run build && npm run package` in its `web`). For the app on Android: `android/program.sh .` there, and `use` with the
  archive that it writes. After a change there: the same command again. `get` brings the released engine back. GitHub always builds with `engine.json`, so nothing else gets into a release.

# A release

Tag `v<version>`, from `app/pubspec.yaml` and `app/lib/src/ui/about.dart`; workflow `kit`; notes `docs/release_notes.md`. `tests/test_package.py` checks that the notes link to exactly the files that are made.

1. The notes: "What changed" and "变化" for people who use it, and what was tested on which computer. The site shows these parts.
2. `tools/ci.sh` with all parts, and on a computer with a GPU what GitHub cannot do: `web/tests/extension.mjs`, `phone.mjs`, `kit.mjs` and `webview.mjs` ([web/README.md](../web/README.md)), and the packages as a person uses them: `app/window_test/test_package.py` without `--no-gpu`.
3. Try the packages on a real computer: graphics card, high DPI, HDR, dropping a file. Every app is used by hand before others get it.
4. The page for the site: `app/tool/build_web.sh <releases> <folder>` and `app/tool/pack_web.sh <folder> .`; the workflow does it.
5. `gh workflow run kit -f draft=true`. Every run with `draft` replaces the draft; a version that is published is never changed.
6. The APK is made on a computer of one's own ([android.md](android.md)): put it, with `RIFE-Kit-<version>-mpv-sources-android.tar.xz`, into the draft as `RIFE-Kit-<version>-android-arm64.apk`, both with their lines in `sha256sum.txt`.
7. **you**: read the draft and publish it. Then the workflow `site` of rife.cpp, which takes page, packages and notes from here.

After a change of the engine's kernels: the workflow `webkit`, because Safari refuses WGSL that Chrome takes.

# Updates of the engine

RIFE Kit for Windows and Linux looks once a day in the signed list of rife.cpp, on the site and on GitHub, for an engine with the same first two numbers (`app/lib/src/desktop/newer_engines.dart`), and tries it beside its own while the computer is idle (`app/lib/src/state/engine_updates.dart`): its speed and pictures as a program, then a few new frames where films play, in our mpv and on Windows as the plugin of another player (`app/lib/src/desktop/playback_trial.dart`). How an engine gets into the list, and how **you** make the key:
[release.md of rife.cpp](https://github.com/playeriv65/rife.cpp/blob/main/docs/release.md#updates-of-rife-kit).

The signed list must use `schema: 2` for levels named by block count. Set this in the engine's `tools/engines.py` **before** listing 0.2.4. Older Kits accept only schema 1 and would otherwise take 0.2.4 because the first two version numbers match. This Kit accepts only schema 2 and keeps updates in `engine2-<version>` so that an older Kit sharing the cache cannot start one.

The public key, 32 bytes in base64, is the variable `RIFE_ENGINE_KEY` of this repository; the builds take it as they take `RIFE_REPORTS_ADDRESS`. A build without it, such as one of your own, looks for nothing and has no switch. The private key is the secret `ENGINES_KEY` of the environment `engines` of rife.cpp, and there is no copy elsewhere. If it is lost: a new pair of keys, and a new RIFE Kit with the new public key; programs that are out know only theirs and stop updating.

Downloads and reports go over the proxy of the environment, else on Windows over the one that is set there, also by a script (`app/lib/src/desktop/system_proxy.dart`). SOCKS and proxies that want a Windows login are not supported.

To try it: a key of your own, `--dart-define=ENGINE_KEY=<public key> --dart-define=ENGINE_LISTS=http://127.0.0.1:<port>/files/engines.json`, a file `tools/version` with a smaller number, and a list made by `tools/engines.py` there with the private key in `ENGINES_KEY`.

# Signing

At SignPath, together with rife.cpp ([its release.md](https://github.com/playeriv65/rife.cpp/blob/main/docs/release.md)): **you** make a project `rife-kit` with this repository, linked to the trusted build system GitHub.com, the artifact configurations `kit` and `installer` from the folder `.signpath`, a signing policy `release-signing` with you as approver, and on
GitHub the secret `SIGNPATH_API_TOKEN` and the variable `SIGNPATH_ORGANIZATION_ID`. The workflow asks twice, for the program and then for the installer made from it; **you** confirm in SignPath within three hours. A question to put to them: the Visual C++ runtime in the packages ([windows.md](windows.md)).
The configurations follow SignPath's documentation and could not be tried without an account. Then change the first paragraph of [code_signing.md](code_signing.md).

# Reports

"Send report" in RIFE Kit sends to `server/reports.py`: one file for Python 3.11 or later without packages, behind the web server of the site. What is in a report and what people are told about it: [code_signing.md](code_signing.md#privacy).
A program that is built without an address has no button, so nothing is offered before the server answers.

## On the server (**you**, once)

1. A user without a password, a shell or rights, and the three files:

   ```
   sudo useradd --system --shell /usr/sbin/nologin rifereports
   sudo install -D -m 644 server/reports.py /opt/rife-reports/reports.py
   sudo install -m 644 server/rife-reports.service server/rife-reports.socket /etc/systemd/system/
   sudo systemctl daemon-reload && sudo systemctl enable --now rife-reports.socket rife-reports.service
   ```

   A web server in a container does not see this address of the computer. Give both a file in a folder that the container has, not one that is served, and `reverse_proxy unix//<the same file in the container>` in the Caddyfile:

   ```
   # sudo systemctl edit rife-reports.socket
   [Socket]
   ListenStream=
   ListenStream=<folder>/socket
   SocketMode=0600
   ```
2. Take the comment signs from the part `/report` of [site/Caddyfile](https://github.com/playeriv65/rife.cpp/blob/main/site/Caddyfile) (or `site/nginx.conf`) of rife.cpp and reload the web server. It must not write addresses down: Caddy keeps no log of requests unless told to.
3. Try it. The answer has a number, and `show` has the report:

   ```
   echo '{"format":1,"log":"a try"}' | gzip | curl --data-binary @- https://rifecpp.playeriv65.com/report
   ```
4. On GitHub (Settings, Secrets and variables, Actions, Variables) `RIFE_REPORTS_ADDRESS` with `https://rifecpp.playeriv65.com/report`. The next packages of the Kit and the next site have the button. `app/tool/build_android.sh` and
   `tools/ci.sh panel` take the same name from the environment, and the extension needs it for `app/tool/build_page.sh` and for `web/extension/build.mjs`.

A new `reports.py`: copy it again, `sudo systemctl restart rife-reports`, **before** a RIFE Kit goes out that sends something new: it refuses speeds with a field that it does not know. The reports are in `/var/lib/rife-reports`; leave the folder out of backups that are kept for longer than 180 days.

## Reading them

`alias reports='sudo -u rifereports python3 -I /opt/rife-reports/reports.py'` on the server (`env TZ=<zone>` before `python3` for times of another place); from elsewhere the same behind `ssh`.

| | |
|---|---|
| `reports list 50` | the newest 50, else 20: number, time, computer with browser, GPU, program, where it was sent, what the person wrote, the first error, milliseconds of every level that was timed; "by itself" where nobody pressed the button |
| `reports speeds 50` | what speed tests found, apart from the reports, a line for each: time, GPU, driver, computer with browser, version, milliseconds of every level, those before an update of engine or driver, a whole test or a brief look, whether the computer was quiet |
| `reports show K7Q2MX` | all of it; `reports show K7Q2MX log` the log alone |
| `reports table` | a line for every GPU with its driver: milliseconds per new frame at every level, 1080p and 4K, and whether the picture is right |
| `reports delete K7Q2MX` | when somebody asks for it |

It takes any number of reports, 512 KB each, and deletes what is older than 180 days: the numbers are at the top of the file.
