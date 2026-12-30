#!/bin/bash
# The checks of the workflows, one place for GitHub and for a computer of one's own: tools/ci.sh lint | test | web | app | panel | page
# The engine has to be there (tools/engine.py get): web needs npm and source, panel source; the others nothing. The caller brings the tools, as the workflows do.
set -euo pipefail
cd "$(dirname "$0")/.."

case ${1:?part} in
  lint)
    uv run ruff check .
    uv run ruff format --check .
    uvx clang-format==20.1.8 --dry-run --Werror $(git ls-files '*.c' '*.cpp' '*.h')
    ;;
  test) # packages, engine.py, and the receiver of reports
    uv run pytest -q -ra
    ;;
  web) # needs Node 24
    cd web
    npm ci
    npx prettier --check .
    npm run build
    npm test
    node webview/build.mjs "$(mktemp -d)"
    ;;
  app) # needs Flutter
    cd app
    flutter pub get
    dart format --output=none --set-exit-if-changed lib/src lib/*.dart test integration_test
    flutter analyze --fatal-infos
    flutter test
    ;;
  panel) # the app for Linux, with real windows and videos: Flutter, GTK 3, ffmpeg and xvfb. RIFE_REPORTS_ADDRESS: where RIFE Kit sends reports (docs/release.md); without it, it sends none
    cd app
    flutter pub get
    xvfb-run -a flutter test integration_test -d linux
    flutter build linux --release --dart-define=REPORTS="${RIFE_REPORTS_ADDRESS:-}" --dart-define=ENGINE_KEY="${RIFE_ENGINE_KEY:-}"
    ;;
  page) # as a web page, without the engine: Flutter and Chrome
    cd app
    flutter pub get
    flutter test --platform chrome test/web
    flutter build web --release --wasm --no-web-resources-cdn
    ;;
  *)
    echo "ci.sh: no part $1" >&2
    exit 2
    ;;
esac
