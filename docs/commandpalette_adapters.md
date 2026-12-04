# Command palette ownership translation

`commandpalette` translates rank 209, `crates/command_palette/src/command_palette.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `44b8b2951bbcb38fc7890f13a5b150a8d5429568`). The production scope is lines 1–938, excluding the standalone `cfg(test or test-support)` `seed_history` helper and its attribute at 510–513. The trailing test module is excluded. All 37 production functions and 12 comment tokens are mapped in `commandpalette_translation.json`; `source_comments.v` also preserves the original comment text.

## Local behavior

The module implements query normalization, Unicode action-name humanization, command filtering and construction, lazy query history and prefix navigation, usage ranking, stable fuzzy-result prioritization, aliases, interception and duplicate removal, Zed-link actions, background/foreground result delivery, timeout finalization, confirmation and persistence, modal toggling, and every row/footer/history-button event branch. The `RemoveSelected` action and empty Rust marker implementations are represented by the corresponding V action, palette, dismiss handler, and render plan types.

The background job calls an imported fuzzy matcher, but candidate construction, usage assignment, stable ordering, result merging, cancellation, and channel delivery remain local. A typed render plan records each source layout/style choice and owns executable callbacks. Footer keybinding sizes retain the source's 12-pixel value and explicit conversion to rem so the renderer can apply its actual root font size.

`unicode.v` is generated from the official Rust 1.100.0 Unicode 18.0 tables used by the pinned source toolchain. It preserves separate Uppercase and Lowercase predicates, the full context-free character lowercase mapping, and the two-character `İ` mapping. `unicode_provenance.json` records the upstream hash, counts, license notice, and regeneration information. Query whitespace handling preserves the first whitespace character in each run, as Rust does.

## Ownership and async lifetime model

`Resource`, `Action`, `Command`, `Task`, callbacks, payloads, and jobs are owning values. An `Action.clone()` invokes the imported `boxed_clone` operation, creating an independent boxed action. `Entity`, `Palette`, `Picker`, and `HostOwner` use real `sync.arc.Arc` owners and concrete destructors; weak counterparts use real `sync.arc.Weak`. Weak callbacks and foreground/history jobs therefore do not keep their palette or picker alive. Borrowed resource and picker-view accessors use explicit apostrophe lifetimes.

Picker state, the bounded result channel, and cancellation cells have ordinary owned payloads protected by a private inline mutex initialized at the Arc's final address. Lifetime-bound guards are explicitly released before native callbacks, task cancellation, or destruction of displaced actions. No owning payload is stored in a V `shared` field. The native mutex destructor and Arc cleanup reclaim their actual resources.

The one-slot result channel models the imported dispatch channel's cloned receivers and sender closure. Replacing `updating_matches` drops its background task and receiver synchronously. Dropping a `Task` marks its cancellation control and releases the native task token. Native schedulers receive the owned local job; dropping that token must synchronously remove/drop a queued job or request cancellation of a running job, and must not invoke a destroyed job. A running job checks cancellation around imported await points. `ReceiverJob.poll()` returns false while waiting and true on completion, closure, or cancellation. Executors drop completed jobs. `Host.detach` must retain a task until completion; dropping it immediately would cancel it.

The asynchronous database/interceptor/fuzzy interfaces are typed await boundaries. A native adapter can suspend and resume the local job at those calls; the deterministic fixtures complete them directly. History and invocation jobs retain their database host and captured strings, while the foreground result job owns its query and channel receiver. UI render snapshots temporarily clone boxed actions and focus handles to make native keybinding queries after releasing the picker-state guard. These snapshots are destroyed after the query.

## External adapter boundaries

| Boundary | Imported operations | Local behavior retained |
| --- | --- | --- |
| GPUI and workspace | Registration, modal state/hide/show, available actions, focus, picker allocation, query update, refresh, dismiss, action dispatch | Toggle gates, filter loop, initial 38-rem picker configuration, weak callbacks, confirmation order, render structure |
| Action traits and action types | Boxed clone, action equality, constructors for ChangeKeybinding, OpenZedUrl and menu actions | Ownership transfer, intercepted-action matching, action selection and dispatch decisions |
| Settings/hooks | Command aliases, history setting, optional filter and interceptor startup | Exact alias lookup, default/no-hook branches, history disabling and interception precedence |
| Fuzzy matching | `fuzzy_nucleo` asynchronous matching with its default options and limit 10,000 | Candidates, normalization, usage ordering, stable used-command prioritization |
| Persistence | List recent queries, list command usage, delete history, write invocation | Lazy loading and error fallback, deduplication, prefix navigation, reset/refresh and error context |
| Runtime | Spawn background/foreground/database tasks, detach and timed channel receive | Owned captures, cancellation controls, send/receive and timeout restoration logic |
| Native UI | Render the typed plans and resolve keybindings/theme/rem units | Every list, highlighted-label, history-icon, hover, mouse, footer and dispatch branch |

Missing required adapters fail explicitly with a descriptive error or panic. Defaults are present only for actual absent optional filters/interceptors/aliases and the command-history default. This package compiles and exercises the translated source-local behavior; it does not supply a complete running GPUI command palette or a persistent database.

## Validation

Validation results, compiler revision, exact command lines, logs and file hashes are recorded in `commandpalette_translation.json`. The focused suite covers Unicode/name transformations, query history, modal gates, native registration, usage/fuzzy ordering, alias/interceptor/link branches, task replacement and cancellation, timeout/closed-channel cases, persistence success/failure, primary/secondary confirmation order, render callbacks, weak targets, and exact native resource release counts. All production functions are compiled with `-ownership -no-skip-unused -shared`; behavior fixtures also run with AddressSanitizer and UndefinedBehaviorSanitizer. Native display and database integration are outside these tests.
