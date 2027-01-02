#!/bin/sh
# Invoked by the pinned Client namespace launcher after local CA setup.
set -eu
test "$1" = ordinary-peer
mkdir empty
cd empty
exec env -i PATH=/usr/bin:/bin "$DEMO_BIN" "${DEMO_MODE:---offline-paper-lifecycle}" >"$LIFECYCLE_OUTPUT"
