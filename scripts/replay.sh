#!/bin/bash
# Supply the three archives in dependency order and an independent Demo SHA-256.
set -euo pipefail
[[ $# == 4 && $4 =~ ^[0-9a-f]{64}$ ]]
[[ $(awk -F: 'NR>2 {gsub(/ /,"",$1); print $1}' /proc/net/dev) == lo ]]
awk 'NR>1 && $1!="lo" {exit 1}' /proc/net/route
awk '$NF!="lo" {exit 1}' /proc/net/ipv6_route
echo "Build namespace has only loopback and no external routes"
unset GHC_PACKAGE_PATH STACK_YAML CABAL_PROJECT GHCRTS PYTHONOPTIMIZE
unset ALPACA_PAPER_KEY_ID ALPACA_PAPER_SECRET_KEY APCA_API_KEY_ID APCA_API_SECRET_KEY
export GHC_ENVIRONMENT=-
scratch=$(realpath -e "${TMPDIR:-/tmp}")
source_root=$(realpath -e "$(dirname "$0")/..")
[[ $scratch != "$source_root" && $scratch != "$source_root/"* ]]
out=$(mktemp -d "$scratch/demo.XXXXXXXX")
echo "Replay in $out"
mkdir "$out/tmp"
export TMPDIR="$out/tmp"
cp "$1" "$out/api.tar.gz"
cp "$2" "$out/client.tar.gz"
cp "$3" "$out/demo.tar.gz"
cd "$out"
printf '%s  api.tar.gz\n%s  client.tar.gz\n%s  demo.tar.gz\n' \
    f6054a1aacb9462ffc9592e3572ef75ae5f41638ddaa69f787c36f5126f8de8e \
    d39e9545ed8c0d4dafeee15b6d392799847064718838509ee90f308785b8425d "$4" >source.sha256
sha256sum -c source.sha256
for short in api client demo; do
    tar tzf "$short.tar.gz" >"$short.members"
    mkdir "alpaca-trading-$short"
    tar xzf "$short.tar.gz" --strip-components=1 -C "alpaca-trading-$short"
done
cd alpaca-trading-demo
ghc --version
stack --numeric-version
cabal --version
[[ $(hpack --version) == 'hpack version 0.39.6' ]]
sha256sum stack.yaml.lock cabal.project.freeze >"$out/locks.sha256"
python3 -I scripts/inventory.py
for path in . examples/offline-consumer ../alpaca-trading-api ../alpaca-trading-client; do
    (cd "$path"; cp *.cabal "$out/expected"; hpack --force; cmp *.cabal "$out/expected"; cabal check)
done
bash scripts/negative.sh "$out"
locked=(stack --system-ghc --no-install-ghc --lock-file=error-on-write)
"${locked[@]}" path --compiler-exe
"${locked[@]}" ls dependencies --test >"$out/stack-dependencies"
"${locked[@]}" test --ghc-options=-Werror
cabal build all --offline --ghc-options=-Werror
cabal build all --offline --enable-tests --ghc-options=-Werror
cabal test all --offline --enable-tests --ghc-options=-Werror --test-show-details=direct
# The Client's archive helper installs both libraries and checks the public surface.
bash ../alpaca-trading-client/scripts/installed.sh "$out"
bash scripts/install.sh "$out"
"${locked[@]}" haddock --no-haddock-deps --haddock-executables
sha256sum -c "$out/locks.sha256"
bash scripts/docs.sh "$out"
cd "$out"
sha256sum -c source.sha256
sha256sum -c installed.sha256
echo "PASS archive-only Demo replay"
