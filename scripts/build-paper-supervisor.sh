#!/bin/bash
set -euo pipefail

stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc --lock-file=error-on-write \
    exec -- ghc -v0 -Wall -Werror -threaded -package interactive-process \
    -outputdir "$2" -o "$1.supervise" test/SupervisePaperRead.hs
