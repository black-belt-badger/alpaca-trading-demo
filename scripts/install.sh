#!/bin/bash
# Called from the extracted Demo with a clean installed pair and database.
set -euo pipefail
out=$1
prefix=$out/installed
db=$out/db
# Cabal's Hackage layout uses a different directory from the registered interface.
html=$(ghc-pkg --no-user-package-db --package-db="$db" field alpaca-trading-client haddock-html --simple-output)
[[ $html == "$prefix/"* ]]
mkdir -p "$html"
cp -R ../alpaca-trading-client/dist/doc/html/alpaca-trading-client-0.1.0.0-docs/. "$html/"
setup=(runghc -no-user-package-db "$out/Setup.hs")
opts=(--package-db=clear --package-db=global --package-db="$db" --prefix="$prefix" --ghc-options=-Werror)
for name in alpaca-trading-api alpaca-trading-client; do
    unit=$(ghc-pkg --no-user-package-db --package-db="$db" field "$name" id --simple-output)
    opts+=("--dependency=$name=$unit")
done
"${setup[@]}" configure "${opts[@]}"
"${setup[@]}" build
"${setup[@]}" haddock --executables --for-hackage
"${setup[@]}" copy
cp -R examples/offline-consumer "$out/demo-caller"
(
    cd "$out/demo-caller"
    "${setup[@]}" configure "${opts[@]}" --prefix="$out/consumer"
    "${setup[@]}" build
    "${setup[@]}" copy
)
mkdir "$out/clean"
binary=$prefix/bin/alpaca-trading-demo
(cd "$out/clean"; "$out/consumer/bin/offline-consumer" >"$out/consumer.txt"; "$binary" >"$out/demo.txt")
cmp offline.txt "$out/consumer.txt"
cmp offline.txt "$out/demo.txt"
sha256sum "$binary" "$out/demo.txt" "$out/consumer/bin/offline-consumer" >"$out/installed.sha256"
cat "$out/installed.sha256"
gcc -shared -fPIC test/sentinel.c -ldl -o "$out/guard.so"
ghc -v0 -Wall -Werror -threaded -optc-D_GNU_SOURCE -outputdir "$out/offline-check-build" \
    -o "$out/offline-check" test/Offline.hs
"$out/offline-check" "$binary" "$PWD/offline.txt" "$out/guard.so"
# Reuse only the pinned isolation launcher. No changes to the caller or Client.
mkdir -p "$out/peer/test"
cp -R ../alpaca-trading-client/scripts "$out/peer/"
cp test/peer.py ../alpaca-trading-client/test/namespace.sh "$out/peer/test/"
(cd "$out/peer"; bash scripts/isolated.sh "$binary")
