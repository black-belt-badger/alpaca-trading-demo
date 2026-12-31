# Source and synthetic inventory

Prepared by the Demo implementation team on 2026-12-29.
All examples and tests were written for this package from the
public contracts of the two pinned packages and the Trading v2 schema
(OpenAPI 3.1.2, API 2.0.1, reference date 2026-12-29). No captured
payloads, published examples, user data or real credentials.
Original Demo material, including the transcript and synthetic examples,
is covered by the [MIT license](LICENSE). External specifications and
tools retain their own terms.

Walkthrough.hs contains invented inline JSON and requests. Main in the
standalone caller links the typed paper operation. The transcript derives
from the pure examples. Test inputs, identities, error strings, dummy keys
and expected projections in the test directory are invented independently
of any account. The order-update replay transcript uses the Client's invented order fixtures.
The combined build script also checks refusal of an extra origin argument.
Certificates and temporary mock package metadata are
generated during tests. No generated keys are distributed.

Build configuration follows the pinned Client project, including its
Stack lock and Cabal freeze. Hpack generates both Cabal files. Archive
verification uses the Client archive's own isolation and install scripts.
All other package sources and guides are authored for this Demo. The list
covers each enclosing file in the distribution except this ledger itself.
The Git checkout also has an ignore file and CI workflow outside the package.
Run bash scripts/check-source.sh in a clean root to check it.

```
ecb2a46288796c448c3bef935d4cf57e631756d73633c5ef7e585edcf98d7059  .python-guard.jsonl
80c099a95673f012af2efb8b566ff496ee5a3c5fd7a6015e3a59f365b2c3815d  CHANGELOG.md
641c94baeee17d7120a620615e62694956f98dbe43f5f0ddfcfb1fa000ec1200  GUIDE.md
f4cdd6f91a7c824d17f86df0009df2f1d31fb073404b8ae7c2939740c56daef8  LICENSE
f0be3e1d46f59180769f14a8feb5bd36823a7fef764deb325433e9df4fcaf8a5  README.md
92a94390d7e8c215be4715b5af10dc0dc6109e1cba4b2bc8c4642e80265bcf43  alpaca-trading-demo.cabal
0eb72deaaa6e8c42a293474f91f849b9884e5bd0c2496ff949a7aa7967560b1f  app/Main.hs
834277996403c905e3cffabff2a2bba62a542961d72de929f590af8b96a26fc0  app/stdout.c
56d5ccdd957a8bb8cd722c2a1fb531311ff65b7e1adbfa805075d9a53976cd0a  cabal.project
018e30722e946028e17d983da87a57b9b598e526f7917c925e5cf2e76452897e  cabal.project.freeze
f4cdd6f91a7c824d17f86df0009df2f1d31fb073404b8ae7c2939740c56daef8  examples/offline-consumer/LICENSE
a5f2d199a3f0d16b7c5bf29b75f826d1ca639f7950bc0939bec1ad6ea54e9f74  examples/offline-consumer/app/Main.hs
a1ec6d0bdcb33d90194c791dbda5d547be51d2a02e056dfca35fcaedea189c50  examples/offline-consumer/offline-consumer.cabal
af15268332204297a6f3cf12924c82635b8c62a6c69f3b66ddf8106ededee310  examples/offline-consumer/package.yaml
c454adb85b0b4bc6f99795a02c67d6a0934f0f6ced642ce88d72dd70eb7f940e  examples/offline-consumer/src/Walkthrough.hs
fa194a5620a1a9d3879e0ea93fe658b0eb568060ce0ff2981733400aff2643db  offline.txt
3d524b644bfc1a3dadb691ffcc09c9e27ec582b494e40bef71cbbc3d58a46617  order-update-replay.txt
e45fe0bc1b10100cad7459172d19b682878f6e4928cb5a5c013852a2064915cf  package.yaml
83c97c7e30399b095245c24c8e5e566a91336ac2aa9836f81faf14a52ee8fa00  scripts/Documentation.hs
73282eaac70ce217d12e5f1900f2c3165b30ccf46f731da14ece729766fb6032  scripts/Inventory.hs
8f16769c0d2846db350dff7ca9f6d5b1e0618204c98625d1113d9dafa2b0d340  scripts/check-docs.sh
ea80ffc9c3df3a9e99cef0883c70452add1828113295a77ad6e8ed029484e188  scripts/check-python.sh
10110de457307eb2bb9a8bfde59bd9b37d93216048bc04ef8de45e3b6fbd49b5  scripts/check-source.sh
10c7661409bb79b7300d475b90b6cc1ed78e22d19df269eaa20b5a7f6f31634f  scripts/docs.sh
7d1237ed0ee6c09d19b477f415c3a9d9250c03377116326883258b690f424a1c  scripts/install.sh
60794543b17ad72966da4bb747f2d2cb087d1d70551cc185035a7bd4356ed8ce  scripts/negative.sh
2883edebf4b1cb1afc90e9dfa0dc7fca674dc4131a835353d61219d76bdec678  scripts/order-update-replay.sh
40a7615736b1fe7879c70e2e493c291bee9cdbde1f53f0f8f3532a362e034b90  scripts/replay.sh
96a9d61f0a2ff435952a0162f52f27417378f220747fb76934cf840920412e51  src/Check.hs
581337308b740d4d8fc8b65f6168d3e80fadf3d6bbccdca37ec44a9bd5b38668  src/Receipt.hs
38fba933ab74a8e3a5db7782137c1723fcea89e73cdb9b0f6cb80fb2e7c40994  stack-source-checks.yaml
66a8d49e8e272ab1b904859b5b3c39a2f936e008985b1bfe27da98f4d7aaeaff  stack-source-checks.yaml.lock
5932af7b4a533fcb0a3a389fdbc133d9bad51b144ccdf930777c2a374831382b  stack.yaml
ced42d412dd6827e10731054470aa651dc51a5498b857bb49241d523bd7fa8ab  stack.yaml.lock
dc51c48c4e1891556498cf972a20267a00df78839b5606389a294b1853aab145  stream-recovery.txt
919d8803d757f26da8ae9e67c60a50e4fa534fa938347364d209d3c5921ef959  test/Main.hs
f584690137f0943ae5afd5fc721a6da09b4d4bfc5fce11791a3ed691c6138f2a  test/Offline.hs
a7db7274e29bdb5a21fe7acd594fb1a937ea5dc7ce0c18c59a55bd940bbfb678  test/peer.py
4c9fb09232e5b6f2b2ed8be6f533480751e76754cc29fe749491c7ce9deb45ac  test/sentinel.c
```
