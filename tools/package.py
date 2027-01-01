"""Puts the packages of a release together, in steps, so that our program can be signed between them.

  python tools/package.py tag                               the tag of the release, by the version in app/pubspec.yaml
  python tools/package.py assets <folder>                   downloads the demo, and VapourSynth and Python, which RIFE Kit puts into PotPlayer
  python tools/package.py build <parts> <assets> <work>     the folder of every package
  python tools/package.py take <work> <unsigned>            a copy of our program for Windows, which may be signed
  python tools/package.py put <signed> <work>               puts it back, signed
  python tools/package.py pack <parts> <work> <output>      the archives

<parts> has what the jobs of .github/workflows/app.yml and kit.yml made: the packed panel, mpv-windows-x64 with what build_windows.sh of our mpv makes, and extension, the folder of web/extension/build.mjs.
The engine is that of tools/engine.py. Prints a table of the packages with their sizes."""

import hashlib
import io
import json
import re
import shutil
import sys
import tarfile
import urllib.request
import zipfile
from pathlib import Path

import engine
import player

ROOT = Path(__file__).resolve().parents[1]
ENGINE = ROOT / 'engine'
SYSTEMS = 'windows-x64', 'linux-x64'
REPOSITORY = 'https://github.com/playeriv65/rife-kit'
PROGRAM = 'RIFE-Kit.exe'
MODEL = 'rife-4.25-lite-enhanced.gguf'
# Address and SHA-256
DEMO = (
    'https://github.com/playeriv65/rife.cpp/releases/download/models-20261226/tears-of-steel.mp4',
    'daa30fba4399e71b007fb34c183b7f469399f8eb8d3b793d0785ba8781a131c2',
)

# What PotPlayer needs to run a script: address, SHA-256, and its files with their places in the folder of the player. R72 is the last
# VapourSynth whose VSScript.dll also has the interface from before R55; PotPlayer 25.05.14 was tried with it, and does not say which of them it asks for
RUNTIME = {
    'https://github.com/vapoursynth/vapoursynth/releases/download/R72/VapourSynth64-Portable-R72.zip': (
        'a521a4201fc6ba453df02fc7a2995bcda21c0b3a190d457a3890c373c57bbd5d',
        {
            'VSScript.dll': 'VSScript.dll',
            'portable.vs': 'portable.vs',
            'msvcp140.dll': 'msvcp140.dll',
            'vs-coreplugins/AvsCompat.dll': 'vs-coreplugins/AvsCompat.dll',
        },
    ),
    'https://www.python.org/ftp/python/3.12.10/python-3.12.10-embed-amd64.zip': (
        '4acbed6dd1c744b0376e3b1cf57ce906f9dc9e95e68824584c8099a63025a3c3',
        {
            **{
                name: name
                for name in (
                    'python.exe',
                    'python3.dll',
                    'python312.dll',
                    'python312.zip',
                    'python312._pth',
                    'vcruntime140.dll',
                    'vcruntime140_1.dll',
                    '_ctypes.pyd',
                    'libffi-8.dll',
                )
            },
            'LICENSE.txt': 'rife-kit/licenses/python.txt',
        },
    ),
}
# In the first of them
WHEEL = (
    'wheel/vapoursynth-72-cp312-abi3-win_amd64.whl',
    {
        'vapoursynth.pyd': 'Lib/site-packages/vapoursynth.pyd',
        'vapoursynth-72.data/data/Lib/site-packages/vapoursynth.dll': 'Lib/site-packages/vapoursynth.dll',
        'vapoursynth-72.dist-info/licenses/COPYING.LESSER': 'rife-kit/licenses/vapoursynth.txt',
    },
)


def version():
    return re.search(r'^version: *([\d.]+)', (ROOT / 'app/pubspec.yaml').read_text(encoding='utf-8'), re.M)[1]


def tag():
    return 'v' + version()


def checksum(data):
    return hashlib.sha256(data).hexdigest()


def assets(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for address, expected in [DEMO, *((address, of) for address, (of, _) in RUNTIME.items())]:
        with urllib.request.urlopen(address) as r:
            data = r.read()
        if (found := checksum(data)) != expected:
            raise SystemExit(f'{address} is another file: {found}')
        (folder / address.rsplit('/', 1)[1]).write_bytes(data)


def add_runtime(players, assets):
    """VapourSynth and Python, laid out as they go into the folder of PotPlayer"""

    def put(packed, places):
        for name, place in places.items():
            to = players / 'potplayer' / place
            to.parent.mkdir(parents=True, exist_ok=True)
            to.write_bytes(packed.read(name))

    for address, (expected, places) in RUNTIME.items():
        data = (assets / address.rsplit('/', 1)[1]).read_bytes()
        if (found := checksum(data)) != expected:
            raise SystemExit(f'{address} is another file: {found}')
        with zipfile.ZipFile(io.BytesIO(data)) as packed:
            put(packed, places)
            if WHEEL[0] in packed.namelist():
                with zipfile.ZipFile(io.BytesIO(packed.read(WHEEL[0]))) as wheel:
                    put(wheel, WHEEL[1])
    # Where Python looks for modules, as VapourSynth's own script for portable folders has it
    with (players / 'potplayer/python312._pth').open('a', encoding='utf-8', newline='') as f:
        f.write('Lib\\site-packages\r\n')


def archive(folder, name, out):
    """An archive with the folder in it; those for Linux keep which files are programs"""
    name += '.zip' if 'linux' not in name else '.tar.gz'
    if name.endswith('.zip'):
        with zipfile.ZipFile(out / name, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            for p in sorted(folder.rglob('*')):
                z.write(p, p.relative_to(folder.parent))
    else:
        with tarfile.open(out / name, 'w:gz') as t:
            # Not of the user who packed it, whom the reader's computer does not know
            t.add(folder, folder.name, filter=lambda f: f.replace(uid=0, gid=0, uname='root', gname='root', deep=False))
    print(f'| {name} | {(out / name).stat().st_size / 1e6:.1f} |')


def add_demo(program, assets):
    address, expected = DEMO
    name = address.rsplit('/', 1)[1]
    clip = (assets / name).read_bytes()
    if (found := checksum(clip)) != expected:
        raise SystemExit(f'{name} is another file: {found}')
    (program / 'demo').mkdir()
    (program / 'demo' / name).write_bytes(clip)
    (program / 'demo/LICENSE.txt').write_text(player.DEMO, encoding='utf-8', newline='\r\n')


def add_paper(path, to):
    """A text of the repository: its links lead to the same version there"""
    base = f'{REPOSITORY}/blob/{tag()}/'

    def there(link):
        place = (path.parent / link[2].split('#')[0]).resolve().relative_to(ROOT).as_posix()
        anchor = link[2][link[2].index('#') :] if '#' in link[2] else ''
        return (
            link[1]
            + (base.replace('/blob/', '/raw/') if place.endswith(('.svg', '.jpg')) else base)
            + place
            + anchor
            + link[3]
        )

    text = path.read_text(encoding='utf-8')
    for kind in (r'(\]\()(?!https?://|#)([^)\s]+)(\))', r'((?:src|srcset|href)=")(?!https?://|#)([^"]+)(")'):
        text = re.sub(kind, there, text)
    to.write_text(text, encoding='utf-8', newline='\n')


def kit(system, parts, assets, work):
    whole = work / f'RIFE-Kit-{version()}-{system}'
    # The jobs hand their archives over as they are; a zip arrives unpacked in a folder of its name
    panel = next(p for p in parts.rglob(f'RIFE-Kit-*-{system}.*') if p.is_file() or not list(p.glob(p.name)))
    if panel.is_file():
        shutil.unpack_archive(panel, work / 'panel')
    else:
        shutil.copytree(panel, work / 'panel')
    inside = work / 'panel' / whole.name  # packed with or without its folder
    shutil.move(inside if inside.is_dir() else work / 'panel', whole)
    shutil.rmtree(work / 'panel', ignore_errors=True)
    # One program to start; what it starts itself is in the folders `tools` and `player`
    program, ours = ENGINE / f'program-{system}', whole / 'tools'
    ours.mkdir(exist_ok=True)

    def release_of(folder):
        return json.loads((folder / 'files.json').read_text(encoding='utf-8'))['version']

    release = release_of(program)
    engine.check_version(release)

    def matching(folder):
        if release_of(folder) != release:
            raise SystemExit(f'{folder.name} does not match {program.name} {release}')
        return folder

    shutil.copy(program / ('rife.exe' if system == 'windows-x64' else 'rife'), ours)
    cuda = ENGINE / f'cuda-{system}'
    if cuda.exists():
        matching(cuda)
        if system == 'windows-x64':
            # Each engine loads CUDA beside itself: rife.exe in tools, rife.dll in player.
            shutil.copy(cuda / 'rife-cuda.dll', ours)
            shutil.copy(cuda / 'rife-cuda.dll', whole / 'player/rife-cuda.dll')
        else:
            shutil.copy(cuda / 'librife-cuda.so', ours)
    # By which the app knows whether an engine is newer (app/lib/src/desktop/engine_folder.dart)
    (ours / 'version').write_text(release + '\n', encoding='utf-8', newline='\n')
    (ours / 'models').mkdir()
    shutil.copy(program / 'models' / MODEL, ours / 'models')
    for paper in ('README.md', 'README.zh.md'):
        add_paper(ROOT / paper, whole / paper)
    for paper in ('LICENSE', 'NOTICE'):
        shutil.copy(ROOT / paper, whole)
        shutil.copy(program / paper, whole / f'{paper}-rife.cpp')
    add_demo(whole, assets)
    if system == 'windows-x64':
        # What `rife player.setup` puts into the players of others
        players = whole / 'tools/players'
        players.mkdir()
        plugin = matching(ENGINE / 'mpv-windows-x64')
        library = matching(ENGINE / 'library-windows-x64')
        for name in ('rifecpp.dll', 'mpv-lazy/MEMC_RIFE_VK.vpy', 'mpv-lazy/rife.lua'):
            shutil.copy(plugin / name, players)
        add_runtime(players, assets)
        player.add(whole, parts / 'mpv-windows-x64', library / 'bin/rife.dll', version())
        # What RIFE Kit puts into the browsers of others, which takes the model from `tools` (app/lib/src/desktop/desktop_browsers.dart)
        shutil.copytree(parts / 'extension', whole / 'extension', ignore=shutil.ignore_patterns('*.gguf'))
        (whole / 'user').mkdir()  # app/lib/src/desktop/folders.dart: all that is written stays in there
        whole.rename(whole.with_name(f'{whole.name}-portable'))


def build(parts, assets, work):
    work.mkdir(parents=True)
    for system in SYSTEMS:
        kit(system, parts, assets, work)


def ours(work):
    """SignPath signs nothing else here: the programs of the engine are signed in its release, those of others by their makers"""
    (program,) = work.rglob(PROGRAM)
    return program


def take(work, unsigned):
    unsigned.mkdir(parents=True)
    shutil.copy(ours(work), unsigned)


def put(signed, work):
    shutil.copy(signed / PROGRAM, ours(work))


def pack(parts, work, out):
    out.mkdir(parents=True, exist_ok=True)
    print('| package | MB |\n|---|---:|')
    for folder in sorted(work.iterdir()):
        archive(folder, folder.name, out)
    # Of the mpv.exe in it, whose license asks for them
    sources = out / f'RIFE-Kit-{version()}-mpv-sources.tar.xz'
    shutil.copy(parts / 'mpv-windows-x64/mpv-sources.tar.xz', sources)
    print(f'| {sources.name} | {sources.stat().st_size / 1e6:.1f} |')


if __name__ == '__main__':
    step, *folders = sys.argv[1:]
    if step == 'tag':
        print(tag())
    else:
        {'assets': assets, 'build': build, 'take': take, 'put': put, 'pack': pack}[step](*map(Path, folders))
