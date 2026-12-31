# Code signing policy

The programs for Windows are not signed yet. SignPath Foundation signs open source programs that are released already; we apply after the first releases. From then on:

> Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by [SignPath Foundation](https://signpath.org)

The publisher that Windows shows is then SignPath Foundation.

## Roles

- Committers and reviewers: [playeriv65](https://github.com/playeriv65)
- Approvers: [playeriv65](https://github.com/playeriv65)

Changes by others come as pull requests and are reviewed by a committer. An approver confirms every single signature by hand. All of them use two-factor authentication on GitHub and SignPath.

## What is signed

`RIFE-Kit.exe` and the installer: files built from the source of this repository, by the [workflow](../.github/workflows/kit.yml) on GitHub's own machines, with the product name RIFE Kit and its version. `rife.exe`, `rifecpp.dll` and `rife.dll` in the packages come signed from the releases of
[rife.cpp](https://github.com/playeriv65/rife.cpp/blob/main/docs/code_signing.md). Programs of others in the packages, such as mpv and FFmpeg, keep the signature that their makers gave them, or none: [list with licenses and sources](windows.md#programs-of-others-in-the-packages).

## Privacy

RIFE Kit works on your computer: videos, pictures and sound never leave it. It sends something about you or your computer only after you have said yes, and each yes can be taken back in the settings. The installer shows this policy and asks the same two questions; nothing is ticked.

- **Speed test results**, after a yes to "Send speed test results": what each whole test found, and what the short look at a start found if it differs clearly from what was sent last. That is the names of the GPU, its driver, the system
  and the browser (with the model of a phone, where the browser tells it), the versions of RIFE Kit, engine and network, the times of the levels, also those with the engine or driver before, the speed of memory and arithmetic, the features of the GPU, and whether the computer was busy.
  No log, no names of files, no addresses, no number for you or the device. The tests themselves run without a question and stay on the computer.
- **Error reports**, after a yes to "Send error reports": when something fails or the program did not end properly, at most three a day and the same error once a day. A report contains the code of the error, the log (what the program, the engine, mpv and the tools did, with errors and times; at most 0.5 MB), the GPU with its driver and
  features, in a browser what that says of itself, its GPU and the memory in use, the last speed test, the settings of the player, the language, and the versions of RIFE Kit and of the system. Names of files, paths, links, titles and the name of the user are taken out before; pictures and sound are never in it, nor the sites of web pages.
- **A report that you send yourself** with "Send report" and then "Send" shows all of it before and also has what you write into it. One from the browser extension has, for the last pages with new frames, the name of the site, the size and rate of the film and how the new frames came; not the address of the page, not its title. Until
  you send one this stays in the browser, which forgets it when it is closed.
- "See what is sent", beside the questions and in the settings, shows results and reports as they would be now.
- Reports and results go to the server of the developer in Japan, over https, and nowhere else. No address of the sender is kept with them; when one cannot be delivered, the error log of the web server has the address. Only the developer reads them, and they are deleted after 180 days. To have a report deleted earlier, open an
  [issue](https://github.com/playeriv65/rife-kit/issues) with its number.

RIFE Kit also fetches files, and sends nothing about you with that; the server sees your network address, as with every download:

- On Windows and Linux it looks once a day for a newer engine in a signed list, on the site of rife.cpp and on GitHub, downloads it and compares it with the present one while the computer is idle. "Update the engine automatically" in the settings turns that off.
- Models, when you ask for them.
- A link that you open is fetched by mpv from the address in it. For a page of a video site mpv starts [yt-dlp](https://github.com/yt-dlp/yt-dlp), if you have installed it, and that contacts the site; the site then
  sees your address, as with a browser, and its own privacy policy applies.

## System changes

The portable folder changes nothing. The installer writes to the present user's folders and registry only, asks before it adds a desktop icon, an entry under "Open with" or the PATH, and the uninstaller takes
all of it back.

Something signed that should not be: support@signpath.io, or an [issue](https://github.com/playeriv65/rife-kit/issues).
