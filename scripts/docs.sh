#!/bin/bash
set -euo pipefail
out=$1
exe=alpaca-trading-demo
pkg=$exe-0.1.0.0
docs=$pkg-docs
roots=(.stack-work/install/*/*/*/doc)
[[ ${#roots[@]} == 1 ]]
stack=$(realpath -e "${roots[0]}")
diff -r .stack-work/dist/*/*/doc/html/"$exe/$exe" "$stack/$pkg/$exe"
cp -R "dist/doc/html/$docs" "$out/"
cp -R LICENSE app src "$out/$docs/"
cp LICENSE "$stack/$pkg/"
cp test/{Main.hs,sentinel.c} "$out/$docs/test/"
bash scripts/check-docs.sh --stage "$out/$docs" "$stack/$pkg/$exe"

mkdir "$out/unpacked"
archive() {
    local base=$1 dir=$2 name=$pkg-$3
    tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$base" -cf - "$dir" |
        gzip -n >"$out/$name.tar.gz"
    tar tzf "$out/$name.tar.gz" >"$out/$3.members"
    tar xzf "$out/$name.tar.gz" -C "$out/unpacked"
    diff -r "$base/$dir" "$out/unpacked/$dir"
}
archive "$out" "$docs" docs
archive "$stack" "$pkg" stack-docs
(cd "$out"; sha256sum "$docs.tar.gz" "$pkg-stack-docs.tar.gz" | tee docs.sha256)

# Restore the installed sibling layout without redistributing dependency docs.
ln -s "$stack"/{alpaca-trading-api-*,alpaca-trading-client-*,base-*,bytestring-*,mtl-*} "$out/unpacked/"
check() {
    bash scripts/check-docs.sh "$out/unpacked/$docs" "$out/unpacked/$pkg/$exe"
}
check
for dir in "$docs" "$pkg"; do
    for file in "$exe/linuwial.css" "$exe/src/style.css" "$exe/synopsis.png" \
                examples/offline-consumer/{app/Main,src/Walkthrough}.hs scripts/replay.sh test/peer.py; do
        path=$out/unpacked/$dir/$file
        mv "$path" "$out/held"
        if check >"$out/missing-doc" 2>&1; then echo "accepted missing $path"; exit 1; fi
        grep -F "missing target" "$out/missing-doc" | grep -F "$file"
        mv "$out/held" "$path"
    done
    path=$out/unpacked/$dir/$exe/Receipt.html
    mv "$path" "$out/held"
    sed '0,/#t:Failure/s//#t:Absent/' "$out/held" >"$path"
    if check >"$out/missing-doc" 2>&1; then echo "accepted broken anchor in $path"; exit 1; fi
    grep -F '#t:Absent' "$out/missing-doc"
    mv "$out/held" "$path"
done
echo "PASS missing documentation assets and broken sibling anchors in both formats"
check
