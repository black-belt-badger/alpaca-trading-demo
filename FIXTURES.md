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
of any account. Certificates and temporary mock package metadata are
generated during tests. No generated keys are distributed.

Build configuration follows the pinned Client project, including its
Stack lock and Cabal freeze. Hpack generates both Cabal files. Archive
verification uses the Client archive's own isolation and install scripts.
All other package sources and guides are authored for this Demo. The list
covers each enclosing file in the distribution except this ledger itself.
Run python3 -I scripts/inventory.py in a clean root to check it.

```
62f4493d964cc73af4247136795bf942a5012347448d520ee632c87a291cfcae  CHANGELOG.md
b9508ab419d0a5b0be8ff0e2f5fbcd462d84d15ca3d7e0671ed6d94caa704162  GUIDE.md
f4cdd6f91a7c824d17f86df0009df2f1d31fb073404b8ae7c2939740c56daef8  LICENSE
f92a963314942cbffbd0af8161aaeb8610346f813d1efcef5bbfdbe8019d0007  README.md
db5837c71aaa0ff591fbea074e306eed580c828874cf987624c645420381ae08  alpaca-trading-demo.cabal
982c6c7c6b8d5d51d4de948b020f99781e9314ac08b7ecc62606529009bb56af  app/Main.hs
834277996403c905e3cffabff2a2bba62a542961d72de929f590af8b96a26fc0  app/stdout.c
56d5ccdd957a8bb8cd722c2a1fb531311ff65b7e1adbfa805075d9a53976cd0a  cabal.project
018e30722e946028e17d983da87a57b9b598e526f7917c925e5cf2e76452897e  cabal.project.freeze
f4cdd6f91a7c824d17f86df0009df2f1d31fb073404b8ae7c2939740c56daef8  examples/offline-consumer/LICENSE
a5f2d199a3f0d16b7c5bf29b75f826d1ca639f7950bc0939bec1ad6ea54e9f74  examples/offline-consumer/app/Main.hs
a1ec6d0bdcb33d90194c791dbda5d547be51d2a02e056dfca35fcaedea189c50  examples/offline-consumer/offline-consumer.cabal
af15268332204297a6f3cf12924c82635b8c62a6c69f3b66ddf8106ededee310  examples/offline-consumer/package.yaml
c454adb85b0b4bc6f99795a02c67d6a0934f0f6ced642ce88d72dd70eb7f940e  examples/offline-consumer/src/Walkthrough.hs
fa194a5620a1a9d3879e0ea93fe658b0eb568060ce0ff2981733400aff2643db  offline.txt
a13054acbf1e04b72e65c295aedb187417e7043da1386c9ee881350f53c70037  package.yaml
8ae97071ef76ccd6cf89f7e67fe0d57d70b32751ad414d2036c7b4594b6d689d  scripts/docs.py
c1668ea456c41e9c75d76c5fba715cb6019a7ec752365ff12c7f475d20c24a42  scripts/docs.sh
64ce4e0e8e5cd70d6aae4520f47b79d2e68992d482aee7ae861b0ae5d711e3d8  scripts/install.sh
06892331fd8fb373cc1e517b4c17b337ccb61ecfa713bb87c34480577d7d6bbc  scripts/inventory.py
61e2bb7e8a16d2dce3e61b65b56ffdf6830ca4b12dcebcbb96cfa65a8812a2ae  scripts/negative.sh
2a5c0216db03922e1e1d7f96f0466f033afa21344e249794783ec340f6837efc  scripts/replay.sh
96a9d61f0a2ff435952a0162f52f27417378f220747fb76934cf840920412e51  src/Check.hs
581337308b740d4d8fc8b65f6168d3e80fadf3d6bbccdca37ec44a9bd5b38668  src/Receipt.hs
5932af7b4a533fcb0a3a389fdbc133d9bad51b144ccdf930777c2a374831382b  stack.yaml
ced42d412dd6827e10731054470aa651dc51a5498b857bb49241d523bd7fa8ab  stack.yaml.lock
919d8803d757f26da8ae9e67c60a50e4fa534fa938347364d209d3c5921ef959  test/Main.hs
f49d41a2b2f5fcbbfc6a31d042737e136052764b5d9bf9c276ae12e5f91ce5bd  test/offline.py
a7db7274e29bdb5a21fe7acd594fb1a937ea5dc7ce0c18c59a55bd940bbfb678  test/peer.py
4c9fb09232e5b6f2b2ed8be6f533480751e76754cc29fe749491c7ce9deb45ac  test/sentinel.c
```
