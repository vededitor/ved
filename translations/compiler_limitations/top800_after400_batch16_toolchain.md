# Ownership compiler used for batch 16

The batch uses the repository's managed compiler workflow,
`bash scripts/update_v.sh`, and the integrated production ownership compiler at
`build/toolchain/v/v`. The compiler checkout was refreshed from upstream and
built without source modifications or historical patches.

| Identity | Observed value |
| --- | --- |
| Version | `V 0.5.3 62aae15` |
| Full upstream revision | `62aae152803a97022b02aac7528ad01ff333ccbe` |
| Executable SHA-256 | `df8875a252b241c70b0effe1c9763aeeffa87c5f11786488e68ccf5a47ec0365` |
| Compiler entry point | `v` |
| Alternative ownership delegate | None |
| Compiler checkout changes | None |

The source of the ownership contract is
[upstream ownership.md at this revision](https://github.com/vlang/v/blob/62aae152803a97022b02aac7528ad01ff333ccbe/doc/ownership.md).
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

The integrated compiler's attempted `vfmt` build encountered upstream ownership
errors. An ordinary formatter was subsequently built from the same unmodified
checkout through its upstream bootstrap C source. It was used directly for
formatting; the production validation compiler and its executable hash remain
unchanged. Formatting was performed before each affected source's final gate.
