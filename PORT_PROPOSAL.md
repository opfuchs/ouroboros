# STGraph Successor — Port Proposal

**Status:** draft for review
**Decision made:** Rust core, multi-target bindings. See [Decision](#decision).

---

## 1. What we're porting

STGraph (Luca Mari, LIUC, 2004–2025, GPL-2.0) lets you build and run models of
dynamical systems using the state-variable approach: a diagram of typed nodes,
each carrying expressions, stepped forward in time.

### Repository survey

180k LOC of Java across 685 files — but **68% of it is vendored dependencies**
that evaporate in this port:

| Vendored module | LOC | What it is | Replaced by |
|---|---|---|---|
| `steel` | 55k | a Swing look-and-feel | a stylesheet |
| `jgraph` | 31k | JGraph 5 diagram canvas | React Flow |
| `myjep` | 15k | forked JEP 2.4 parser (2151-line JavaCC grammar) | our parser |
| `ekit` | 9.4k | Swing HTML editor | — |
| `surfaceplotter` | 6.7k | 3D surface plots | plotly/three (low priority) |
| `trident` | 4.5k | animation library | CSS |
| `stgraphdoc` | 1.2k | doc generator | — |

**STGraph proper is 57k LOC**, itself sharply split:

- **Semantics — must port faithfully (~15–18k):** `STGraphExec` (stepping
  engine), `STInterpreter`, `fun/` (~60 builtins + ~20 operators), `fun/utils/`
  (4k of CERN Colt statistics), the node model, `STGraphChecker`.
- **Swing — discard (~40k):** 84 action classes, 40 widget classes
  (12 widgets × model/dialog/view), dialogs, and `STGraphImpl` (2929 lines with
  model and view fused together).

### Formats

- `.stg` — plain XML, flat `<head>/<nodes>/<edges>/<texts>` structure. Easy.
- `.stz` — the above, zipped.
- `.stf` — Java Properties-XML holding function libraries **written in
  STGraph's own expression language**. 25 functions (`mean`, `median`, `slope`,
  `correl`, `kurtosis`, `matrix`, `filter`, …) port for *free* — a correct
  expression engine runs them unchanged. The language is already half
  self-hosting.

### The corpus — our single greatest asset

**131 sample models + 25 regression models + `STTester` with hardcoded golden
values.** A ready-made conformance suite. The entire port is built around it.

Measured usage across the 131 samples:

```
functions   if 334 · array 231 · rand 97 · max 71 · randInt 69 · integral 66
            min 51 · poisson 36 · int 31 · mean 31 · transpose 26 · set 25 ...
widgets     Chart 86 · Slider 47 · DataTable 47 · MatrixViewer 19
            ToggleButton 15 · InputTable 10 · Gauge 2 · FourButton 2
solvers     Euler 128 · RK23 3 · RK2 (regression set only)
other       interrupts 11 · submodels 4 samples / 25 regression models
            batchSteps > 1: 0 models
```

Five widgets cover ~95% of real usage. Euler covers ~98%. That's the MVP
boundary, handed to us by the data.

Model sizes:

```
                nodes   steps    node-evals/run
median             8      100          1,200
p90               17    2,700         26,000
max               41  100,000        700,000     ← heaviest of all 131
```

---

## 2. Decision

**A Rust core with multi-target bindings (native CLI, PyO3, WASM), plus a
TypeScript/React browser application.**

### Why Rust, stated honestly

The deciding factor is **reach, not speed.**

At measured scale the performance argument is weak: the heaviest model in the
corpus is ~700k node-evaluations, and the original ships `simulationDelay=1ms`
with `stepsBeforePause=10` — the app deliberately throttles so students can
*watch* the system evolve. The render loop, not arithmetic, is the bottleneck.

What actually justifies Rust: the professional product must run **outside the
browser** — embedded in Python pipelines, notebooks, servers, and native
builds. One Rust core serves browser (WASM), CLI, Python (PyO3), and future
R/native bindings from a single implementation. A TypeScript core would serve
browser + Node and require a second implementation for everything else.

Secondary benefits, real but not decisive: predictable memory for long value
histories, no GC jitter in the animation loop, precise control over float
determinism, and `rayon` for parameter sweeps.

### What this costs, stated equally honestly

- **M1 is ~40% longer** than the TypeScript equivalent. The student-facing tool
  ships roughly a quarter later.
- **The evaluation context fights the borrow checker** if designed naively. The
  original leans on global mutable state — `STGraph.getSTC().getCurrentlyComputedNode()`
  is consulted from *inside* function implementations. Mitigated by threading an
  explicit `EvalCtx` from day one (§4.2), decided now rather than discovered later.
- **The WASM boundary needs deliberate design.** Per-step, per-node value
  marshalling at 60fps with heterogeneous values. Mitigated by the shared-memory
  protocol in §5.
- **Staffing:** requires someone comfortable in Rust for the core.

Partial compensation: the CLI and Python bindings land in **M1.5 for ~1–2
weeks**, which means the professional story is demoable *before* the graphical
editor exists.

---

## 3. The prerequisite nobody can skip: M0

**The dominant risk in this project is semantic archaeology, not performance.**

The expression grammar is 2151 lines of JavaCC with real oddities. `integral()`
carries hidden per-call-site buffers keyed by a static index — with a `//TODO`
at `fun/Integral.java:129` admitting it breaks when `integral()` appears inside
an `if()` whose branch flips between RK phases. Submodel input-saturation
semantics needed 25 dedicated regression models to pin down; the author was
clearly fighting it.

**Nobody currently knows what the semantics are in written form.** They exist
only as executable Java.

So M0 is not "dump some traces." M0 is **semantics extraction**:

1. Get the Java original compiling. No build file exists — Eclipse `.classpath`
   plus jars in `lib/`; a ~30-line Gradle file fixes it.
2. Instrument it to emit, per model, not just per-step values but the *resolved
   structures*: computed evaluation order, every `integral()` call site with its
   buffer identity, submodel input bindings, the exact RK phase protocol.
3. **Patch `Math.random()` → a seeded LCG.** Only reached from `Rand`,
   `RandInt`, `Uniform`, and the Colt distributions. Do the same in the port.
   This makes the 97 models using `rand()` reproducible and diff-testable —
   something the original never was.
4. Generate traces for all 156 models.

**Deliverables:** a written semantics specification, and a
**language-agnostic conformance suite** — JSONL in, JSONL out — that validates
any implementation in any language.

With that in hand, M1 is implementing a spec rather than reverse-engineering
under a borrow checker. This is what de-risks the Rust choice.

---

## 4. Core architecture

### 4.1 Layout

```
crates/
  stgraph-core/     engine: ast, parser, compiler, vm, tensor, builtins, solvers
  stgraph-io/       .stg / .stz / .stf readers, canonical JSON writer
  stgraph-cli/      native binary: run, sweep, validate, convert
  stgraph-wasm/     wasm-bindgen bindings + shared-memory value protocol
  stgraph-py/       PyO3 bindings, numpy zero-copy results
packages/
  ui/               React components: canvas, widgets, charts
  app/              Vite SPA — static hosting, no server required
conformance/        golden traces + written spec (produced by M0)
oracle/             instrumented Java (M0), archived once M1 passes
```

`stgraph-core` has no I/O, no UI, no platform dependencies. Everything else
depends on it; it depends on nothing.

### 4.2 Explicit evaluation context

No globals. Every builtin receives context explicitly:

```rust
pub struct EvalCtx<'a> {
    pub node: NodeId,              // replaces getCurrentlyComputedNode()
    pub phase: IntegrationPhase,
    pub time: f64,
    pub state: &'a mut StateVec,
    pub rng: &'a mut Rng,          // seeded, reproducible
    pub arena: &'a Arena,          // reset per step
}

type Builtin = fn(&mut EvalCtx, &[Value]) -> Result<Value, EvalError>;
```

This is the single most important design decision for making the port
tractable in Rust. Decided now, on purpose.

### 4.3 Values and allocation

```rust
enum Value {
    Scalar(f64),
    Tensor(TensorRef),   // flat &[f64] + shape, arena-allocated
    Str(StrRef),
    Err(ErrorCode),      // errors are values — the original pushes them on the stack
}
```

Values are **arena-allocated and reset per step.** They don't outlive a step
except in recorded history, which is copied out explicitly. This avoids
refcounting entirely in the hot path and keeps `Value` small — nearly all
values are scalars.

### 4.4 Compile, don't tree-walk

Compile each node's expressions to a **flat instruction sequence** (`Vec<Op>`),
not boxed closures. Flat bytecode is cache-friendly, avoids indirect calls,
and — importantly — is **serializable**, so a compiled model is data that can
cross the WASM boundary or be cached.

### 4.5 Explicit state vector — the correctness upgrade

The original implements Runge-Kutta by **re-running the entire graph 3 or 5
times** with a global `integrationPhase` flag, while `integral()` secretly
buffers values in a per-call-site array keyed by a static index. It works,
mostly; see the `//TODO` above.

Instead: **at compile time, give every `integral()` call site a stable slot in
an explicit state vector.** The model then *is*

```
y' = f(t, y, u)        continuous states (integral-defined)
x⁺ = g(t, x, u)        discrete states (plain transition expressions)
```

Consequences:

- Solvers become ordinary and swappable: Euler, RK4, adaptive RK45
  (Dormand–Prince), implicit methods for stiff systems later.
- `interrupts` (11 models) becomes proper **event detection with root-finding**
  instead of per-step polling.
- `integral()` inside a conditional is well-defined: the branch selects which
  derivative is active, or zero.

This is most of the "professionally useful" step obtained as a side effect of
porting cleanly.

**Guard:** ship a `--compat=legacy` fixed-step mode reproducing the original
stepping exactly, so existing models never silently change their numbers.

### 4.6 Determinism

Seeded RNG (PCG or xoshiro) in the core. The seed is part of the run
configuration and is recorded in results. Reproducibility is a professional
requirement, and it's what makes stochastic models diff-testable at all.

---

## 5. The WASM boundary protocol

The UI wants every node's value every step — `GRAPH.SHOWNODEVALUES=true` is the
default, and the corpus has 86 chart widgets, 47 data tables, 19 matrix
viewers. This is the design that has to be right:

- **Setup:** compiled model + run config serialized across once.
- **Scalars (the common case):** core writes into a `Float64Array` view over
  WASM linear memory at a fixed layout (node index → slot). JS reads zero-copy.
  No per-step marshalling.
- **Tensors:** written to a separate arena with an offset/length table; JS
  creates subarray views on demand, only for *visible* MatrixViewer/DataTable
  widgets.
- **Strings and errors:** rare. A small ring buffer of
  `(node_id, kind, offset, len)`, decoded by JS only when non-empty.
- **Editor diagnostics:** parse/compile returns a serialized diagnostics list.
  Microseconds for a 100-character expression — LSPs do far more across a
  process boundary.

**Note on parallelism in-browser:** WASM threads need `SharedArrayBuffer`,
which requires COOP/COEP headers that GitHub Pages cannot set. Since sweeps are
embarrassingly parallel with no shared state, use **independent WASM instances
per worker** with message-passed results. Sidesteps the issue entirely and
keeps static hosting viable.

---

## 6. Browser application

- **Diagram canvas:** `@xyflow/react` (React Flow) — the direct JGraph
  replacement. Custom node renderers, edges, pan/zoom/marquee, MIT.
- **Charts:** `uPlot` — tiny, built for streaming time series, which is exactly
  what a live simulation needs.
- **State:** Zustand + Immer with an explicit command stack. The original has
  Undo/Redo; make it first-class rather than bolted on.
- **Persistence:** File System Access API with download/upload fallback, plus
  share-by-URL (a 7KB model compresses comfortably into a fragment). No server
  required, ever, for the educational case.
- **Widget priority:** Chart, Slider, DataTable, MatrixViewer, ToggleButton
  first — ~95% of corpus usage.

Note that edges in STGraph are **user-drawn annotations validated against
expression-derived dependencies** (`STGraphChecker.checkConnections`), not the
dependency graph itself. The editor must preserve that distinction — it's
pedagogically the point.

---

## 7. Formats

- **Import `.stg` / `.stz` / `.stf` forever, losslessly.** 131 samples plus
  whatever users have.
- **Canonical new format: JSON, versioned schema.**
- **Later, worth doing:** a diffable text projection so models can be
  code-reviewed and version-controlled. Genuine professional feature — model
  review is a real team blocker in this space.

---

## 8. Phasing

| Phase | Duration | Content | Gate |
|---|---|---|---|
| **M0** | 2–3 wk | Java oracle, instrumented for structure. Seeded RNG. **Written spec + language-agnostic conformance suite.** | 156 models traced |
| **M1** | 6–9 wk | Rust core: parser, compiler, VM, tensors, ~60 builtins, Colt stats, submodels, solvers, `.stg` import | **156/156 traces match** |
| **M1.5** | 1–2 wk | CLI + PyO3 + WASM bindings | `import stgraph` works in a notebook |
| **M2** | 5–7 wk | Editor: canvas, expression editor with live validation, run controls, 5 widgets | Corpus opens and runs in-browser |
| **M3** | 2–3 wk | Parity polish: i18n (en/it `.properties` already exist), samples gallery, share links, PWA | — |
| **M4** | — | Professional features — separate planning cycle |

Float comparison uses tolerance, not equality: Java's `Math.pow`/`exp` and
Rust's libm may differ in the last ulp.

---

## 9. Risks

| Risk | Mitigation |
|---|---|
| Grammar corners: Python-style list selectors, `{...}` defined subexpressions, `$0`/`$i`/`$a0`/`$numArgs` dummy vars, metacharacters `#` `##` `@` `` ` `` `~` | First M1 gate is "parse every expression in all 156 models" |
| Submodel input-saturation semantics | Prioritize the 25 regression models over the 131 samples — that's where the author encoded the hard cases |
| Borrow-checker friction on evaluation context | `EvalCtx` design fixed up front (§4.2) |
| WASM boundary cost | Shared-memory protocol specified up front (§5) |
| Colt statistics (4k LOC) | Direct-port for bit-comparability in M1; consider `statrs` afterward |
| Student tool ships later than a TS build would | CLI + notebook path usable at M1.5 — demoable product earlier, just not graphical |
| Rust staffing | Open question — see §10 |

### Licensing and upstream

STGraph is **GPL-2.0**, so this port is a derivative work and inherits it.

More importantly: **Luca Mari is active** — 2025 commits, `AUTHOR = "Luca Mari,
2004-2025"`. Worth reaching out before we're deep in. His blessing affects
whether this gets adopted in the LIUC courses it was built for, and he holds
the `.odt` documentation as source material. This is a relationship question,
not just a legal one.

---

## 10. Open questions

1. **Rust staffing** — who writes the core?
2. **Fidelity bar** — bug-for-bug compatible, or "same models, better
   semantics"? Recommendation: improved default + `--compat=legacy`.
3. **Feature scope** — what happens to Excel import (`readFromXLS`, 13 models),
   the Spacebrew/WebSocket remote-control feature, and the web-publishing
   dialogs (`STWebDialog`, 1021 lines)? Recommendation: generic CSV/XLSX
   import, drop Spacebrew, rethink web-publishing from scratch now that the
   whole app is the web.
4. **Upstream relationship** — fork and diverge, or collaborate?
5. **Python API shape** — what does the notebook story look like concretely?
   Straw man:
   ```python
   import stgraph
   m = stgraph.load("lotka_volterra.stg")
   r = m.run(steps=1000, seed=42)
   df = r.to_pandas()
   sweep = m.sweep({"alpha": np.linspace(0.1, 2.0, 500)}, parallel=True)
   ```

---

*Working codename: **Ouroboros** — feedback loops, eats its own tail, and the
function library is already written in its own language.*
