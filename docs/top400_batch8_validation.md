# Eighth ten-file ownership batch within ranks 1–300

The completed batch translates ten previously untranslated primary Rust sources from
`top400.txt`. Every selected rank is at most 300. The exact source maps cover
**503 production functions or required declarations**, **832 original comment tokens**,
and **13,296 production source lines**, including production sections after inline tests.

The ranking pins Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
Selection was checked against committed maps and V production files at repository
baseline `fe5516033422535c1bac22f6ef7864b0cd203ebb`. This also excluded the already
translated ranks 226, 236 and 250, whose historical `validated` status was omitted
by the coverage script, and active reservations 234 and 295.

## Results

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 221 | `crates/project/src/lsp_store/dynamic_registration.rs` | `dynamicregistration` | 17 | 27 | 15 | 3 / 1 |
| 230 | `crates/language_models/src/provider/ollama.rs` | `ollamaprovider` | 46 | 26 | 11 | 2 / 1 |
| 261 | `crates/gpui/src/style.rs` | `gpuistyle` | 40 | 327 | 11 | 2 / 1 |
| 266 | `crates/repl/src/notebook/cell.rs` | `replcell` | 91 | 26 | 19 | 5 / 2 |
| 274 | `crates/gpui/src/elements/text.rs` | `gpuitext` | 70 | 145 | 12 | 3 / 1 |
| 276 | `crates/gpui/src/scene.rs` | `gpuiscene` | 52 | 87 | 11 | 2 / 1 |
| 292 | `crates/agent_ui/src/agent_configuration/configure_context_server_modal.rs` | `contextservermodal` | 33 | 1 | 10 | 2 / 1 |
| 294 | `crates/gpui/src/text_system.rs` | `gpuitextsystem` | 78 | 184 | 8 | 4 / 1 |
| 297 | `crates/language_tools/src/highlights_tree_view.rs` | `highlightstree` | 44 | 6 | 4 | 2 / 1 |
| 298 | `crates/settings_ui/src/pages/llm_providers_page.rs` | `llmproviderspage` | 32 | 3 | 10 | 2 / 1 |
| **Total** | **10 sources** | **10 modules** | **503** | **832** | **111** | **27 / 11** |

The collective gate uses unmodified **V 0.5.3 be3d523**, source revision
`be3d523a9eab404589dd2c030fd717bd0def907b`. Earlier incremental receipts used unmodified
`7fc5ca674a0125a474fe0ad675900eb31a481c76`; upstream advanced during the work, so the
compiler was refreshed again through `scripts/update_v.sh` for the final gate.
Historical results are not compiler pins.

**All gates passed:** ten complete production builds with `-ownership -gc none
-no-skip-unused`, **111 behavior groups** normally and under **ASAN/UBSAN**,
**27 intended ownership rejections**, **11 imported positive controls** normally
and under ASAN/UBSAN, and the combined executable in both modes.

The final consuming notebook-language setter was revalidated in a separate
serialized module run. Its fresh receipt supersedes the earlier collective
module result. The combined executable was rebuilt after incorporating the
concurrent `gpuitaffy` ownership fix; its changed dependency fingerprint is
recorded in the consolidated receipt.

The combined example imports all ten modules and links every production declaration
with `-no-skip-unused`. It runs normally and under ASAN/UBSAN. It does not invoke
native adapter services. Process-wide leak detection is disabled for sanitizer runs;
exact native release counts, strong-reference counts and Weak expiry are asserted
in the focused tests.

## Production behavior preserved

| Module | Implemented source behavior |
| --- | --- |
| `dynamicregistration` | Ordered dynamic-registration stacks, static capability restoration, document selectors, capability dispatch, didChange/didSave merging, file watches and rename filters, diagnostic task replacement, semantic refresh and completion-buffer updates. |
| `ollamaprovider` | Model discovery and capability filtering, request/message conversion, thinking and reasoning settings, streaming event conversion, configuration rendering and observation, cancellation and concurrency permits. |
| `gpuistyle` | Text-style refinement and highlight combination, object fitting, color blending/fading, decoration merging, overflow masks, shadow/background/content/border paint order, debug settings and style hashing. |
| `replcell` | Markdown/code/raw cell state and serialization, kernel execution events and timings, Jupyter output conversion, focus and selection, cell controls, rendering, registry reparsing and asynchronous language initialization. |
| `gpuitext` | Text and styled-text elements, shaping and truncation decisions, final/probe measurement caching, unique/shared measurement reuse, painting, byte-index hit testing, accessibility and owning mouse/tooltip callbacks. |
| `gpuiscene` | Primitive insertion and clipping, stacking order, bounds-tree integration, sorting and batching, paint replay, animated transformations, path-tile ownership and native surface cleanup. |
| `contextservermodal` | JSONC templates and parsing, local/HTTP/OAuth configuration validation, schema and extension resolution, modal rendering/actions, rename/update ordering, authentication transitions, timeout and first-result selection. |
| `gpuitextsystem` | Font resolution and fallback caches, metrics and raster bounds, font generation invalidation, line/font/decoration splitting, wrapping limits, missing-glyph reporting and deduplication, wrapper-pool return. |
| `highlightstree` | Text/syntax/semantic highlight collection, categories and color previews, theme matching, range sorting, selection and hover, excerpt separators, filtering, rendering, 30 ms refresh scheduling and stale-result rejection. |
| `llmproviderspage` | Provider sections and configuration caching, complete form/action rendering, unsigned field parsing, model validation and capability gates, settings persistence followed by registry lookup and API-key persistence. |

## Ownership translation

The implementation follows the current [V ownership documentation](https://github.com/vlang/v/blob/master/doc/ownership.md)
and compiles with `-ownership -gc none`. Owning requests, builders, tasks and render
values move into their consumers. Shared Rust Arc/Rc relationships use real V
`sync.arc` strong and weak owners; snapshots and native handles have explicit clone
boundaries. Borrowed returns use apostrophe lifetimes where required, and imported
negative fixtures verify rejection of moved values and references escaping local owners.

Pending continuations retain the resources used after suspension. Drop releases or
cancels native operations on replacement, completion, error, early return and
abandonment. Shared interior state is guarded through synchronized cells or explicit
exclusive-borrow guards. Native release assertions cover scene rejection/clearing,
text measurement replacement and probes, provider discovery and streaming, modal
waits, provider-form saves, highlight refresh jobs and notebook cell captures.

Source review and runtime checks led to concrete corrections before completion:

- `ObjectFit::None` retains the original bounds origin.
- Optional Arc-bearing values on borrowed receivers are accessed through borrowed
  options or zero/one owning collections where the current compiler otherwise
  creates a destructive temporary.
- Explicit Drop implementations bind borrowed-return lifetimes and explicitly
  destroy their owning fields. The same local-reference escape fixtures now fail
  with the intended lifetime diagnostics.
- Owning envelopes preserve consuming primitive and callback dispatch when compiler
  inference would otherwise borrow a sum/interface value.
- The missing-glyph receiver is woken when the last reporter disappears, while
  queued reports remain available for draining and remaining reporter clones stay usable.
- Notebook render trees retain editor/Markdown/image-cache owners and typed output
  payloads; language initialization retains its subscription/task captures. The
  output ellipsis is inert, and execution counts retain the source layout nesting.
- Notebook language setters consume the owning optional Arc payload, and an
  imported move fixture rejects reusing that owner. Indexed borrowed cloning and
  scoped result cleanup prevent extra references in completed language continuations.
- Provider-form persistence waits for settings completion before acquiring the
  registered provider and writing the API key. Missing registration and keychain
  errors preserve the source error and form behavior.

These adaptations are confined to translated code and test adapters. No V compiler
source patches, downgraded compiler or historical ownership syntax were used.

## Missing dependencies

Required typed adapters make missing sibling and native functions explicit while
allowing the full translated production declarations to compile. The maps record
these boundaries per module.

| Boundary | Supplied by native/sibling integration |
| --- | --- |
| GPUI | Window and entity services, native painting, event registration, tooltip handling, editor and configuration-view creation. |
| Text | Font discovery and rasterization, platform shaping, the sibling line-layout cache and line-wrapper algorithms. |
| Language/project | LSP decoding and selector compilation, workspace/editor snapshots, language registry notifications and background execution. |
| Providers/configuration | HTTP and credentials/keychain operations, provider registry access, settings persistence, schema and extension services. |
| Notebook | Registry subscription and language futures, Markdown/image-cache creation, terminal/MIME rendering and kernel integration. |

Production decisions, state transitions, rendering branches and owning continuations
are implemented in the translated modules. Tests use controlled implementations of
these adapter contracts. Running the complete editor and exercising live native
services require the corresponding integrations.

## Reproduce

From the repository root:

```bash
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch8.py --require-complete --sanitizers --jobs 2
```

The validator prepares writable temporary directories under `build/`, records the
actual compiler version and revision, and requires an unmodified compiler checkout.
It checks ranking/source blob identities, all production ranges, every function
mapping and V symbol, and all original comment tokens. It compiles every production
declaration, executes behavior tests and positive ownership controls, and matches
actual compiler error lines for each negative ownership fixture. Repeated-destruction
runtime diagnostics fail validation even if the process returns zero.

The final receipt stores SHA-256 fingerprints for every module file. Source/comment
coverage establishes completeness of the map; behavior tests and source review
separately assess translated behavior.

## Artifacts and publication

- [Completed selection](top400_batch8_selection.json)
- [Complete execution receipt and file fingerprints](top400_batch8_validation.json)
- [Combined example](../examples/top400_batch8/main.v)
- [Reproducible validator](../scripts/validate_top400_batch8.py)
- Per-module `docs/<module>_translation.json` maps and `docs/<module>_validation.json` receipts.

Completed ports were pushed incrementally to `main`, preserving unrelated commits
from concurrent sessions. The initial selection and validator were published in
`a0697c46c0d1da7a916db036dec3b94ac63217ad`; the first eight ports were published in
`d2d7c05e4462edc71b57b2c7d8f6241cfbec4305`,
`f7f60fa87c89913a70b7b0185a6de88a12f7c1f4`,
`c984c1ecabc7dadd4015d2227b6fbcc608422716`, and
`9f3a32d2e9ec65098f25a6a3ac0a2b5846f9919f`. The text system followed in
`6279b7bd822af30d1792f2bf8401e9a899ede974`.
