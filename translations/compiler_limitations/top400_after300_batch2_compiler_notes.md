# Compiler observations for the second after-300 batch

Validated compiler: unmodified upstream V 0.5.2, revision
`bad3f65fc0ab2d9702967f16ee2c678564bf67c3`. The validation reports fingerprint
their compiler entry point and ownership executable. The managed
update script was run; serial GCC bootstrap recovered the same upstream source
after the default bootstrap failed. No compiler patches or older revisions
were used to make these ports compile.

The final collective run invokes `v_ownership` directly. The regular `v`
launcher delegates `-ownership` to a separately cached compiler; fingerprinting
only that launcher and a sibling executable would not identify its actual
checker. The collective report records the direct ownership executable as its
entry point, disables `.vvmrc` forwarding, selects the C backend explicitly,
and clears test-selection and check-selection environment overrides. Earlier
focused receipts retain their historical commands; the collective receipt
supersedes them for final publication validation.

## Destruction and lifetime representation

Generated-C inspection and exact Arc-count tests showed that, in this compiler,
some `drop_owned(self.field)` calls inside a borrowed `mut self` destructor
clone a field and destroy the clone. Ports with custom destructors instead
release Arc fields directly and replace owned collection/string fields with
empty values. Task/collector completion explicitly consumes retained captures
where necessary to match destruction of Rust async frames. Behavior tests
check strong counts and Weak expiry where shared handles are modeled.

The workspace settings sanitizer run also exposed a partial optional-owner
extraction problem: `value := result.value?` copied an owning settings payload,
then generated cleanup for both aliases. `ParseResult` now keeps that payload
private. `clone_value()` borrows and makes an independent owned copy;
`into_value()` consumes the complete result, transfers the optional payload,
and destroys its diagnostics. Generated-C inspection and sanitizer regressions
verify these paths, including retained diagnostics and values surviving their
input scope. Destructors remain enabled.

Borrowed chunk split results and shell argument views retain their original
owner through named wrappers/accessors. Negative fixtures check actual moved
owner and local-storage escape diagnostics at exact source lines. The validator
does not accept a diagnostic phrase merely appearing in a source comment.

## Observed upstream checker gap

The current ownership checker still accepts the separate reproducer
`top400_after300_batch2_borrow_after_move.v.txt`: passing `&style` through
`syntax_overrides` after the owning style has already been consumed. This was
verified with `v -ownership -check`; the compiler returned success. The invalid
program was not executed. Direct field reuse after the same move is rejected
and is covered by the module's negative fixtures.

This is an upstream enforcement limitation, not a permitted ownership pattern
in these ports. Production code does not borrow consumed values. Passing
`-ownership` and the included negative suites should not be interpreted as
proof that this compiler rejects every invalid Rust ownership pattern.

## Validation scope

The reports cover production compilation of each selected module, focused
behavior tests, ASan/UBSan runs, and the combined ten-module example. Leak
detection is disabled for sanitizer runs: upstream V standard-library modules
retain their value/GC behavior under ownership mode, and the suite uses
`-gc none`. Native platform shapers, Tree-sitter, project services and other
missing modules remain explicitly documented typed integration boundaries.

The validator performs fresh executions, rejects optimized Python, and records
the compiler revision and binary hashes, normalized environment, source audit,
validation-script hashes, translation-map hashes, module/dependency file sets,
and example fingerprint. It checks these inputs again after the entire run.
Expected ownership failures must identify the intended diagnostic at the marked
source line. The known checker-gap program is compiled only and never executed;
an unrelated compiler failure is not counted as an ownership rejection.

The final report combines verified per-module receipts with fresh normal and
sanitized runs of the ten-module example. Nine module suites passed before the
workspace optional-owner issue stopped the initial collective run. That failed
run is retained in `top400_after300_batch2_pre_fix_validation.json`; its completed
module rows are preserved in the nine scoped receipts. Workspace settings was
rerun after correction. The finalizer checks the exact files, test and fixture
inventories, inputs, compiler, and archived evidence before accepting those
receipts. It does not describe the nine unchanged suites as newly rerun tests.
