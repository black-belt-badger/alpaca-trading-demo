#!/usr/bin/env bash
set -euo pipefail

locked=(stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc --lock-file=error-on-write)
snapshot=$("${locked[@]}" path --snapshot-install-root)
exec "${locked[@]}" exec -- runghc -package=aeson -package=tagsoup -package=temporary -package=http-types \
    -Wall -Werror scripts/Documentation.hs "$snapshot/bin/haddock-bundles" "$@"
