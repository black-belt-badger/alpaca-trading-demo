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
Run python3 -I scripts/inventory.py in a clean root to check it.

```
80c099a95673f012af2efb8b566ff496ee5a3c5fd7a6015e3a59f365b2c3815d  CHANGELOG.md
37d51b6400d73ded226145041718128fe9167169d1cfd6adae2d5aa3e749122c  GUIDE.md
f4cdd6f91a7c824d17f86df0009df2f1d31fb073404b8ae7c2939740c56daef8  LICENSE
f0be3e1d46f59180769f14a8feb5bd36823a7fef764deb325433e9df4fcaf8a5  README.md
9e874baad2e72fb3d7616586e119f8431b74257c3932ce06895965341754297b  alpaca-trading-demo.cabal
6409ac99a4be5b48f415dcfd7c483c21b85b521a1ba3edb5580c31915381674a  app/Main.hs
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
727d3d5b7fdd08b649770c84894df4693c1e948928075b34b037979b42a443f6  package.yaml
8ae97071ef76ccd6cf89f7e67fe0d57d70b32751ad414d2036c7b4594b6d689d  scripts/docs.py
c1668ea456c41e9c75d76c5fba715cb6019a7ec752365ff12c7f475d20c24a42  scripts/docs.sh
64ce4e0e8e5cd70d6aae4520f47b79d2e68992d482aee7ae861b0ae5d711e3d8  scripts/install.sh
1d7142f8ccc6c4e81c0f5cae5a16cdcafad85af4857058ddf6209165e272cd82  scripts/inventory.py
61e2bb7e8a16d2dce3e61b65b56ffdf6830ca4b12dcebcbb96cfa65a8812a2ae  scripts/negative.sh
5292f931a1875c8d4b0cd93b905d6884b790b5a9953427a70f4024c39075e5f7  scripts/order-update-replay.sh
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
