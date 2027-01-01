"""The engine, rife.cpp, as its release has it. engine.json names its tag and the SHA-256 of every package; they lie unpacked in engine/, which git does not hold.

  python tools/engine.py get [<package>...] [--from <folder>]   downloads and checks packages, all without a name. --from: takes the files from there, checked all the same
  python tools/engine.py use <checkout> [<build folder>]        an engine of one's own in their place: the source, what cmake has built there for this computer, and web/package
  python tools/engine.py use <archive>                          one package of one's own, such as that of android/program.sh there
  python tools/engine.py pin <tag> [--from <folder>]            writes engine.json anew for another release, v<version> or a prerelease

After `use`, `get` brings the released ones back."""

import argparse
import hashlib
import json
import platform
import re
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENGINE, PINNED = ROOT / 'engine', ROOT / 'engine.json'
REPOSITORY = 'https://github.com/playeriv65/rife.cpp'
# What RIFE Kit needs, and what its archive is called behind rife.cpp-<version>-
PACKAGES = {
    'program-windows-x64': 'program-windows-x64.zip',
    'cuda-windows-x64': 'cuda-windows-x64.zip',
    'library-windows-x64': 'library-windows-x64.zip',
    'mpv-windows-x64': 'mpv-windows-x64.zip',
    'program-linux-x64': 'program-linux-x64.tar.gz',
    'cuda-linux-x64': 'cuda-linux-x64.tar.gz',
    'program-android-arm64': 'program-android-arm64.tar.gz',
    'npm': 'npm.tgz',
    'source': 'source.tar.gz',  # as GitHub packs the tag: our mpv, the scripts for players, the catalog of models, and the engine for systems without a package
}


def check_version(version):
    if tuple(map(int, version.split('.'))) < (0, 2, 4):
        raise SystemExit(f'rife.cpp {version} uses old level names. RIFE Kit needs 0.2.4 or later.')


def pinned():
    return json.loads(PINNED.read_text(encoding='utf-8'))


def read(address):
    with urllib.request.urlopen(address) as answer:
        return answer.read()


def address(tag, name, file):
    return (
        f'{REPOSITORY}/archive/refs/tags/{tag}.tar.gz'
        if name == 'source'
        else f'{REPOSITORY}/releases/download/{tag}/{file}'
    )


def clear(name):
    folder = ENGINE / name
    folder.unlink() if folder.is_symlink() else shutil.rmtree(folder, ignore_errors=True)
    (ENGINE / f'{name}.sha256').unlink(missing_ok=True)
    return folder


def unpack(name, archive, of):
    """The content of the one folder in it. of: its SHA-256, or `own`"""
    folder = clear(name)
    ENGINE.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ENGINE) as work:
        if zipfile.is_zipfile(archive):
            with zipfile.ZipFile(archive) as z:
                z.extractall(work)
        else:
            with tarfile.open(archive) as t:
                t.extractall(work, filter='data')
        (inside,) = Path(work).iterdir()
        inside.rename(folder)
    (ENGINE / f'{name}.sha256').write_text(of + '\n')


def get(names, source):
    now = pinned()
    check_version(now['version'])
    for name in names or now['packages']:
        if name not in now['packages']:
            raise SystemExit(f'engine.json has no {name}, only {", ".join(now["packages"])}')
        file, wanted = now['packages'][name]['file'], now['packages'][name]['sha256']
        stamp = ENGINE / f'{name}.sha256'
        if stamp.exists() and stamp.read_text().strip() == wanted:
            continue
        data = (source / file).read_bytes() if source else read(address(now['tag'], name, file))
        if (found := hashlib.sha256(data).hexdigest()) != wanted:
            raise SystemExit(f'{file} is not the one of engine.json: {found}')
        with tempfile.NamedTemporaryFile(delete=False) as f:
            f.write(data)
        unpack(name, f.name, wanted)
        Path(f.name).unlink()
        print(f'{name} {now["version"]}')


def use(place, build):
    if place.is_file():
        name = next((n for n, end in PACKAGES.items() if place.name.endswith('-' + end)), None)
        if not name:
            raise SystemExit(f'{place.name} is no package that RIFE Kit uses')
        if release := re.match(r'rife\.cpp-(\d+\.\d+\.\d+)-', place.name):
            check_version(release[1])
        unpack(name, place, 'own')
        return print(f'{name}: {place}')
    if not (place / 'include/rife.h').exists():
        raise SystemExit(f'{place} is no checkout of rife.cpp')
    ENGINE.mkdir(exist_ok=True)

    def link(name, folder):
        clear(name).symlink_to(folder, target_is_directory=True)
        print(f'{name}: {folder}')

    link('source', place)
    if (place / 'web/package').exists():
        link('npm', place / 'web/package')
    if (build / 'CMakeCache.txt').exists():
        system = (
            f'{platform.system().lower()}-{"arm64" if platform.machine().lower() in ("arm64", "aarch64") else "x64"}'
        )
        for name, component in (('program', 'program'), ('library', 'library'), ('mpv', 'plugin')):
            folder = clear(f'{name}-{system}')
            subprocess.run(
                ['cmake', '--install', build, '--config', 'Release', '--component', component, '--prefix', folder],
                check=True,
                stdout=subprocess.DEVNULL,
            )
            if component == 'program' and (models := sorted(place.glob('models/rife-4.25-lite-enhanced-*.gguf'))):
                (folder / 'models').mkdir(parents=True)
                shutil.copy(models[-1], folder / 'models/rife-4.25-lite-enhanced.gguf')
            if folder.exists():  # not every part has to be built
                print(f'{folder.name}: {build}')


def pin(tag, source):
    # The files carry the version of include/rife.h, which a prerelease has in common with the release before it
    if source:
        files = [file.name for file in source.iterdir()]
    else:
        sums = dict(
            reversed(line.split(maxsplit=1)) for line in read(address(tag, '', 'sha256sum.txt')).decode().splitlines()
        )
        files = list(sums)
    versions = {found[1] for file in files if (found := re.fullmatch(r'rife\.cpp-(\d+\.\d+\.\d+)-npm\.tgz', file))}
    if len(versions) != 1:
        raise SystemExit(f'{tag} has no package for npm, or several')
    (version,) = versions
    check_version(version)
    packages = {}
    for name, end in PACKAGES.items():
        file = f'rife.cpp-{version}-{end}'
        if source:
            found = hashlib.sha256((source / file).read_bytes()).hexdigest()
        elif name == 'source':
            found = hashlib.sha256(read(address(tag, name, file))).hexdigest()
        elif file in sums:
            found = sums[file]
        else:
            raise SystemExit(f'{tag} has no {file}')
        packages[name] = {'file': file, 'sha256': found}
    text = json.dumps(
        {'tag': tag, 'version': version, 'release': f'{REPOSITORY}/releases/tag/{tag}', 'packages': packages}, indent=2
    )
    PINNED.write_text(text + '\n', encoding='utf-8', newline='\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    steps = parser.add_subparsers(dest='step', required=True)
    step = steps.add_parser('get')
    step.add_argument('packages', nargs='*')
    step.add_argument('--from', dest='source', type=Path)
    step = steps.add_parser('use')
    step.add_argument('place', type=lambda p: Path(p).resolve())
    step.add_argument('build', nargs='?', type=lambda p: Path(p).resolve())
    step = steps.add_parser('pin')
    step.add_argument('tag')
    step.add_argument('--from', dest='source', type=Path)
    given = parser.parse_args()
    if given.step == 'get':
        get(given.packages, given.source)
    elif given.step == 'use':
        use(given.place, given.build or given.place / 'build')
    else:
        pin(given.tag, given.source)
