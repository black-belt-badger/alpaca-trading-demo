#!/bin/sh
# Invoked by the pinned Client namespace launcher after local CA setup.
set -eu
test "$1" = ordinary-peer
mkdir empty
cd empty
mode=${DEMO_MODE:---offline-paper-lifecycle}
env -i PATH=/usr/bin:/bin "$DEMO_BIN" "$mode" >"$LIFECYCLE_OUTPUT"
if test "$mode" = --offline-market-clock; then
    # Hold the synthetic trust-file read open inside the isolated fixture.
    # This blocks before the Client can make a connection.
    mv ../bundle ../completed-clock-bundle
    mkfifo ../bundle
    exec 3<>../bundle
    start=$(date +%s)
    status=0
    timeout -k 2 45 env -i PATH=/usr/bin:/bin "$DEMO_BIN" "$mode" 3>&- >deadline.out 2>deadline.err || status=$?
    test "$status" -eq 1
    test $(( $(date +%s) - start )) -ge 28
    test ! -s deadline.out
    test ! -s deadline.err
    status=0
    timeout --preserve-status -s INT -k 2 1 env -i PATH=/usr/bin:/bin "$DEMO_BIN" "$mode" 3>&- >interrupt.out 2>interrupt.err || status=$?
    test "$status" -eq 130
    test ! -s interrupt.out
    test ! -s interrupt.err
    exec 3>&-
    echo "PASS installed clock deadline and SIGINT during fixture I/O"
fi
