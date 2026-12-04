# Agent tool-permission translation adapters

`agenttoolpermissions` translates the complete production section of Zed's pinned `crates/agent/src/tools/tool_permissions.rs`, lines 1–693: 12 functions and 150 comment tokens. The source revision is `1ee5d079e0c70319134f3579db345be210b808bb`; its full-file Git blob is `0c0098c30bf1715f10b33fe05890ab62a5fd98dc`. The crate's GPL-3.0-or-later license is retained. The translation map records the actual Rust function-signature lines and the continuation methods implementing split async bodies. `source_comments.v` preserves every production comment verbatim alongside adapted implementation comments.

## Native path and service boundaries

`Path` owns an immutable native path through `Arc[NativeHandle]`. Its native identity preserves `Path`/`PathBuf` data, including non-UTF-8 OS paths; display strings are requested separately. The `Host` must provide exact native component, prefix, parent/ancestor, join, display and case-insensitive component semantics. Project-relative paths, worktree snapshots and scanner entries retain their original native meaning. These primitives support the translated resolver; they do not perform its decision algorithm.

The other external boundaries are the existing Fs and agent-skills canonicalization helpers, settings decisions and pattern checks, thread/project/global-skill services, Markdown inline-code formatting, GPUI scheduling, permission contexts, and event-stream authorization/decision requests. The host supplies their real results and errors. No successful substitute service is included.

## Authorization and path behavior

Worktree roots are canonicalized sequentially; each failed canonicalization falls back to that worktree's original absolute path. Resolution uses worktree snapshot metadata, including external entries and nearest available ancestor metadata. It does not introduce local blocking filesystem canonicalization. A canonical target within any worktree is safe; otherwise the result owns the canonical escape target.

File-edit authorization evaluates settings denial synchronously before task captures or I/O. The owning continuation checks direct symlink escapes and, only when direct resolution fails, the parent path. A symlink prompt replaces the ordinary prompt. The parent fallback deliberately displays the original requested path while showing the parent's canonical target, matching Rust.

Raw local-settings and agent-skills checks precede sensitivity canonicalization. The canonical scan strips the first matching worktree root before inspecting local components, then checks canonical global skills before global configuration. If no sensitive kind is found, project-specific global-skill resolution checks locations that may exist only on a remote machine. Explicit allow applies only after these checks and only to nonsensitive paths. Sensitive paths always prompt, with the agent-skills context tag when applicable. An explicit `always_confirm` match prompts inside the project; an ordinary confirm default permits a successfully resolved in-project edit.

Single and multiple escape prompts preserve the source wording, target order and permission context. `authorize_dirty_buffer` only requests a decision. Edit mode offers `save`/Save/AllowOnce and `discard`/Discard/RejectOnce; overwrite mode offers `discard`/Overwrite/AllowOnce and `keep`/Cancel/RejectOnce. The caller performs saving, reloading or cancellation. All three returned option IDs are decoded as in Rust, and unknown IDs return the original error wording.

## Ownership, polling and cancellation

`CanonicalRootsTask`, `SensitiveSettingsTask`, `AuthorizationTask` and `DirtyBufferTask` are owning continuations. `poll` returns pending without storing a mutable host/UI borrow. The caller's scheduler resumes them using an exclusively borrowed `Host`.

`FileEditWork` owns its strings, path, event-stream Arc and cloned Weak thread. It upgrades the thread only while synchronously capturing strong project/Fs handles, then drops that temporary thread owner before any await. The project, filesystem and other required owners remain in the continuation across suspended polls. `SymlinkEscape['a]` retains a lifetime-bound display view and independently owns its canonical target; the display-storage adaptation below keeps that view valid on the current ownership compiler.

Every native start operation consumes the owner clones needed by that operation and returns a wait lease. The host must retain these captures, cancel pending work when the lease is released, and destroy each capture exactly once. `spawn_authorization` similarly owns and eventually destroys `AuthorizationWork` on success, error or cancellation. `NativeRelease` implementations must provide real destruction of their boxed captures. Explicit idempotent V destructors release nested tasks, waits, paths and shared owners on every exit.

## Display ownership and current compiler limits

Move the original display string into `display_path(text)` to create a `DisplayPath`. This transfers its existing byte allocation into immutable, stable `Arc[DisplayStorage]` storage; it does not clone the text. `DisplayPath.text()` and `SymlinkEscape.display()` borrow that same string.

Use `symlink_escape(&display, target)` for one escape. `detect_symlink_escape` accepts a borrowed `DisplayPath` and returns an optional escape. `collect_symlink_escapes` borrows the source and destination owners and returns `SymlinkEscapes`, an owning collection with `len()` and `get(index)` accessors. Its constructor is `symlink_escapes(source, destination, values)`. The single and collection types prohibit external aggregate initialization with `@[noinit]`; lifetime-bearing constructors retain the native canonical targets and the display views together.

Each escape holds an Arc guard for its original display storage. The collection holds source/destination guards as well as its owned elements, including when the collection is empty. These are ownership guards around the original byte allocation, not replacement text. The allocation is freed only after its final owner or retained view is released. Private lifetime-origin fields are initialized through an explicit reference-returning helper and are never dereferenced; all operational reads use guarded storage.

The current compiler does not reject every owner move when a borrow is embedded in an aggregate. Those owner-move probes are **unsupported static rejection cases**, not passing negative fixtures. Runtime regressions exercise moving the display owner while a single escape, a populated collection or an empty collection remains alive; they require identical byte addresses, exact Arc counts and final Weak expiry. Constructor local-scope escape checks, actual `detect`/`collect` API scope-escape checks, and direct-construction restrictions are recorded separately as strict compiler controls.

## Validation

The complete focused module gate passed on unmodified V `0.5.2 5f62b50` (`5f62b5079ebf2dea05773c4f9a606dced7345d60`): exact source identity, all 12 production functions and 150 comment tokens, every production declaration, 27 behavior groups, five negative ownership fixtures and one imported positive control. The stored file digests match the frozen module and fixtures. Compilation uses `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`; the production declaration build additionally uses `-no-skip-unused -shared`.

The imported positive fixture compiles and runs with ordinary compiler reachability. It verifies original display byte identity across ownership transfer, DisplayPath Arc counts and final Weak expiry, shared native path identity, one native release and capture destructor, and final expiry of both the NativeHandle and captured string. The five strict negative fixtures reject moved Path reuse, a constructor-local DisplayPath escape, an escape through the actual optional detect API, an escape through the actual collection API, and prohibited direct aggregate construction. Their diagnostic checks identify the moved `path`, local `display` or `source`, and the explicit `@[noinit]` restriction. These checks run without `-no-skip-unused`.

Known aggregate owner-move acceptance is documented above and is not counted as a rejected negative control. The 27 behavior groups include single, populated-collection and empty-collection same-storage guard tests. They require exact byte identity after the original display owners are consumed and final Weak expiry after the last guarded result is destroyed.

AddressSanitizer and UndefinedBehaviorSanitizer also passed all 27 behavior groups on the final layout, with exit status 0 and `ASAN_OPTIONS=detect_leaks=0`. Exact byte identity, native release/Arc counts and final Weak expiry remain asserted, including after aggregate owner moves permitted by the current compiler.

Reproduce the module gate with `V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch3.py --module agenttoolpermissions`.
