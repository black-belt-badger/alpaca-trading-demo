#!/bin/bash
# Run from three sibling candidate trees in an isolated network namespace.
set -euo pipefail
[[ $# == 1 && $1 == /* && ${TMPDIR:-} == /* ]]
[[ $(awk -F: 'NR>2 {gsub(/ /,"",$1); print $1}' /proc/net/dev) == lo ]]
awk 'NR>1 && $1!="lo" {exit 1}' /proc/net/route
awk '$NF!="lo" {exit 1}' /proc/net/ipv6_route
echo "Build namespace contains only loopback and no external routes"
demo=$(realpath -e "$(dirname "$0")/..")
api=$(realpath -e "$demo/../alpaca-trading-api")
client=$(realpath -e "$demo/../alpaca-trading-client")
out=$(realpath -e "$1")
scratch=$(realpath -e "$TMPDIR")
[[ -d $out && -d $scratch && -w $out && -w $scratch ]]
[[ -z $(find "$out" -mindepth 1 -maxdepth 1 -print -quit) ]]
for source in "$api" "$client" "$demo"; do
    [[ $out != "$source" && $out != "$source/"* ]]
    [[ $scratch != "$source" && $scratch != "$source/"* ]]
done
ip link set lo up
unset APCA_API_KEY_ID APCA_API_SECRET_KEY ALPACA_PAPER_KEY_ID ALPACA_PAPER_SECRET_KEY
unset GHC_PACKAGE_PATH STACK_YAML CABAL_PROJECT GHCRTS
export GHC_ENVIRONMENT=- TMPDIR="$scratch"

{
    printf 'packages:\n  "%s"\n  "%s"\n  "%s"\n' "$api" "$client" "$demo"
    cat <<'PROJECT'
offline: True
active-repositories: hackage.haskell.org:merge
package alpaca-trading-client
  flags: +market-clock +offline-replay +paper-stream +paper-submit
package alpaca-trading-demo
  flags: +market-clock +offline-replay +paper-lifecycle
PROJECT
} >"$out/cabal.project"
cp "$demo/cabal.project.freeze" "$out/"
inputs=(--project-dir="$out" --builddir="$out/build" --offline)
# Use the prepared supervisor for the Client contracts in the disconnected build.
export PAPER_TEST_SUPERVISOR="$out/client-supervisor"
(cd "$client"; bash scripts/isolated.sh --build-supervisor "$PAPER_TEST_SUPERVISOR")
cabal test "${inputs[@]}" --enable-tests --ghc-options=-Werror -j2 --test-show-details=direct all
cabal build "${inputs[@]}" --enable-tests --ghc-options=-Werror -j2 exe:alpaca-trading-demo
bin=$(cabal list-bin "${inputs[@]}" --enable-tests --ghc-options=-Werror exe:alpaca-trading-demo)
install -D -m 755 "$bin" "$out/installed/bin/alpaca-trading-demo"
mkdir "$out/empty"
(
    cd "$out/empty"
    ../installed/bin/alpaca-trading-demo >"$out/default.txt"
    ../installed/bin/alpaca-trading-demo --offline-order-update-replay >"$out/replay.txt"
    ../installed/bin/alpaca-trading-demo --offline-stream-recovery >"$out/recovery.txt"
    if ../installed/bin/alpaca-trading-demo --offline-paper-lifecycle >"$out/refused.txt"; then exit 1; fi
    test ! -s "$out/refused.txt"
    if ../installed/bin/alpaca-trading-demo --offline-market-clock >"$out/clock-refused.txt"; then exit 1; fi
    test ! -s "$out/clock-refused.txt"
    for mode in --offline-market-clock --offline-paper-lifecycle --offline-stream-recovery --offline-order-update-replay; do
      if ../installed/bin/alpaca-trading-demo "$mode" https://example.invalid >"$out/rejected.txt"; then
        echo "accepted an unexpected origin argument"
        exit 1
      fi
      grep -Fx 'Invalid arguments. Run without arguments for offline replay.' "$out/rejected.txt"
    done
)
cmp "$demo/stream-recovery.txt" "$out/recovery.txt"
cat "$out/recovery.txt"
cmp "$demo/offline.txt" "$out/default.txt"
cmp "$demo/order-update-replay.txt" "$out/replay.txt"
(cd "$demo"; bash scripts/build-paper-supervisor.sh "$out/installed/bin/alpaca-trading-demo" "$out/supervisor-build")
# Exercise the exact installed opt-in build's existing one-shot paper check
# against the same isolated synthetic TLS peer as the public package replay.
# The Client's ordinary-peer phase runs its own Haskell test executable.
# The installed Demo has a separate TLS oracle in the transport phase.
# The released Demo transport oracle uses the released Client namespace protocol.
archive=${RELEASED_TRADING_CLIENT_ARCHIVE:-"$HOME/.cabal/packages/hackage.haskell.org/alpaca-trading-client/0.1.0.0/alpaca-trading-client-0.1.0.0.tar.gz"}
printf '%s  %s\n' d39e9545ed8c0d4dafeee15b6d392799847064718838509ee90f308785b8425d "$archive" | sha256sum -c -
tar xOzf "$archive" alpaca-trading-client-0.1.0.0/test/namespace.sh >"$out/released-namespace.sh"
env -i PATH=/usr/bin:/bin unshare -Urnm --propagation private \
    sh "$out/released-namespace.sh" "$out/installed/bin/alpaca-trading-demo" \
    "$demo/test/peer.py" "$(readlink /proc/self/ns/net)" "$(readlink /proc/self/ns/mnt)"
install -m 755 "$demo/scripts/lifecycle-peer.sh" "$out/lifecycle-peer"
env -i PATH=/usr/bin:/bin DEMO_BIN="$out/installed/bin/alpaca-trading-demo" \
    LIFECYCLE_OUTPUT="$out/lifecycle.txt" unshare -Urnm --propagation private \
    sh "$client/test/namespace.sh" "$out/lifecycle-peer" unused \
    "$(readlink /proc/self/ns/net)" "$(readlink /proc/self/ns/mnt)" ordinary
env -i PATH=/usr/bin:/bin DEMO_BIN="$out/installed/bin/alpaca-trading-demo" \
    DEMO_MODE=--offline-market-clock LIFECYCLE_OUTPUT="$out/market-clock.txt" unshare -Urnm --propagation private \
    sh "$client/test/namespace.sh" "$out/lifecycle-peer" unused \
    "$(readlink /proc/self/ns/net)" "$(readlink /proc/self/ns/mnt)" ordinary
cmp "$demo/market-clock.txt" "$out/market-clock.txt"
cat "$out/market-clock.txt"
cmp "$demo/paper-lifecycle.txt" "$out/lifecycle.txt"
cat "$out/lifecycle.txt"
(
    cd "$out"
    sha256sum installed/bin/alpaca-trading-demo default.txt replay.txt recovery.txt lifecycle.txt market-clock.txt refused.txt rejected.txt >installed.sha256
    sha256sum -c installed.sha256
)
echo "PASS combined tests and installed transcripts"
