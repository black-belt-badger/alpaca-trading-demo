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
api_archive=$(realpath -e -- "$1")
client_archive=$(realpath -e -- "$2")
demo_archive=$(realpath -e -- "$3")
cd "$out"
cp "$source_root"/stack-source-checks.yaml{,.lock} .
stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc \
    --lock-file=error-on-write exec -- ghc -v0 -Wall -Werror -threaded -package source-archive \
    -outputdir "$out/archive-tool-build" -o "$out/stage-source-archive" "$source_root/scripts/StageSourceArchive.hs"
timeout 30 ./stage-source-archive copy "$api_archive" api.tar.gz
timeout 30 ./stage-source-archive copy "$client_archive" client.tar.gz
timeout 30 ./stage-source-archive copy "$demo_archive" demo.tar.gz
printf '%s  api.tar.gz\n%s  client.tar.gz\n%s  demo.tar.gz\n' \
    f6054a1aacb9462ffc9592e3572ef75ae5f41638ddaa69f787c36f5126f8de8e \
    d39e9545ed8c0d4dafeee15b6d392799847064718838509ee90f308785b8425d "$4" >source.sha256
sha256sum -c source.sha256
for short in api client; do
    top="alpaca-trading-$short-0.1.0.0"
    timeout 30 ./stage-source-archive release "$short.tar.gz" "$top" "staged-$short" >"$short.members"
    mv -- "staged-$short/$top" "alpaca-trading-$short"
    rmdir -- "staged-$short"
done
(cd "$source_root" && cabal sdist --ignore-project --builddir="$out/archive-list-build" --list-only --null-sep -o -) |
    timeout 30 ./stage-source-archive source "$source_root" demo.tar.gz alpaca-trading-demo-0.1.0.0 staged-demo >demo.members
mv -- staged-demo/alpaca-trading-demo-0.1.0.0 alpaca-trading-demo
rmdir -- staged-demo
cd alpaca-trading-demo
ghc --version
stack --numeric-version
cabal --version
[[ $(hpack --version) == 'hpack version 0.39.6' ]]
sha256sum stack.yaml.lock cabal.project.freeze >"$out/locks.sha256"
bash scripts/check-source.sh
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
