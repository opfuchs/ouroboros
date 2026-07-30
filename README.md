# Ouroboros

A port and successor to **[STGraph](https://github.com/lmari/stgraph)** — a tool
for building and running models of dynamical systems using the state-variable
approach of Systems Theory.

The original is a Java/Swing desktop application by Luca Mari (LIUC), used for
two decades to teach Systems Theory and Dynamical Systems Design. This project
rebuilds it as a **Rust simulation core** with **native, Python, and WebAssembly
bindings**, plus a **browser-based editor** — so it runs with zero install for
students, and embeds in real pipelines for professional use.

> **Status: pre-M0.** Nothing is implemented yet. The plan is in
> **[PORT_PROPOSAL.md](PORT_PROPOSAL.md)** — read that first.

## Why

The original is ~180k LOC of Java, of which **68% is vendored 2000s-era
dependencies** (including 55k lines of Swing look-and-feel). The actual product
— a node/edge model, an expression language, a stepping engine, and a
diagram-plus-dashboard UI — is a fraction of that, and none of it needs to be
tied to a desktop JVM.

The port also fixes a real correctness wart: the original implements
Runge–Kutta by re-running the whole graph 3–5 times behind a global phase flag,
with `integral()` keeping hidden per-call-site buffers. Compiling to an
**explicit state vector** makes the model a proper `y' = f(t, y, u)`, which
makes solvers swappable and turns the existing `interrupts` feature into real
event detection. See PORT_PROPOSAL.md §4.5.

## Planned shape

```
crates/
  stgraph-core/     engine: parser, compiler, VM, tensors, builtins, solvers
  stgraph-io/       .stg / .stz / .stf readers, canonical JSON
  stgraph-cli/      native binary: run, sweep, validate, convert
  stgraph-wasm/     wasm-bindgen bindings + shared-memory value protocol
  stgraph-py/       PyO3 bindings, zero-copy numpy results
packages/
  ui/               React components: canvas, widgets, charts
  app/              Vite SPA — static hosting, no server required
conformance/        golden traces + extracted spec  (produced by M0)
oracle/             instrumented Java harness       (M0)
```

## Getting the upstream reference

The upstream source is **not vendored here**. It is a read-only reference,
pinned to one exact revision because the conformance traces are generated from
it:

```sh
./scripts/fetch-upstream.sh
export STGRAPH_UPSTREAM="$HOME/Projects/stgraph-upstream"
```

See [NOTICE.md](NOTICE.md) for the pin and why it is load-bearing.

## Roadmap

| Phase | What | Gate |
|---|---|---|
| **M0** | Instrument the Java original; extract a written semantics spec and a language-agnostic conformance suite | 156 models traced |
| **M1** | Rust core against the spec | **156/156 traces match** |
| **M1.5** | CLI + PyO3 + WASM bindings | `import stgraph` works in a notebook |
| **M2** | Browser editor | corpus opens and runs |
| **M3** | Parity polish: i18n, samples gallery, share links, PWA | — |
| **M4** | Professional features — units, calibration, sensitivity analysis | — |

## License

**GPL-2.0**, inherited from STGraph — see [LICENSE](LICENSE).

This is a derivative work. Attribution, provenance, and the relationship to the
upstream project are documented in [NOTICE.md](NOTICE.md).
