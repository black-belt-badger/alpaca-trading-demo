#!/bin/bash
set -euo pipefail
out=$1
cp -R . "$out/mutation"
(
    cd "$out/mutation"
    mv GUIDE.md "$out/held"
    if python3 -I scripts/inventory.py >"$out/missing" 2>&1; then exit 1; fi
    grep -F GUIDE.md "$out/missing"
    mv "$out/held" GUIDE.md
    touch test/unlisted.json
    if python3 -I scripts/inventory.py >"$out/unlisted" 2>&1; then exit 1; fi
    grep -F test/unlisted.json "$out/unlisted"
)
# Same package and version, changed bytes.
tar czf "$out/mutation.tar.gz" -C "$out" mutation
if sed 's/  demo.tar.gz/  mutation.tar.gz/' "$out/source.sha256" |
   (cd "$out"; sha256sum -c -) >"$out/stale" 2>&1; then exit 1; fi
grep -F 'mutation.tar.gz: FAILED' "$out/stale"
# Independent local mock metadata keeps both real siblings untouched.
for name in alpaca-trading-api alpaca-trading-client; do
    dir=$out/reject-$name
    mkdir -p "$dir"/{api,client}
    cp *.cabal cabal.project.freeze "$dir"
    echo 'packages: . api client' >"$dir/cabal.project"
    for short in api client; do
        sibling=alpaca-trading-$short
        version=0.1.0.0
        if [[ $name == "$sibling" ]]; then version=0.2.0.0; fi
        printf 'cabal-version: 2.2\nname: %s\nversion: %s\nlibrary\n  build-depends: base\n  default-language: Haskell2010\n' \
            "$sibling" "$version" >"$dir/$short/$sibling.cabal"
    done
    if (cd "$dir"; cabal build --offline --dry-run all) >"$dir/log" 2>&1; then exit 1; fi
    grep -F "$name-0.2.0.0" "$dir/log"
    grep -F "$name>=0.1.0.0 && <0.2" "$dir/log"
done
