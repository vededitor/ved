# Agent session configuration options

This module translates all 46 production functions and all 7 production comments from `crates/agent_ui/src/config_options.rs`, rank 126 in `top 200.txt`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Inline Rust tests are excluded from the production inventory. `agentconfigoptions_translation_map.json` maps each source function to its V implementation. Original comment text is retained next to the logic and in `source_comments.v`.

## Implemented behavior

The port implements toolbar category eligibility and first-match partitioning; the reversed read-only display; response controls; picker toggling and rebuilding; category cycling with toolbar preference, current-value wraparound and favorite-only selection; live overflow menus; boolean toggles; grouped select flattening; duplicate favorite presentation and group separators; search candidate construction; live value validation; selected-index clamping; picker descriptions, hover documentation, dismissal/reset and global favorite refresh; and authoritative response validation before saving a default. A server rejection is reported only when the projected workspace is alive. Read-only sessions reject writes. Pickers recheck current choices before confirming or starring a value, so a model change cannot submit a stale cached entry.

Rendering produces owned `UiNode` trees, including labels, accessibility text, action identities, keybindings, descriptions, checked/selected state and the source layout/color/spacing properties. `dispatch` routes the resulting toolbar and picker actions through the same local methods as keyboard actions. `open_overflow_submenu` rereads live configuration when its action is delivered.

## Missing external dependencies

`Backend`, held in a real `sync.arc.Arc`, provides typed callbacks for the untranslated `AgentSessionConfigOptions`, `AgentServer`/filesystem persistence, and `model_search`/`fuzzy_nucleo` services. The callbacks consume owned requests. The default callbacks return explicit unavailable errors; they do not echo requests, invent search rankings or report successful persistence. Fixture callbacks in the behavior suite validate the boundaries. Search constructs the same name, group, description and value-id candidates as the source; the search service controls match ranking.

`Runtime` projects GPUI application state, session configuration snapshots, global favorites, native watch revisions, notifications and dismissal/error events. `watch_changed` and `settings_changed` implement the source watch/global-settings handlers. Native code must deliver these notifications and schedule callback completions. The synchronous methods represent completed task execution; `dismissed` records deferred work and `flush_deferred` executes the deferred query reset. This module does not claim to provide a GPUI event loop, renderer or asynchronous executor.

`truncate_value_name` preserves the source's 32 extended-grapheme limit and ellipsis using the exact `unicode-segmentation` **1.13.3** dependency locked by the pinned Zed checkout. That release uses **Unicode 17.0.0**, independently of the newer Unicode version in Rust's standard library. The forward V scanner preserves the ordered GB3–GB999 rules, including CR/LF and controls, Hangul composition, Extend/ZWJ/SpacingMark/Prepend, Indic conjuncts, extended pictographic ZWJ sequences and regional-indicator pairing. It owns its temporary rune array, borrows the input string, returns an owned string, and uses immutable local property tables with no regex FFI or unsafe pointer lifetime.

The former host PCRE2 Unicode 16 implementation produced different truncation for newer combining marks: after 31 ASCII clusters, `a` followed by U+1ADD or U+11B61 is one cluster in the locked dependency but was split by PCRE2. Focused tests preserve those complete clusters at the cutoff. All **766 official extended-grapheme vectors** shipped in the exact dependency release also check every expected prefix boundary, including contextual rules. The source data, Git blob/SHA-256 hashes, release identity and deterministic extraction script are recorded in [the local Unicode provenance record](../agentconfigoptions/unicode_data/provenance.json); the [MIT license](../agentconfigoptions/unicode_data/LICENSE-MIT) and copyright notice are retained. Sources come from the [1.13.3 publication commit](https://github.com/unicode-rs/unicode-segmentation/commit/66a032fd8d667bc47ac5b640b151dff3f5356d07), rather than the repository's changing default branch. Only the forward whole-string operation needed by this helper is exposed; the dependency's unrelated word/sentence and chunked/reverse APIs are outside this module.

## Ownership

Owned protocol options, configuration values, render nodes, search requests and persistence requests move into their destination. Explicit `clone()` calls retain data when the source Rust code clones an `Arc`, `Rc`, `String` or collection. View, selector and picker service references are real `sync.arc.Arc[Backend]` owners. Selector IDs use real `Arc[string]` ownership; `config_id['a]` returns `&'a string` tied to the selector's lifetime. Arc destruction releases the allocation and payload.

Zero-or-one picker vectors represent the source optional picker entity without exposing a borrowed aggregate through the compiler's current option-projection gap. Queries and returned configuration/render snapshots own their data. `selector_for_config_id` returns a checked index into the owning view; `current_option` returns an owned clone. These choices preserve safe caller behavior while avoiding escaping aggregate references.

The ownership fixtures exercise the production API: using an option after moving it into a selector must be rejected, returning an ID borrow from a local selector must be rejected, and explicit cloning with scoped borrows must compile and run. Behavior tests use heap-backed values and shared owners, then run with address and undefined-behavior sanitizers.

## Validation

Validated with the latest unmodified upstream V 0.5.2, revision `369a19248be1d70ae9f36d0c5473496f9df6024f`, through the `v -ownership` front door. The batch driver builds every production declaration using `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`, then runs the focused behavior suite under ASan and UBSan and checks the negative/positive ownership fixtures. Each invocation uses a fresh temporary compiler cache. Reproduction:

```sh
python3 scripts/audit_top200_batch_110_165.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module agentconfigoptions
python3 scripts/validate_top200_batch_110_165.py --module agentconfigoptions --sanitizers
```

Leak reporting is disabled consistently with the batch's `-gc none` runtime policy; invalid memory accesses and undefined behavior remain fatal. The validation JSON/logs under `build/top200_batch_110_165/agentconfigoptions` record the actual result and source fingerprint.
