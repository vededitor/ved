# Prettier store translation

Rank 361 translates all 19 production functions and the production comment from `crates/project/src/prettier_store.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source has no inline test module or omitted production suffix. The function map includes the V continuation that implements each Rust async body.

## Local behavior

The module owns default installation state, installed and pending plugin sets, retry counts, shared startup tasks, per-worktree installation paths, and ignore-directory caches. An empty per-worktree path represents the source's `None` default entry; imported located installations are absolute. Sets use unique arrays with the same membership operations; iteration order is incidental for source HashSets.

Selection retains language/file checks, disabled/not-found/custom branches, shared task reuse, retry limits, and the source's fresh-start fallback after an over-limit existing custom instance returns no task. Default retry increments remain separate across their asynchronous boundaries: the instance increments before spawning the default-start continuation, and the later empty installed instance increments again. Default startup waits for its captured installation ticket and updates current failed-installation state at the original continuation boundary.

Formatting performs selection, ignore lookup even when selection returned no instance, timeout capture, shared startup, a fresh read of the buffer path, and formatting in that order. Startup failure increments and clears the currently cached matching instance. Formatting failure retains that startup cache. Contextual errors distinguish location, default installation, spawn, format, metadata, directory creation, npm installation, and wrapper save failures.

Installation waits 30 ms, locates a custom installation, checks the wrapper, waits for a previous installation, merges outstanding plugins on failure, enforces the retry limit, filters installed plugins, installs packages, saves the wrapper last using Unix line endings, and then marks default installation ready. Disabled custom lookup exits without marking default installed. A custom installation suppresses its requested plugins. The `test_support` compile-time branch retains the source's ready-installation behavior.

Worktree removal starts independent cleanup jobs for removed custom instances and emits the actual language server identifier after startup resolves. It preserves the source's behavior when another worktree also references that path. Configuration updates ignore initially loaded entries and `node_modules` path components, match complete relative config paths, and include the default instance even without a worktree association. Native path separator normalization applies only on Windows; root basenames and Unix literal backslashes retain source naming behavior.

## Imported interfaces and scheduling

`Configuration` supplies imported constants: default directory, wrapper filename/content, config filenames, and retry threshold. `Host` supplies only imported operations: Buffer metadata, filesystem/Node/LSP futures, worktree path reads, event emission, language-server identifiers, timeout reads, logging, and scheduling. These are typed placeholders for modules not yet connected to this port. They do not implement PrettierStore selection, retries, caching, installation decisions, or continuations.

Each `begin_*` operation returns an owned native request Entity. The native adapter owns asynchronous captures needed from borrowed arguments and cancels unfinished work when the last request owner is released. Poll methods return pending, ready, or failed without blocking. Shared startup requests cache a real `Arc[Prettier]`; each returned result owns another reference. Installation tickets are shared native promises completed by the V InstallationJob.

The scheduler owns and polls the V tasks. Nested continuations use owned zero-or-one arrays and mutable indexed polling, preserving the actual child state across suspension. Optional mutable extraction in the current compiler did not retain that state on the next poll. Dropping a pending task releases its native request and captures.

`start_prettier` installs a `StartObserver` on the request. Before publishing successful startup, the adapter invokes the observer's V `completed` callback in the live weak store context, or `completed_orphaned` when the store is gone. The callback implements registration and naming locally and uses a shared atomic guard against duplicate registration. It captures the request weakly to avoid a request/callback ownership cycle. Registration occurs on native completion even if no consumer polls the shared result.

The scheduler can keep driving work after the store disappears. CacheClearJob, RemovalJob, ServerTask, and shared-result polling require no store. Removal emits through an upgraded native target while it remains alive. Other tasks expose `poll_orphaned`, which waits for already-started work and fails at the original weak-update boundaries. Formatting can finish after ignore lookup began. An in-flight installation can finish package installation and wrapper save before its final store update fails. No replacement store or retained strong store is required.

## Ownership and verification

Native owners use real `sync.arc.Arc` and Weak references. NativeLease Drop invokes the release hook, updates the release counter, and drops the counter's own Atomic reference. Startup tasks, result callbacks, removal/cache jobs, and installation tickets retain the resources retained by their Rust counterparts.

`prettier_plugins_for_language` returns a lifetime-bound `PluginsView`; `DefaultPrettier.instance` returns an `InstanceView`. Each view retains a direct borrow of its source plus an owned one-element reference array. Its Drop frees only the reference array. The `values()` and `value()` getters borrow data without cloning it. This representation makes the current compiler reject view escape and escape through the value getter; the initial raw optional reference exposed an upstream lifetime-checking gap.

Read-only owning accessors clone optional/map projections explicitly. Owning temporary startup results, instance snapshots, selections, tickets, and native upgrade guards use deferred release where upstream generated cleanup omitted it. Release methods clear owned strings/options as well as native references and remain compatible with ordinary field cleanup. The compiler is unmodified and ownership checks are not suppressed.

Regression coverage includes source branches, repeated pending polls, shared-start registration, retry limits, config reloads, installation chaining, wrapper ordering, failure contexts, closed-store continuations, and exact native release totals. Imported fixtures cover moves, settings/view/instance escapes, and positive shared-owner/lifetime usage. The batch receipt records production compilation, behavior, sanitizer, and ownership outcomes against the actual upstream compiler revision.
