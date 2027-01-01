"""tools/package.py: what the packages hold, and that the notes name files that exist; tools/engine.py: that nothing but the named files gets in."""

import hashlib
import io
import json
import re
import sys
import tarfile
import zipfile
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.append(str(ROOT / 'tools'))

import engine  # noqa: E402
import package  # noqa: E402

KIT = package.version()
SYSTEMS = {'windows-x64': 'zip', 'linux-x64': 'tar.gz'}
PAPERS = 'README.md', 'README.zh.md', 'LICENSE', 'NOTICE', 'files.json'
MODEL = 'models/rife-4.25-lite-enhanced.gguf'
RELEASE = {  # what the archives of rife.cpp have
    'program-windows-x64': ('rife.exe', 'cli.md', MODEL, *PAPERS),
    'library-windows-x64': ('bin/rife.dll', *PAPERS),
    'mpv-windows-x64': (
        'rifecpp.dll',
        'vapoursynth.md',
        'mpv-lazy/MEMC_RIFE_VK.vpy',
        'mpv-lazy/rife.lua',
        MODEL,
        *PAPERS,
    ),
    'program-linux-x64': ('rife', 'cli.md', MODEL, *PAPERS),
    'cuda-linux-x64': ('librife-cuda.so', 'files.json'),
    'cuda-windows-x64': ('rife-cuda.dll', 'files.json'),
}


def write(path, text=None):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text or path.name)


@pytest.fixture
def inputs(tmp_path, monkeypatch):
    """The packages out of what the jobs before hand over, with files that are only their names"""
    parts, assets = tmp_path / 'parts', tmp_path / 'assets'
    monkeypatch.setattr(package, 'ENGINE', tmp_path / 'engine')
    monkeypatch.setattr(package.player, 'RECIPE', tmp_path / 'engine/source/players/mpv')
    write(tmp_path / 'engine/source/players/mpv/sources.txt', 'mpv  v0.42.0  LGPL  https://mpv.io\n')
    for name, files in RELEASE.items():
        for file in files:
            write(tmp_path / 'engine' / name / file, '{"version": "9.8.7"}' if file == 'files.json' else None)
    for system, end in SYSTEMS.items():
        panel = parts / f'RIFE-Kit-{KIT}-{system}.{end}'  # a folder: the jobs' archives arrive unpacked
        write(panel / ('RIFE-Kit.exe' if 'windows' in system else 'RIFE-Kit'))
        write(panel / 'player/settings/rife.vpy')
    for name in ('mpv.exe', 'mpv-sources.tar.xz', 'licenses/mpv.txt'):
        write(parts / 'mpv-windows-x64' / name)
    for name in ('manifest.json', 'files/models.json', 'files/model.gguf'):
        write(parts / 'extension' / name)
    demo = assets / package.DEMO[0].rsplit('/', 1)[1]
    write(demo)
    monkeypatch.setattr(package, 'DEMO', (package.DEMO[0], package.checksum(demo.read_bytes())))

    wheel = io.BytesIO()
    with zipfile.ZipFile(wheel, 'w') as z:
        for name in package.WHEEL[1]:
            z.writestr(name, name)
    small = {}
    for address, (_, places) in package.RUNTIME.items():
        file = assets / address.rsplit('/', 1)[1]
        with zipfile.ZipFile(file, 'w') as z:
            for name in places:
                z.writestr(name, name)
            if 'vapoursynth' in address:
                z.writestr(package.WHEEL[0], wheel.getvalue())
        small[address] = package.checksum(file.read_bytes()), places
    monkeypatch.setattr(package, 'RUNTIME', small)

    return parts, assets


@pytest.fixture
def made(tmp_path, inputs):
    parts, assets = inputs
    work, out = tmp_path / 'work', tmp_path / 'out'
    package.build(parts, assets, work)
    package.take(work, tmp_path / 'unsigned')
    write(tmp_path / 'signed/RIFE-Kit.exe', 'signed')
    package.put(tmp_path / 'signed', work)
    package.pack(parts, work, out)
    assert [p.name for p in (tmp_path / 'unsigned').iterdir()] == ['RIFE-Kit.exe']
    return {p.name: p for p in out.iterdir()}


def inside(archive):
    if archive.suffix == '.zip':
        names = [n for n in zipfile.ZipFile(archive).namelist() if not n.endswith('/')]
    else:
        with tarfile.open(archive) as t:
            names = [m.name for m in t if not m.isdir()]
    folder = re.sub(r'\.(zip|tar\.gz)$', '', archive.name)
    assert {n.split('/')[0] for n in names} == {folder}
    return {n.split('/', 1)[1] for n in names}


def test_what_the_packages_hold(made):
    assert set(made) == {
        f'RIFE-Kit-{KIT}-windows-x64-portable.zip',
        f'RIFE-Kit-{KIT}-linux-x64.tar.gz',
        f'RIFE-Kit-{KIT}-mpv-sources.tar.xz',
    }
    linux = {n for n in inside(made[f'RIFE-Kit-{KIT}-linux-x64.tar.gz']) if n.startswith('tools/')}
    assert linux == {
        f'tools/{n}' for n in ('rife', 'librife-cuda.so', 'version', 'models/rife-4.25-lite-enhanced.gguf')
    }
    archive = made[f'RIFE-Kit-{KIT}-windows-x64-portable.zip']
    with zipfile.ZipFile(archive) as z:
        assert z.read(f'RIFE-Kit-{KIT}-windows-x64-portable/RIFE-Kit.exe') == b'signed'
        assert z.read(f'RIFE-Kit-{KIT}-windows-x64-portable/tools/version') == b'9.8.7\n'
    portable = inside(archive)
    assert {'tools/rife.exe', 'player/rife.dll', 'player/mpv.exe', 'NOTICE', 'NOTICE-rife.cpp'} <= portable
    assert {'tools/rife-cuda.dll', 'player/rife-cuda.dll', f'tools/{MODEL}'} <= portable
    extension = {n.removeprefix('extension/') for n in portable if n.startswith('extension/')}
    assert extension == {'manifest.json', 'files/models.json'}
    ours = {n.removeprefix('tools/players/') for n in portable if n.startswith('tools/players/')}
    assert {n for n in ours if '/' not in n} == {'rifecpp.dll', 'MEMC_RIFE_VK.vpy', 'rife.lua'}
    places = [*package.WHEEL[1].values(), *(place for _, all in package.RUNTIME.values() for place in all.values())]
    assert {n for n in ours if '/' in n} == {f'potplayer/{place}' for place in places}


def test_without_cuda(tmp_path, inputs):
    for system in SYSTEMS:
        (package.ENGINE / f'cuda-{system}').rename(tmp_path / system)
    work = tmp_path / 'work'
    package.build(*inputs, work)
    assert not list(work.rglob('*cuda*'))
    assert len(list(work.rglob(MODEL))) == 2


@pytest.mark.parametrize('name', ['cuda-linux-x64', 'library-windows-x64', 'mpv-windows-x64'])
def test_never_mix_engine_versions(tmp_path, inputs, name):
    write(package.ENGINE / name / 'files.json', '{"version":"9.8.6"}')
    with pytest.raises(SystemExit, match=name):
        package.build(*inputs, tmp_path / 'work')


def test_the_notes_name_every_file(made):
    text = (ROOT / 'docs/release_notes.md').read_text(encoding='utf-8')
    links = re.findall(r'releases/download/([^/]+)/([^)\s]+)', text)
    assert {t for t, _ in links} == {f'v{KIT}'}
    files = {f for f in made if 'mpv-sources' not in f} | {f'RIFE-Kit-{KIT}-windows-x64-setup.exe'}
    assert {f for _, f in links} == files


def test_the_engine_is_the_one_that_is_named(tmp_path, monkeypatch):
    monkeypatch.setattr(engine, 'ENGINE', tmp_path / 'engine')
    monkeypatch.setattr(engine, 'PINNED', tmp_path / 'engine.json')
    archive = tmp_path / 'rife.cpp-9.8.7-npm.tgz'
    (tmp_path / 'package').mkdir()
    write(tmp_path / 'package/index.js', 'released')
    with tarfile.open(archive, 'w:gz') as t:
        t.add(tmp_path / 'package', 'package')
    of = hashlib.sha256(archive.read_bytes()).hexdigest()
    (tmp_path / 'engine.json').write_text(
        json.dumps({'version': '9.8.7', 'packages': {'npm': {'file': archive.name, 'sha256': of}}})
    )
    engine.get([], tmp_path)
    index = tmp_path / 'engine/npm/index.js'
    assert index.read_text() == 'released'

    # One of one's own takes its place, until the released one is asked for again
    checkout = tmp_path / 'rife.cpp'
    write(checkout / 'include/rife.h')
    write(checkout / 'web/package/index.js', 'own')
    engine.use(checkout, checkout / 'build')
    assert index.read_text() == 'own'
    engine.get(['npm'], tmp_path)
    assert index.read_text() == 'released' and (checkout / 'web/package/index.js').read_text() == 'own'

    archive.write_bytes(archive.read_bytes() + b'x')
    (tmp_path / 'engine/npm.sha256').unlink()
    with pytest.raises(SystemExit, match='not the one of engine.json'):
        engine.get([], tmp_path)


def test_pin_cuda(tmp_path, monkeypatch):
    monkeypatch.setattr(engine, 'PINNED', tmp_path / 'engine.json')
    for end in engine.PACKAGES.values():
        write(tmp_path / f'rife.cpp-0.2.4-{end}')
    engine.pin('v0.2.4', tmp_path)
    for system, end in SYSTEMS.items():
        assert engine.pinned()['packages'][f'cuda-{system}']['file'] == f'rife.cpp-0.2.4-cuda-{system}.{end}'


def test_old_names_are_refused(tmp_path, monkeypatch):
    monkeypatch.setattr(engine, 'PINNED', tmp_path / 'engine.json')
    write(engine.PINNED, '{"version":"0.2.3","packages":{}}')
    write(tmp_path / 'rife.cpp-0.2.3-npm.tgz')
    with pytest.raises(SystemExit, match='0.2.4'):
        engine.get([], tmp_path)
    with pytest.raises(SystemExit, match='0.2.4'):
        engine.pin('v0.2.3', tmp_path)
    with pytest.raises(SystemExit, match='0.2.4'):
        engine.use(tmp_path / 'rife.cpp-0.2.3-npm.tgz', None)
