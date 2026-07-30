# Attribution and provenance

This project (**Ouroboros**) is a **derivative work** of **STGraph**, and is
therefore distributed under the **GNU General Public License, version 2** —
the same license as the original. See [`LICENSE`](LICENSE).

## Original work

**STGraph** — "a software system for creating, editing, and executing models of
dynamical systems according to the state-variable approach to Systems Theory"

- Author: **Luca Mari**, Università Cattaneo – LIUC, Castellanza, Italy
- Copyright: 2004–2025, Luca Mari
- Upstream: <https://github.com/lmari/stgraph>
- Project site: <https://lmari.github.io/stgraph>
- License: GNU GPL 2.0

STGraph credits Giuseppe Catalfamo and Sara Sterlocchi as critical users, and
Francesco Bertolotti for developing several example models. Many LIUC students
contributed suggestions and bug reports.

## Pinned reference revision

All semantic analysis, the extracted specification, and the golden conformance
traces in this repository are derived from **exactly** this upstream revision:

```
commit  4e65fd1eca06501bdf48748e5d793c54085a2134
date    2025-11-24 11:18:32 +0100
subject readme updates
branch  main
```

**This pin is load-bearing.** The conformance suite is generated *from* this
source. Regenerating traces against a different upstream revision would
silently change the golden data and invalidate the port's correctness gate. If
the pin is ever moved, every trace must be regenerated and the diff reviewed.

The upstream source is **not vendored into this repository**. Fetch it with:

```sh
./scripts/fetch-upstream.sh
```

which clones it to `~/Projects/stgraph-upstream` (override with
`$STGRAPH_UPSTREAM`) and checks out the pinned commit.

## Derived material

Beyond source code, this project derives from upstream:

- **Sample models** (131 `.stg` files) and **regression models** (25 files) —
  used as the conformance corpus.
- **Function libraries** (`fun_lib/*.stf`) — 25 functions written in STGraph's
  own expression language.
- **Model libraries** (`mod_lib/`) — reusable submodels.
- **Documentation** (`docs/`) — conceptual and operational guides, in English
  and Italian.
- **Interface strings** (`*.properties`) — the existing en/it localizations.

All of the above are GPL-2.0 material by Luca Mari and collaborators.

## Third-party libraries in the original

The upstream distribution bundles several open-source libraries under their own
licenses — JGraph, JEP, ekit, Steel, Trident, SurfacePlotter, NanoXML, JXL,
Spring, and others. See `licenses/` in the upstream tree.

**None of these are carried into this port.** The Rust core and TypeScript
application depend on none of them; they are replaced by contemporary
equivalents or by first-party implementations.

## Relationship to upstream

The original author remains active (commits through 2025). This port is
undertaken in a spirit of continuation, not competition. Contact with the
upstream author is an explicit early milestone — see `PORT_PROPOSAL.md` §9.
