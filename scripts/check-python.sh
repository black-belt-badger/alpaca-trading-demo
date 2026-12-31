#!/usr/bin/env bash
# Run from the repository root with the trusted comparison commit and fresh archives.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 BASE_COMMIT CABAL_SDIST STACK_SDIST" >&2
    exit 2
fi
base=$1
locked=(stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc --lock-file=error-on-write)
snapshot=$("${locked[@]}" path --snapshot-install-root)
guard="$snapshot/bin/python-guard"
if [[ ! -x "$guard" ]]; then
    "${locked[@]}" build --no-copy-bins python-guard
fi
mode=(check . "$base")
# This exact predecessor has no policy. Bind its first baseline to the reviewed index blob.
if [[ "$base" == b0dcdf806fae3e6d31a4febeab09aa9f7399b61d ]]; then
    git --no-replace-objects cat-file -e "$base^{commit}"
    [[ $(git --no-replace-objects rev-parse --verify :.python-guard.jsonl) == e1a1be999167f2f883fff133b59b8c22aa1c82fb ]] || {
        echo "Unexpected initial Python guard baseline" >&2
        exit 1
    }
    mode=(validate .)
fi
exec "$guard" "${mode[@]}" --archive cabal "$2" --archive stack "$3"
