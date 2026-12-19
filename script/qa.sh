#!/usr/bin/env bash
# Development helper: drives a Quitter launched in QA mode.
#   ./script/qa.sh launch [--fresh]       launch dist/Quitter.app with QUITTER_QA=1
#   ./script/qa.sh "select com.macloving.quitter.fixture"
#   ./script/qa.sh shot /tmp/prefix       capture Quitter's own windows only
# QA mode limits every quit/hide/activate to the bundled Quitter Fixture.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS="$ROOT/.build/qa-tools"
mkdir -p "$TOOLS"
for tool in qa_send window_shot; do
  if [[ ! -x "$TOOLS/$tool" || "$ROOT/script/$tool.swift" -nt "$TOOLS/$tool" ]]; then
    swiftc -O -o "$TOOLS/$tool" "$ROOT/script/$tool.swift" 2>/dev/null
  fi
done
case "${1:-}" in
  launch)
    shift
    ENVS=(--env QUITTER_QA=1)
    [[ -n "${QUITTER_DATA_DIR:-}" ]] && ENVS+=(--env "QUITTER_DATA_DIR=$QUITTER_DATA_DIR")
    for extra in ${QUITTER_QA_ENV:-}; do ENVS+=(--env "$extra"); done
    /usr/bin/open -n "$ROOT/dist/Quitter.app" "${ENVS[@]}"
    ;;
  shot) "$TOOLS/window_shot" "${2:-/tmp/quitter}" "${3:-Quitter}" ;;
  *) "$TOOLS/qa_send" "$@" ;;
esac
