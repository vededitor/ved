# Rank 18: Zed application validation

Date: **2026-11-29**. **No tests were written, ported, or run for this work.**

## Source and coverage

| Item | Recorded result |
| --- | --- |
| Source repository | `https://github.com/zed-industries/zed` |
| Pinned revision | `1ee5d079e0c70319134f3579db345be210b808bb` |
| Upstream clone depth | 1 |
| Ranking | 18 in the existing `top50.txt` |
| Rust source | `crates/zed/src/zed.rs` |
| Complete source | 385,331 bytes; 10,686 lines |
| SHA-256 | `a2cbdab2c7cc5095e1d10a3622a55535a306dad7a5063bc109d5a49d7a6fbe80` |
| Production prefix | Lines 1–2,884; 112,258 bytes |
| Function inventory | 58 production bodies and one external declaration |
| Action declarations | 17 across three macros; one is debug-only |
| Source comments | All 89 production entries preserved |
| Excluded inline tests | Lines 2,885–10,686, `mod tests` |
| V module | `zedapp` |
| Source license | GPL-3.0-or-later, from `crates/zed/Cargo.toml` |

The provenance generator verifies the pinned source hash and uses the balanced
module scanner to exclude inline tests. Every production function is mapped to
real V declarations, including nested helpers and platform-specific alternatives.
The external `puts` declaration maps to an explicit native ABI adapter. All
three action macros have their names, descriptions, namespaces and debug gate
recorded. The 398-byte worktree task example retains its exact source text.

These static coverage commands completed with exit status **0**:

```sh
python3 scripts/record_zed_app_translation.py /path/to/zed/crates/zed/src/zed.rs
python3 scripts/check_translation.py
```

The repository checker passes all seventeen translated source inventories. It
checks V symbol declarations and the indexed production comment ledgers; it does
not execute behavioral tests or establish runtime equivalence.

## Ownership compiler and native module

The compiler is V **0.5.2**, pinned at
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the existing
`scripts/toolchain/v-prealloc-map-rehash.patch`.

- Compiler binary SHA-256: `26551fe81c5ca47b971a8530c63f34ff5b3e1aabfde1aa30ec41f7c33cdd396b`.
- Compiler patch SHA-256: `fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.
- No additional compiler patch was needed.

The allocator patch affects the compiler runtime's map allocation, not target
ownership enforcement. `-nocache -no-parallel` retain the repository's workarounds
for the pinned compiler's cache and parallel helper-generation limitations.

The whole-module native shared library compiled with exit status **0** and no
diagnostics:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -shared -o build/libzedapp.so zedapp
```

This compiles production paths unused by the example as well as adapter entry
points. Borrowing and explicit clones satisfy ownership checking; no `unsafe`
blocks were introduced to suppress errors. Task creation enforces `-ownership`.
The process-wide atomic quit gate requires `-enable-globals`.

## Combined executable

The combined executable, including all sixteen modules, compiled and ran with
exit status **0**. The [build record](zed_app_build.json) records the final input
hashes, compiler flags, exit statuses and complete example output. All production
V source hashes matched before and after the final build. Existing compiler
notices in earlier modules remain; the build had no errors or warnings.

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -o build/zed_acp_thread .
./build/zed_acp_thread
```

The new Linux example output is:

```text
Zed application: 16 action types; 14 global handlers; 1 empty editor; window options pending: true
```

The example initializes the application model, registers the release-mode action
types, and creates an empty editor snapshot. Its native window-icon request
remains pending because no image adapter is connected. The seventeenth action
definition is debug-only. Existing examples, including the concurrently added
GPUI window and ACP v1 examples, are retained and complete successfully. This executable is
the production example; no test runner or test binary was invoked.

## Source-review details

Review covered application/workspace setup, action callbacks, settings/keymaps,
theme loading, and file-opening continuations. Preserved details include:

- All 40 workspace action registrations and their source-local handlers,
  including late font-size reads inside settings update callbacks.
- Window-close subscription replacement order, Linux/FreeBSD icon caching,
  native file-watcher errors, GPU warning choices and complete pane/status widgets.
- Six panel loads and agent setup start independently. Dock restoration waits
  for every result, and AI setup rechecks settings and existing panels after load.
- About-window construction and UI callbacks preserve native icon identities,
  focus ancestry, copy/close behavior and pending-window coalescing.
- Quit confirmation retains a process-wide atomic gate, stable active-first
  window ordering, separate prompt creation and answer phases, and preparation
  before quitting.
- Log loading starts all three independent requests before polling, handles
  partial read success, retains Rust LF/CRLF rules and the 1,000-line tail, and
  opens a readonly editor at its end.
- Keymap event priority is base settings, keyboard layout, then user content.
  Migration fallbacks, user metadata precedence, layer ordering, AI filtering's
  override exception, and partial/JSON parse errors keep their source branches.
- Theme and icon loads start before polling. Their barrier waits for all work,
  then reloads successful results in completion order. Native callers must await
  this task and apply its effects before dependent startup work.
- Existing bundled editors activate their owning pane. Worktree setup supports
  singleton and multibuffer text, including the legacy hook-name guard.
- File continuations retain native project/worktree captures across the required
  awaits and release them on completion or failure. Weak workspace/window checks
  occur at the corresponding source update, allowing retained filesystem work
  to finish after its originating window closes.
- Diagnostic and log continuations retain their captured projects; server
  settings retains its returned buffer across opening. Native constructors
  acquire their own entity ownership before captured references are released.
- Global settings opening accepts the returned local/WSL workspace before
  checking its window and retains the dedicated worktree through final opening.

## Integration limits and repository scope

Native GUI, filesystem, parsing, assets/image decoding, process, registry,
project and platform services require the documented typed adapters. The V
module implements source-local control flow and keeps awaited operations pending
until explicit real results arrive. Effects are queued native commands, not
evidence of execution. See the [adapter guide](zed_app_adapters.md) for ordering,
snapshot, callback, native lifetime and completion contracts.

Successful compilation, source review and example execution do not establish
equivalence across all native, failure, concurrency or platform scenarios.
Behavioral testing was omitted at the user's request.

This change preserves the concurrent GPUI-window commit
`a0baff773a81159a666fcc7fc5536a2b4400764a` and ACP v1 commit
`b0e1d9856b13ac1c6bc48909982521fad8ecc1c8`. The latter arrived during publication;
the rank-18 commit was rebased and the combined build repeated with ACP v1.
The resulting scope is ranks **1–16 and 18**: seventeen source files in sixteen
modules. Rank 17 is not translated in this checkout. Earlier test files and historical results are
preserved; those suites were not run for this change.

`top50.txt` remains unchanged, with its existing 100 entries and SHA-256
`ee7ed9b68d196440d0c145301b0738acd1043d65781b1075c7260b0a7b6d9a5f`.
