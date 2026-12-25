#!/bin/sh
# Checks that the JS, Dart and C# versions give identical answers.
#   tools/parity.sh <file with one word per line, or verb<TAB>tag<TAB>tag...>
set -eu
input=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
cd "$(dirname "$0")/.."
out=$(mktemp -d "${TMPDIR:-/tmp}/parity.XXXXXX")
node tools/parity.mjs "$input" "$out/js.txt" & js=$!
(cd dart && dart run tool/parity.dart "$input" "$out/dart.txt") & da=$!
dotnet run --project dotnet/Parity -- "$input" "$out/dotnet.txt" & cs=$!
wait $js; wait $da; wait $cs
cmp "$out/js.txt" "$out/dart.txt"
cmp "$out/js.txt" "$out/dotnet.txt"
echo "identical: $(wc -l < "$out/js.txt" | tr -d ' ') lines"
