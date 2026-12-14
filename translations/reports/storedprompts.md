# Prompt contexts, templates, and override watching

This module translates rank 628, `crates/prompt_store/src/prompts.rs`, from Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. The translation map inventories
all 11 production functions and all 41 production comment tokens, including the
production code after the inline Rust tests. The source license is
GPL-3.0-or-later.

## Preserved behavior

`ProjectContext` keeps the rules-file precedence list, worktree contexts, target
OS and architecture, and the derived rules/skills flags. `with_skills` consumes
the old context and the selected catalog; hidden-skill and budget filtering
remain the upstream caller's responsibility. Serialization exposes the Rust
template field names and excludes the editor-only project entry identifier.

Builder loading registers built-in Handlebars templates before sharing the
engine, optionally resolves a terminal launch's working directory, and falls
back to built-in templates if override initialization fails. Built-in text uses
lossy UTF-8 decoding and normalized line endings. Registration and asset-error
handling follow the source's distinct propagation and logging paths.

The translated watcher performs the initial directory scan, detects directory
creation and broken symlinks, merges parent and override-directory events,
reloads matching `.hbs` files, restores built-ins after directory removal, and
restarts discovery. It preserves the first-entry-error stop condition, the
initial-scan versus live-load error behavior, and the explicit watcher teardown
order. The host supplies asynchronous event delivery; the state machine and
event filtering live in this module.

Both inline prompt versions preserve the 50,000-byte context windows, opposite
UTF-8 clipping biases at their edges, insertion versus rewrite markers,
language classification, diagnostics in forward order, and one-based diagnostic
line numbers. The tools variant always includes a rewrite section. Terminal
prompts retain target information, optional shell and directory, recent output,
and the user prompt.

## Ownership and integration

The module uses V `-ownership` without changing the compiler. Owned strings,
arrays, prompt contexts, and watcher jobs move into their destinations. Explicit
`sync.arc.Arc` owners model shared filesystem, template-engine, and snapshot
lifetimes; clones create independent reference-counted ownership slots. The
application context is a named-lifetime borrow. The skills accessor returns a
named-lifetime view that directly retains its project-context borrow. Reading an
individual item with `Skills.get` returns an explicit owned clone: the current V
checker otherwise permits an interior element reference to escape through that
second accessor. The imported positive control verifies an item after its
original context has been destroyed. Optional
rules use a private zero-or-one owner container, while serialization preserves
the original nullable template field; this avoids copying an owning optional
payload during a borrowed read.

Native handles are leaf owners with idempotent `Drop`, allowing enclosing V
strings, arrays, and Arcs to retain generated cleanup. Explicit local cleanup
guards cover mutex and callback-returned owners, including renderer failures
and detached task handles. Snapshot reads borrow an owned Arc for the duration
of rendering, and output strings become independent owners.

Typed adapters cover the missing Handlebars engine/mutex, filesystem and asset
services, application executor, merged event streams, path operations, and
buffer snapshot APIs. Missing renderer/registry implementations return explicit
errors; a missing mutex adapter panics. These contracts compile and can be bound
to native services, but this port does not claim those services are implemented.

## Validation

`scripts/validate_top800_after400_batch10.py --module storedprompts` compiles all
production declarations with ownership checking, runs behavioral regressions
normally and with ASan/UBSan, and checks imported positive and exact-line
negative ownership fixtures. Tests cover serialization and catalog invariants,
inline and terminal contexts, UTF-8 truncation, fallback loading, live reload,
creation/removal/symlink paths, asset errors, and native resource release counts.
Weak snapshot probes verify both retention by a second owner and destruction
after the final render. The batch receipt records the actual compiler identity,
source inventory, commands, results, and file fingerprints.
