#!/bin/sh
# Checks that the JS, Dart and C# versions give identical answers.
#   tools/parity.sh <file> [meanings.json]
# Each line of the file is a word, verb<TAB>tag<TAB>tag..., or @script<TAB>text.
set -eu
if [ $# -lt 1 ]; then
  echo "usage: tools/parity.sh <file> [meanings.json]" >&2
  exit 1
fi
input=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
extra=""
if [ $# -ge 2 ] && [ -n "$2" ]; then
  extra=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
fi
cd "$(dirname "$0")/.."
out=$(mktemp -d "${TMPDIR:-/tmp}/parity.XXXXXX")
trap 'rm -rf "$out"' EXIT
node tools/parity.mjs "$input" "$out/js.txt" ${extra:+"$extra"} & js=$!
(cd dart && dart run tool/parity.dart "$input" "$out/dart.txt" ${extra:+"$extra"}) & da=$!
dotnet run --project dotnet/Parity -- "$input" "$out/dotnet.txt" ${extra:+"$extra"} & cs=$!
wait $js; wait $da; wait $cs
cmp "$out/js.txt" "$out/dart.txt"
cmp "$out/js.txt" "$out/dotnet.txt"
echo "identical: $(wc -l < "$out/js.txt" | tr -d ' ') lines"
