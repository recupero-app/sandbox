#!/bin/sh
# Checks every running mock by calling mocks/<name>/check.sh in turn.
# Pass mock names to check only those, e.g. `sh check.sh baikal`.
set -eu
cd "$(dirname "$0")"

if [ "$#" -eq 0 ]; then
  for dir in mocks/*/; do
    dir="${dir%/}"
    set -- "$@" "${dir#mocks/}"
  done
fi

for mock in "$@"; do
  [ -f "mocks/$mock/check.sh" ] || { echo "check: no mock '$mock'" >&2; exit 1; }
  sh "mocks/$mock/check.sh"
done
echo "check: all good"
