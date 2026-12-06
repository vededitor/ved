# Remaining top400 ownership audit

**Four existing ports completed and validated; one sandbox harness remains
explicitly partial.** The user confirmed the five remaining entries within
ranks 1–300 after the current audit showed 395/400 coverage. The previous ten
translations were already published and are not counted again.

The four completed ports cover **79 production
functions and declarations**, **195 original production
comment tokens**, and **2,691 production-section
Rust lines**. Their previous implementations were audited and repaired before
new validation established completion; these are not four newly created ports.

Rust revision: `1ee5d079e0c70319134f3579db345be210b808bb`.
Selection baseline: `4ce03b0cf44de84f2bef1063594f975c2687c7a4`.
Source publication: [`ff7aceac9436`](https://github.com/vlang/zed.v/commit/ff7aceac943684a7432053c2fc6ebb289c80a67b).

| Rank | Rust source | V module | Functions/declarations | Comments | Behavior groups |
|---:|---|---|---:|---:|---:|
| 219 | `crates/auto_update/src/auto_update.rs` | [autoupdate](../autoupdate) | 48 | 47 | 20 |
| 226 | `crates/vim/src/surrounds.rs` | [vimsurround](../vimsurround) | 17 | 69 | 12 |
| 236 | `crates/agent/src/tools/grep_tool.rs` | [greptool](../greptool) | 7 | 50 | 13 |
| 250 | `crates/agent/src/tools/write_file_tool.rs` | [writefiletool](../writefiletool) | 7 | 29 | 12 |

## Ownership corrections

The updater now retains original error payloads and their codes in shared owners,
including context wrappers and the error held while macOS unmount cleanup runs.
Status clones retain the original cause, while quiet automatic failures release
it when no status retains it. Host adapters return owning native errors through
the public `shared_error()` envelope. Native resource fixtures check payload validity,
exact release, cancellation and cleanup ordering.

The Vim display snapshot now has private backing text, an owning constructor and
an explicit apostrophe-lifetime borrow API. This closes the public field route
around the checked accessor. Native payload tests cover expired editors, missing
motion ranges, retained motions, snapshots and layout owners.

The grep port retains its production behavior and has an exhaustive refreshed
source/comment map, FD-backed lifetime checks and another imported ownership
rejection control. Its earlier coverage gap lacked explicit completion evidence.

The write-file port releases the native session before its retained context and
path, destroys dynamic input captures, and retains no unused context for an
absent session. Replay releases its ignored input and event stream on success
and failure. Shared and weak native entity hooks have concrete lifetime tests.

All four maps now use exact signature lines, receiver-qualified V symbols and
explicit completion evidence. Updater adapter references use repository-relative
paths so the immutable coverage audit can resolve them.

## Partial sandbox harness: rank 128

[`sandboxendtoend`](../sandboxendtoend) translates the general harness, typed
ordinary actions and policies, prompts, result checks, peer and lifecycle
handling from `crates/sandbox_linux/examples/end_to_end.rs`. Operational
sandbox-bypass probes are excluded. Typed native adapters stand in for the
missing platform services; arbitrary shell payloads are not part of this port.

Its [source map](sandboxendtoend_translation.json) accounts for all 32 source
signatures: **25 translated**,
**6 partial**, and **1 excluded**.
It preserves **149 of 152 original comment tokens**, with
**3 exclusion hashes**, and translates
**57 of 66 scenarios**, with
**9 explicit exclusions**. Passing its dedicated partial gate does not
establish completion of the original file. Its map remains `incomplete`, and the
coverage audit excludes it from the completed-source total.

The partial harness passed **25 behavior groups**
normally and sanitized, **3 intended
ownership rejections**, **1 positive
ownership control** normally and sanitized, and
**16 named native-lifetime groups**. See its
[receipt](top400_batch13_sandboxendtoend_validation.json) for the precise scope.

## Validation of the four complete ports

Toolchain: unmodified **V 0.5.3 a35accb**, revision
`a35accb759f533730a9bc88cec2f921c88437d80`, refreshed with `scripts/update_v.sh`.

- All production declarations compile with `-ownership -gc none -no-skip-unused
  -no-parallel -cc gcc -nocache`.
- **57 behavior groups** pass normally and under ASAN/UBSAN.
- **9 negative ownership fixtures** produce
  the intended compiler errors; invalid fixtures are never executed.
- **4 positive ownership controls** pass
  normally and under both sanitizers.
- **44 named lifetime groups** exercise real
  native resource and payload cleanup, retained owners and weak expiry.
- The [combined executable](../examples/top400_batch13/main.v) links all four
  complete ports and the explicitly partial harness. Pure behavior checks pass
  normally and under both sanitizers.
- Frozen module, map, dependency, support and compiler identities are checked
  again before and after the combined build.
- The [publication proof](top400_batch13_publication.json) verifies
  **75 committed files** and complete input file sets.

Process-wide leak scanning is disabled; targeted native release and destruction
checks remain enabled. These module tests do not run a complete editor or a real
Linux sandbox session. Native platform and sibling-service adapters still need
their production integrations.

## Coverage and reproduction

Accepted top400 coverage rises from **395/400** to
**399/400 (99.75%)**. No previously covered
source is lost. Rank **128** remains incomplete; top200 coverage remains
**199/200**. The [top400 audit](top400_batch13_coverage.json) and
[top800 snapshot](top400_batch13_top800_coverage.json) distinguish completed
sources, the partial harness and concurrent work outside this batch.

Refresh V for new work. Historical receipt reproduction requires its recorded
unmodified compiler identity.

```sh
set -e
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch13.py --require-complete --sanitizers --jobs 1
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch13_partial.py --sanitizers
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/finalize_top400_batch13.py
python3 scripts/report_top400_batch13.py ff7aceac943684a7432053c2fc6ebb289c80a67b
```

Completed ports were pushed incrementally with expected-parent updates, preserving
concurrent commits. See the [selection](top400_batch13_selection.json),
[aggregate receipt](top400_batch13_validation.json), individual receipts and maps.
