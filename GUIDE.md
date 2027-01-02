# From a typed read to a result

With the installed binary on PATH, run the following in an empty directory.

```sh
alpaca-trading-demo
```

Compare [the expected output](offline.txt). Each line checks the GET target
and part of a typed result. Each example is independent. For instance, the
empty positions list and the single holding come from different synthetic
responses. The last three examples show how to distinguish a refusal, an
invalid success and a rejected input. Nothing reads keys or starts a
connection in this mode.

Open the [independent Main](examples/offline-consumer/app/Main.hs) and
[Walkthrough](examples/offline-consumer/src/Walkthrough.hs).

1. Import the relevant Alpaca.Trading module. Account.account and
   Clock.clock need no choices. Assets.assets and Orders.orders validate
   filters. Positions.positions lists all open holdings. Start with
   noAssetFilters or noOrderFilters. An omitted class normally selects US
   equities, an omitted asset status includes both, and orders default to open,
   descending, limit 50. Use 1 through 500 and either time bounds or one ID
   cursor. Lists use single CSV keys. Multi-class behavior remains unverified.
2. Build Assets.asset or Positions.position from a raw symbol or asset
   UUID. Never pre-escape the slash in a pair. Position pair support remains
   unverified. Orders.order takes a UUID and optional nesting choice.
   Orders.orderByClientId accepts an opaque 1–128 character reference.
   Resolve Left Validation before acquiring credentials.
3. Inspect method and target privately. In the example, Read.decodeResponse
   takes the typed read, status, headers and synthetic bytes. Only a final
   200 with a valid projection yields Success rates value. Check the actual
   value, such as Clock.isOpen. Decimal.decimalText retains exact scale.
   A list fails as a whole on a malformed member. Preserve unfamiliar enum
   tokens, UTC timestamp precision and missing versus nullable fields.
   Sparse orders may have no IDs. One level of legs and multileg placeholders
   do not establish an identifiable order. Projections omit unmodeled data.
4. Main.snapshot typechecks the real Paper.readPaper call but never runs it.
   A caller would need explicit PaperCredentials. A Left PaperError indicates
   a local failure, including setup, timeout, transport, framing, encoding
   and size errors. A Right outcome can still be Failure with the final
   status. Stop on either failure, including malformed 200, other 2xx,
   redirect, 401, 403, 404, 429 and server failures. Never log response
   text, request targets, account information or exception details.

## Synthetic order-update replay

Use the three candidate sibling trees with the prepared Cabal cache and
the same toolchain as the package checks below. Choose an existing empty
build directory and an executable temporary directory on persistent
storage outside all three sources. Set OUT and TMPDIR to those absolute
paths, export TMPDIR and run from the Demo source root.

```sh
# Prepare the candidate Client supervisor dependency before disconnecting.
(cd ../alpaca-trading-client && stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc --lock-file=error-on-write build --no-copy-bins interactive-process)
# Set RELEASED_TRADING_CLIENT_ARCHIVE if the published 0.1.0.0 Client
# archive is outside the default Cabal package cache.
unshare -Urn bash scripts/order-update-replay.sh "$OUT"
"$OUT/installed/bin/alpaca-trading-demo" --offline-order-update-replay
```

The build script verifies loopback isolation and enables `offline-replay`
for both Client and Demo. The replay starts with invented order IDs,
exercises a gap and confirms both final views against separate synthetic
REST fixtures. The two runs reach the same final tuples while reporting
different sets of observed executions. The transcript describes the
scripted observations. The command needs no configuration or credentials.
The default build from the published 0.1.0.0 dependencies retains the
original commands.

### Recover a missed fill over loopback

The combined script also runs the installed executable with
`--offline-stream-recovery`. To repeat this case on Linux, use the same OUT.

```sh
unshare -Urn sh -ec 'ip link set lo up
  exec "$1" --offline-stream-recovery' sh "$OUT/installed/bin/alpaca-trading-demo"
```

The Client opens two local listeners for a scripted WebSocket and HTTP.
After the initial order GET it sees a partial fill of 0.100. The stream
drops before the last execution. After resubscribing, a second GET reports
0.3000 filled at an average of 12.3400. The execution history stays
incomplete. Compare the [expected transcript](stream-recovery.txt).
This mode requires a loopback-only namespace and takes no credentials.

### Rehearse a complete paper order

The same script enables the candidate Client's `paper-submit` and
`paper-stream` flags and the Demo's `paper-lifecycle` flag. It installs
the executable and runs `--offline-paper-lifecycle` from an empty directory.
Use the script above. A standalone invocation without its isolated host
mapping and ephemeral certificate setup fails. The script starts a fresh
loopback-only Linux network and private mounts. The peer checks the paper
hostname, synthetic credentials, two stream subscriptions and all ten
HTTPS requests in order (one POST, one PATCH, seven GETs and one DELETE).

The example buys up to ten shares. Replacement requires an unfilled
original, so the first partial fill belongs to the successor. The stream
reports two shares before disconnecting. After resubscribing, REST shows
three. A second read checks the successor and its lineage before cancel.
Seven shares are still open at an 11.25 limit. The DELETE acknowledgement
leaves cancellation pending. A fourth share fills before the final GET
confirms cancellation. Six shares never filled. The position remains
four shares even though both orders are closed.

Compare the [installed result](paper-lifecycle.txt). This is one scripted
history, with no provider access or claim of complete execution history.
The default build leaves this command disabled.


## Install from source archives

This independent project is not affiliated with or endorsed by Alpaca.
See the [MIT license](LICENSE) for original project material. Use verified
0.1.0.0 source archives supplied together, with the prepared caches and
tool versions below. This procedure uses local archives. In a fresh directory
inside a loopback-only environment without credentials, set ARCHIVES to
the absolute archive directory. Check all SHA-256 values against a trusted
manifest before unpacking. Use one offline-consumer at a time.

```sh
set -eu
for pkg in alpaca-trading-api alpaca-trading-client alpaca-trading-demo; do
    mkdir "$pkg"
    tar -xzf "$ARCHIVES/$pkg-0.1.0.0.tar.gz" -C "$pkg" --strip-components=1
done
cp -R alpaca-trading-demo/examples/offline-consumer caller
echo 'packages: alpaca-trading-api alpaca-trading-client alpaca-trading-demo caller' > cabal.project
cp alpaca-trading-demo/cabal.project.freeze .
cabal build --offline all
cabal run --offline exe:offline-consumer
mkdir bin
cp "$(cabal list-bin --offline exe:alpaca-trading-demo)" bin/
bin/alpaca-trading-demo > actual.txt
cmp actual.txt alpaca-trading-demo/offline.txt
```

Keep that local binary with its notices for personal testing. Distribution
of linked software requires separate dependency and runtime review.
Keep the caller's own LICENSE when copying or packaging it separately.
Raw Haddock builds are local inspection output. They can include build
paths, third-party scripts, styles and remote resource references. Review
and stage documentation separately before sharing.

## Rebuild and verify offline

Use Linux amd64, threaded GHC 9.10.3, Stack 3.11.1 with LTS 24.67,
Hpack 0.39.6 and cabal-install 3.16.1.0. Prepare the locked caches first,
including tests. Both builds use tls 2.6.5. Cabal uses the frozen index state
2026-12-29T03:05:38Z. No external network or real keys during verification.

Before entering the isolated build environment, prepare the archive, inventory,
documentation and supervisor tools in the Demo’s verification-only Stack plan.

```sh
stack --stack-yaml stack-source-checks.yaml --system-ghc --no-install-ghc --lock-file=error-on-write build --no-copy-bins archive-inventory haddock-bundles http-types interactive-process source-archive
```

Use these 0.1.0.0 source archives. Verify the SHA-256 values independently.

| Package | SHA-256 |
| --- | --- |
| alpaca-trading-api | `f6054a1aacb9462ffc9592e3572ef75ae5f41638ddaa69f787c36f5126f8de8e` |
| alpaca-trading-client | `d39e9545ed8c0d4dafeee15b6d392799847064718838509ee90f308785b8425d` |

For development, extract as siblings named alpaca-trading-api and
alpaca-trading-client next to the Demo directory. From a clean Demo root
in a loopback-only build environment, use an absolute empty OUT directory
and a private TMPDIR, both outside the sources.

```sh
bash scripts/check-source.sh
hpack --force
cabal check
cabal sdist --ignore-project --output-directory="$OUT"
sha256sum "$OUT"/alpaca-trading-demo-0.1.0.0.tar.gz
```

Keep the independent Demo digest. Set API, CLIENT and DEMO to the absolute
archive paths and DIGEST to that recorded Demo SHA-256. In a clean environment
without credentials, run the [replay](scripts/replay.sh).

```sh
unshare -Urn bash scripts/replay.sh "$API" "$CLIENT" "$DEMO" "$DIGEST"
```

Omit the outer unshare only inside an already isolated build namespace
with only loopback and no external routes. The script verifies this,
checks the three digests on bounded copies before staging, and prints its
private evidence directory. Run it from the same Demo source tree used to
build the Demo archive so it can check Cabal's source list and exported bytes.
The published API and Client archives use their recorded release digests.
Use GNU tar, gzip, gcc, bash, patch, util-linux, iproute2, OpenSSL, cmark-gfm and Python 3.
The pinned Client launcher creates fresh network and mount namespaces,
verifies loopback and routes and mounts files-only resolution and synthetic
trust. It refuses to proceed on isolation failure. Where host sockets are
restricted, export PAPER_TEST_KERNEL pointing to a readable Debian amd64
kernel with serial, initramfs and namespace support. This requires QEMU
x86_64 TCG, cpio, BusyBox and Debian Python 3.13. The guest has no network
adapter. Never run [the peer](test/peer.py) directly.

The Python guard checks the Git index and fresh Cabal and Stack source
distributions against `.python-guard.jsonl`. The retained peer supplies
independent loopback interoperability evidence. The paper checks use the
pinned Client namespace launcher. Both installed replay scripts build a
Haskell supervisor from the verification-only Stack plan. Prepare
`interactive-process` from that plan before entering the offline namespace.
Piped checks go through the supervisor. Full-device, closed-pipe and
blocked-output checks launch the installed Demo directly. The guest launcher
stages the same supervisor beside the Demo in its initramfs.
The guard inventories the Demo's peer and package declarations. CI verifies
the Client release archive digest before using its launchers. Review the
baseline when the peer or either replay caller changes.

Replay checks Hpack parity, Cabal metadata, both 0.2 exclusions, inventory
mutations, locked Stack and offline Cabal tests with -Werror for all three
packages. The installed checks use an isolated package database and a
separately copied caller. The Demo test suite covers receipts, deadlines
and cancellation. The additional installed CLI and TLS checks are mandatory
parts of replay. They include closed and read-only standard output,
Ctrl-C during blocked writes in every mode and a full 270-second wait
with undrained receipt pipes. Stack builds
HTML and Hoogle with dependency docs disabled. Cabal Simple builds Hackage
format docs for the executable. Missing third-party interfaces can cause
link warnings. Both formats include the linked examples and scripts.

Replay stages the Stack pages in the local install documentation directory,
corrects the extra executable directory level in links and search results,
and removes dangling inherited-method links in both formats. Use the staged
Stack pages after replay. A fresh Stack build can overwrite them.
The evidence directory contains separate `-stack-docs.tar.gz` and
`-docs.tar.gz` archives and their digests in `docs.sha256`. The Stack
archive unpacks alongside the versioned dependency directories in the
Stack documentation root. The Cabal archive retains Hackage paths. Replay
checks those routes offline against the package README, Cabal sibling
pages and matching compiler docs. Neither archive redistributes dependency
docs. Replay checks both unpacked layouts and requires missing assets and
a broken sibling anchor to fail. To recheck the restored copies from the
extracted Demo root, set REPLAY to the absolute evidence directory and run

```sh
bash scripts/check-docs.sh "$REPLAY/unpacked/alpaca-trading-demo-0.1.0.0-docs" \
  "$REPLAY/unpacked/alpaca-trading-demo-0.1.0.0/alpaca-trading-demo"
```

Keep all hashes, plans, transcripts and private evidence outside the sources.

## Maintainer protocol for a future paper observation

Only after offline approval and separate authorization, a maintainer may run
the exact installed `alpaca-trading-demo --paper-read-check` once. Never in
automation or CI. Use an existing designated paper-only account. Verify key
origin privately. Syntax and account status cannot prove paper ownership.
In a clean, trusted, non-recording environment supply ALPACA_PAPER_KEY_ID and
ALPACA_PAPER_SECRET_KEY privately, then clear both afterwards. No tracing,
shell history, command-line values, files, shared credentials or memory
erasure guarantee. Both must contain only visible ASCII without spaces.
Never pass keys, IDs or URLs as arguments. Any other argument list fails.

The Client uses verified HTTPS at paper-api.alpaca.markets on port 443.
Keep the resolver, clock and system trust bundle at
`/etc/ssl/certs/ca-certificates.crt` under trusted control. One attempt per
row, at most nine sequential GETs and 270 seconds overall, including receipt
delivery and shutdown. The journey stops at 269 seconds to leave time for
a failure receipt. Each call has
30 seconds and a 32 MiB identity response limit. No proxies, redirects,
pagination, waits for quota, automatic retries or fallback hosts.

| Row | Required result or condition |
| --- | --- |
| 6 | Account |
| 15 | US clock |
| 12 | Active US equities, at least one asset |
| 13 | Asset by the first returned UUID |
| 28 | Open positions, possibly empty |
| 21 | Orders with status all and limit 1, possibly empty |
| 30 | First position by asset UUID if present |
| 24 | First order by UUID if supplied |
| 26 | Same first order by client ID if supplied, independently of row 24 |

Only use the first list entries held in memory. Revalidate each lookup.
The requested key must come back exactly. Compare common identifiers across
related results, never changing prices or status. A malformed supplied key
holds the run even if a different lookup is possible. No usable asset,
missing confirmation, mismatches and any other failures stop the check.
Known zero remaining quota holds even on the final row. Missing or invalid
per-minute counts or reset epochs confer no permission to retry.

Expect the paper label, exactly one outcome per row in table order and a
requests count of Client attempts, including failed setup where server
delivery is unknown. A verified row means typed 200. Only the last three may
say “unverified · no existing identifier”. A local block or failed attempt
leaves subsequent rows unattempted and returns nonzero. Cancellation,
incomplete output, reordered or duplicate rows invalidate the check. Never
infer success from a partial receipt. At startup the executable rejects
closed or read-only standard output before checking credentials. Both modes
flush standard output before reporting success. A write or flush error
returns nonzero without printing exception details. Ctrl-C terminates even
a blocked write without a final flush, including during offline replay or
argument errors. In paper mode a process alarm enforces the overall limit
in the same way. Require both a complete receipt and exit status zero.

Keep a separate private receipt with UTC time, paper label, exact source,
tool, executable and documentation digests, row outcomes, skip reasons,
attempt count and maintainer attestation only. Never retain identifiers,
amounts, requests, headers, raw data or exception strings. Conditional
skips require passing offline evidence and explicit signed acceptance of
each unverified lookup and all untested selections. Hold on any failure.
Recheck after drift without editing the frozen guides.

The maintainer verified all nine reads against a paper account on
29 December 2026. That observation covers the choices used for that account
at that time. The default walkthrough and automated checks use synthetic
data. Paper simulation cannot predict fills, liquidity or live performance.
The check is limited to the paper GETs listed above. Never create data to
fill a coverage gap.

## Multi-market clock walkthrough

Enable `market-clock` on both the candidate Client and Demo, using the API and Client revisions pinned in CI. The offline verification script runs the installed executable with `--offline-market-clock` inside the isolated local TLS fixture. It reads two venues at one observation time, then prints their session phases and next close in provider response order. The peer checks the single GET against the expected wire target. The walkthrough uses invented credentials and requires the isolated fixture environment.
