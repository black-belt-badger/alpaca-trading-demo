#!/usr/bin/env bash
set -euo pipefail

exec stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc --lock-file=error-on-write \
    exec -- runghc -package=archive-inventory -Wall -Werror scripts/Inventory.hs
