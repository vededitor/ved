# Batch 13 compiler provenance and reproduction

All successful batch-13 validation uses the **unmodified upstream ownership
compiler**, built with `-prod`, and keeps `-ownership` enabled. The repository's
`require_vprod` requirement remains enabled. No historical compiler patch,
fallback checker, source edit, or fabricated production marker was used.

## Recorded identity

| Item | Value |
| --- | --- |
| V source revision | `de05a774137c75386d2bac3ea7ada2a53b23bea6` |
| V source version | `0.5.3` |
| Reported validation identity | `V 0.5.3 de05a77 (direct ownership driver)` |
| Compiler path relative to this repository | `build/toolchain/v/v_ownership` |
| Compiler SHA-256 | `c396c7da60208de881d8f8acee6d4e6d48fb758dfb0f2c43a98a95c081793cbe` |
| Compiler size | `21792752` bytes |
| Embedded `@VCURRENTHASH` | `de05a77` |
| Embedded bootstrap `@VHASH` | `ccf8a58f0bcd6d889391ca1b275d7c1aad5999b1` |
| Bootstrap `v1` SHA-256 | `81f42656e52a629ecdd507be762d8cfbb4155e4e78a8c4daabf9c859ef8ea9df` |
| Standalone formatter SHA-256 | `404c6cb4bf5079fd3739384eb7606aaded85c1f3ef38f0cb0fa710b38567d7dd` |

These are provenance records for this run, not pins for future work. Future
translations must refresh to the latest unmodified upstream compiler as required
by `AGENTS.md`.

## Refresh and ordinary bootstrap

From the repository root, the required refresh was run:

```sh
bash scripts/update_v.sh
```

The script fetched upstream `HEAD`, checked out the revision above, checked that
the managed compiler sources were clean, and invoked:

```sh
make -C build/toolchain/v -j2 BOOTSTRAP_STAGES=2 VEXE=./v \
  VFLAGS='-prod -d ownership -prealloc -parallel-cc'
```

Upstream successfully created its C-bootstrap executable `v1`. Its Linux
bootstrap recipe uses the upstream compatibility script and compiler define:

```sh
# Run inside build/toolchain/v; this is upstream GNUmakefile's bootstrap recipe.
sh ./cmd/tools/vc_compat.sh ./vc/v.c cc -DCUSTOM_DEFINE_v1_fallback \
  -std=c99 -w -o v1 -- -lm -lpthread
```

The subsequent optimized `cmd/v` build exceeded the available memory and was
killed. A serial retry of the full launcher build also caused excessive memory
pressure and was interrupted. No usable ordinary `build/toolchain/v/v` launcher
was produced. These attempts are not reported as successful builds.

## Successful production ownership driver

Upstream explicitly documents building `vlib/v/v.v` as the ownership compiler in
[doc/ownership.md](https://github.com/vlang/v/blob/de05a774137c75386d2bac3ea7ada2a53b23bea6/doc/ownership.md).
The existing, unchanged upstream `v1` was used to compile that entry point
directly. From the repository root:

```sh
zed_repo_root="$PWD"
mkdir -p "$zed_repo_root/build/tmp"
cd "$zed_repo_root/build/toolchain/v"
TMPDIR="$zed_repo_root/build/tmp" VJOBS=1 \
  ./v1 -no-parallel -o v_ownership -gc none -prod -O1 -d ownership \
  -parallel-cc -cc gcc -cflags -pipe vlib/v/v.v
```

`-prod -O1` requests a genuinely optimized production compiler while reducing GCC
optimizer memory use. `VJOBS=1` limits the parallel C compilation path to one job.
`-pipe` streams assembly instead of writing a large temporary assembly file. The
compiler source and ownership implementation are unchanged.

A preliminary nonproduction direct-driver build succeeded, but the repository
correctly rejected it because `require_vprod` is enabled. A production TCC build
was rejected by upstream itself. Neither attempt was used for accepted gates;
the successful command above uses GCC and `-prod`.

## Standalone formatter

With no ordinary launcher available, the upstream formatter was built directly
from the same checkout using its bootstrap compiler:

```sh
# Continue inside build/toolchain/v with zed_repo_root set as above.
TMPDIR="$zed_repo_root/build/tmp" \
  ./v1 -no-parallel -gc none -cc tcc -o vfmt cmd/tools/vfmt.v
```

Invoke this standalone tool with the literal `fmt` subcommand:

```sh
build/toolchain/v/vfmt fmt -w path/to/file.v
```

Without `fmt`, this executable can return success without formatting the files.
It is a formatting tool only; all production, behavior, sanitizer, and ownership
rejection checks use the production `v_ownership` executable.

## Validation and identity checks

For example, run a focused gate from the repository root:

```sh
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch13.py /path/to/zed-source \
  --module uibutton --sanitizers \
  --output build/batch13_uibutton_validation.json
```

The validator compiles a small identity program with the actual executable. It
checks its embedded `@VCURRENTHASH` against the managed source revision, records
the bootstrap hash separately, hashes the executable, and verifies both the
compiler working tree and index are unchanged. The version label comes from the
source version declaration plus the verified embedded source hash because the
direct internal driver does not expose the launcher's version command.

Accepted checks compile every module declaration with `-ownership -nocache`,
`-gc none`, and `-no-skip-unused`; execute behavior and positive ownership
fixtures; verify expected compile-time ownership rejection locations; and run
AddressSanitizer plus UndefinedBehaviorSanitizer variants. Reports record their
exact flags and content fingerprints. Leak detection is disabled in the
sanitizer environment, so these receipts do not claim exhaustive leak checking.

Concurrent compiler gates caused severe memory pressure on this host. Gates were
therefore scheduled globally one at a time after the initial concurrent attempts.
Interrupted runs were rerun in full before their reports were accepted.

## Ownership cases found during the ports

Runtime reference counts and native release hooks identified cases that ordinary
compilation and ASAN/UBSAN with leak detection disabled do not establish. The
ports use small V-level adaptations for these observed behaviors:

- Some successful `Weak.upgrade()` results and optional Arc reads are not cleaned
  up correctly when extracted into a local. Upgrades that must be temporary are
  passed to owning helper parameters; read-only optional owners are accessed
  through guarded borrows or explicitly cloned owners.
- Iterating an array of owning records by value before an early return can retain
  an implicit record clone. Cache and registry readers use numeric indexes and
  borrowed records, cloning only the value that is intentionally returned.
- Moving fields out of a consumed aggregate can leave cleanup active for moved
  values or omit cleanup for remaining fields. Explicit clones, owning helper
  parameters, or complete-owner wrappers around borrowed operations preserve
  each owner's cleanup path. Discarded parse completions explicitly drop their
  full payload; accepted completions release handles before transferring data.
- Custom `Drop` implementations must explicitly destroy nested owned fields.
  The upstream `drop_owned` intrinsic supplies that cleanup. The same intrinsic
  releases heap-promoted temporary owners when the current compiler omits their
  implicit destructor. This releases their resource payloads; it does not claim
  to free every compiler-created heap wrapper.
- The relative-path borrowed-view reproducer shows an enforcement gap even with
  the documented named-lifetime syntax. Its exact accepted program and the
  enforced explicit-borrow alternative are recorded separately in
  [the lifetime limitation](top800_after400_batch13_relpath_loan_limit.md).

These adaptations do not patch the compiler or turn ownership checking off.
Focused regressions check stable Arc counts across repeated reads and callbacks,
weak-handle expiry after scope exit, and exactly-once native resource release.
They document the tested boundaries without claiming that this experimental
compiler enforces every Rust lifetime or detects every possible leak.
