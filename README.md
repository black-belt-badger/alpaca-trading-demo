# alpaca-trading-demo

Published on [Hackage][release] under the MIT license. The first commit
(`18bbfe2e26fb2670bbbe7b9b071efaffa7ea4455`) contains the files from the original
source archive. Its SHA-256 is `b3608dcc1d88cfc208e46d335b444e2dde913201f559195e7b06226ddf3c6e21`.
The Git checkout also includes post-release maintenance and CI.

[release]: https://hackage.haskell.org/package/alpaca-trading-demo-0.1.0.0

Run `alpaca-trading-demo` with no arguments. The installed executable builds
nine typed reads, checks synthetic responses and prints the transcript in
[offline.txt](offline.txt). It needs no credentials, files or connection.

The unreleased candidate also rehearses a paper order from submission through
cancellation with a synthetic TLS peer. See the [isolated build instructions](GUIDE.md)
and [expected result](paper-lifecycle.txt). This mode is disabled by default.

Read [GUIDE.md](GUIDE.md) for the walkthrough and build instructions. To use the
same packages in another application, see the standalone caller in
[examples/offline-consumer/app/Main.hs](examples/offline-consumer/app/Main.hs) and its pure examples in
[examples/offline-consumer/src/Walkthrough.hs](examples/offline-consumer/src/Walkthrough.hs).

The maintainer verified all nine reads against a paper account on 29 December 2026.
The default walkthrough uses synthetic data. No live trading is supported.
See [FIXTURES.md](FIXTURES.md) for the source inventory, [CHANGELOG.md](CHANGELOG.md) for changes
and [LICENSE](LICENSE) for the MIT terms.

## License and scope

The MIT license in [LICENSE](LICENSE) covers original project code, documentation,
examples and synthetic tests. Keep the notice with copies. Dependencies,
tools and third-party assets retain their own terms. This independent
project is not affiliated with or endorsed by Alpaca. Names and protocol
identifiers describe interoperability. No trademark rights, data access
or account permissions are granted.

[Walkthrough documentation][walk]

[walk]: https://hackage.haskell.org/package/alpaca-trading-demo-0.1.0.0/docs/alpaca-trading-demo/Walkthrough.html

The [multi-market clock walkthrough](market-clock.txt) uses the candidate API and Client to read two synthetic market sessions over local HTTPS. See the [build guide](GUIDE.md).
