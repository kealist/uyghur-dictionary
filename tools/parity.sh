#!/bin/sh
# Checks that the JS, Dart and C# versions give identical answers.
#   tools/parity.sh <file with one word per line, or verb<TAB>tag<TAB>tag...> [meanings.json]
set -eu
input=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
extra=${2:+$(cd "$(dirname "$2")" && pwd)/$(basename "$2")}
cd "$(dirname "$0")/.."
out=$(mktemp -d "${TMPDIR:-/tmp}/parity.XXXXXX")
node tools/parity.mjs "$input" "$out/js.txt" ${extra:+"$extra"} & js=$!
(cd dart && dart run tool/parity.dart "$input" "$out/dart.txt" ${extra:+"$extra"}) & da=$!
dotnet run --project dotnet/Parity -- "$input" "$out/dotnet.txt" ${extra:+"$extra"} & cs=$!
wait $js; wait $da; wait $cs
cmp "$out/js.txt" "$out/dart.txt"
cmp "$out/js.txt" "$out/dotnet.txt"
echo "identical: $(wc -l < "$out/js.txt" | tr -d ' ') lines"
