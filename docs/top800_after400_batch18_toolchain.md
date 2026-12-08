# Ownership compiler used for batch 18

The batch uses the repository's managed compiler workflow,
`bash scripts/update_v.sh`, and the integrated production ownership compiler at
`build/toolchain/v/v`. The compiler checkout was refreshed from upstream and
built without source modifications or historical patches.

| Identity | Observed value |
| --- | --- |
| Version | `V 0.5.3 076d37f` |
| Full upstream revision | `076d37f0e3a365a2edf523bf477f37d21844a12c` |
| Executable SHA-256 | `e252d5e54aaf0b6edc1be381e7408ce852f976f7dae3ec7589143ea9727a7f4e` |
| Compiler entry point | `v` |
| Alternative ownership delegate | None |
| Compiler checkout changes | None |

The source of the ownership contract is
[upstream ownership.md at this revision](https://github.com/vlang/v/blob/076d37f0e3a365a2edf523bf477f37d21844a12c/doc/ownership.md).
Each completed module receipt records this identity, the command flags, source
and dependency fingerprints, and actual compile/run results. Negative ownership
fixtures must fail at their marked source lines with the required diagnostic;
the checks do not infer that ownership ran merely from a successful build.

## Validation commands

Production modules and behavior/positive-control executables use:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

Sanitized executables additionally use:

```text
-cflags '-fsanitize=address,undefined -fno-omit-frame-pointer'
-ldflags '-fsanitize=address,undefined'
```

The combined executable adds `-parallel-cc` with `VJOBS=1` to compile its
upstream-generated native units serially on the constrained build host. Module
gates are serialized with `build/.ownership-compile.lock`. The validator resets
compiler flag overrides and records its normalized environment.

`ASAN_OPTIONS=detect_leaks=0` and
`UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1` apply to runtime checks.
Targeted Arc counts, Weak expiration, native final-release callbacks, lock/FD
release, and task cancellation/join assertions cover important ownership paths.
These checks do not claim that a global leak detector has passed.

## Port-level compatibility work

The batch leaves the compiler unchanged. Where generated cleanup or ownership
inference did not preserve the source lifetime, the V ports use explicit
destructors, ordinary owning functions, scoped helpers, or explicit transfer
operations. Typed optional-owner slots avoid duplicate owning payloads during
partial extraction. Borrowing entry points carry apostrophe lifetime parameters.
The individual adapter guides explain their relevant public API adaptations.

A standalone formatter already available from the preceding batch was used only
for source formatting before final gates. The production compiler, its source
checkout, and its executable hash were not changed to accommodate formatting.

## Specific lifetime adaptations

The current checker does not reproduce every Rust rejection through returned
references, Result wrappers, or nested generic constructors. The batch closes
observed storage-lifetime gaps in its public APIs: metrics argument text is an
independent owned value; serialized color text has an explicit owner; input
payload references are tied to a concrete owning receiver; and App contexts,
entity leases, and their exposed App views retain the native state they access. These are port-level
changes, documented by module. The positive controls and sanitizer regressions
exercise the adapted storage lifetimes, while negative fixtures prove the
expected move and escape rejections on their actual APIs.

## Combined-program import order

On this exact upstream compiler, the unchanged synthesis/Anthropic positive
controls are sensitive to import order. Importing `predictionanthropic` before
`predictionsynthesis` reports moved `messages[0]` parameters inside the streaming
forwarders; importing synthesis before Anthropic compiles the same source bodies
and assertions with the same ownership flags. The combined example preserves the
source-rank order, placing rank 435 before rank 455, and both its normal and
sanitized builds validate that order. No ownership flag, compiler source, or
production forwarding implementation was changed to avoid the diagnostic.
The example header records this observed integration constraint.
