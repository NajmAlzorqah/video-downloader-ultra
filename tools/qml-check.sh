#!/usr/bin/env bash
# qml-check.sh — gate the two QML gotchas qmllint cannot see.
#
# Qt 6.12 (Omarchy 4.5 / 4.6+) exports a *singleton* `QtQuick/Color 6.12`
# (`QQuickColor`). Because `import QtQuick` is unqualified it shadows the
# `qs.Commons` `Color` singleton, so a bare `Color.accent` silently binds to the
# QtQuick type and breaks the whole widget and the OSD. `qmllint` does NOT
# catch it: it resolves no members through `qs.Commons`, so a bogus property, a
# bogus root property, and a bare `Color.` all pass (only real syntax errors
# fail). Hence this grep gate — the pattern is textual and 100% reliable.
#
# Checks:
#   1. no bare `Color.` (must be `Commons.Color.`)
#   2. every file using `Commons.Color` carries `import qs.Commons as Commons`
#   3. `Util` / `Style` / `Border` stay unqualified — they have no QtQuick
#      counterpart, so qualifying them is the inverse mistake (and would need
#      an import the file may not have)
#
# Dep-free: bash + grep -P only. Run from the repo root (or any dir; it cds).
#
# Usage:
#   tools/qml-check.sh
#
# Exit code: 0 clean, 1 findings (this is a gate, unlike perf-check.sh).

set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

fail=0
note() { printf 'qml-check: %s\n' "$*" >&2; fail=1; }

mapfile -t qml_files < <(find . -name '*.qml' -not -path './.git/*' -not -path './.agents/*' | sort)

if [ ${#qml_files[@]} -eq 0 ]; then
  note "no .qml files found — wrong working dir?"
  exit 1
fi

# 1. Bare `Color.` — the QtQuick/Color 6.12 shadowing trap.
#    (?<!Commons\.) skips the qualified form; \b keeps it off `Qt.darker(...)`.
if hits=$(grep -Pn '(?<!Commons\.)\bColor\.' "${qml_files[@]}" 2>/dev/null); then
  note "bare 'Color.' in QML — Qt 6.12 shadows it with QtQuick/Color; write 'Commons.Color.'"
  printf '%s\n' "$hits" >&2
fi

# 2. `Commons.Color` without the alias import.
for f in "${qml_files[@]}"; do
  if grep -qP '\bCommons\.Color\b' "$f" && ! grep -qx 'import qs.Commons as Commons' "$f"; then
    note "$f uses Commons.Color but is missing 'import qs.Commons as Commons'"
  fi
done

# 3. Qualified Util/Style/Border — no QtQuick counterpart, so this is the
#    inverse mistake and needs an import the file may not carry.
if hits=$(grep -Pn '(?<!Commons\.)\bCommons\.(Util|Style|Border)\b' "${qml_files[@]}" 2>/dev/null); then
  note "Util/Style/Border have no QtQuick counterpart — leave them unqualified"
  printf '%s\n' "$hits" >&2
fi

if [ "$fail" -eq 0 ]; then
  printf 'qml-check: ok (%d file(s))\n' "${#qml_files[@]}"
fi
exit "$fail"
