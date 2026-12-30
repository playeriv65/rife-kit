#!/bin/bash
# The page for a release, RIFE-Kit-<version>-web.tar.gz, out of what build_web.sh wrote: pack_web.sh <that folder> <folder for the archive>
# It has kit/ and the notes of the release; the site of rife.cpp puts it beside its own page and the models (site/build.mjs there).
set -euo pipefail
from=$(realpath "$1") out=$(realpath "$2")
cd "$(dirname "$0")/.."
version=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
tar -czf "$out/RIFE-Kit-$version-web.tar.gz" --owner=root:0 --group=root:0 -C "$from" kit -C "$PWD/../docs" release_notes.md
ls -l "$out/RIFE-Kit-$version-web.tar.gz"
