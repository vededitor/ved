# Batch 19 compiler provenance

The compiler was refreshed from unmodified upstream V for this translation run
with `bash scripts/update_v.sh`. These identifiers record the executed checks;
they are not a version pin for later work.

| Item | Recorded identity |
| --- | --- |
| Version | `V 0.5.3 a00ad8d` |
| Upstream source revision | `a00ad8d85bae2603dac4efb7081d614bdf7ae6ac` |
| Compiler | `build/toolchain/v/v` |
| Ownership checker | Integrated, enabled with `-ownership` |
| Embedded source revision | `a00ad8d` |
| Bootstrap revision | `ccf8a58f0bcd6d889391ca1b275d7c1aad5999b1` |
| Compiler SHA-256 | `83a7089988869015bec1c8e26ece63fae6d87381cf8b64e93125ee5288b51d89` |
| Upstream modified | `false` |

The validator checks the actual compiler's embedded revision, executable hash,
version and clean tracked upstream source. The collector requires every module
receipt to identify that same compiler and normalized environment. No compiler
patch, older compiler or disabled ownership pass was used to make a port compile.

## Build and execution checks

Every selected module is compiled with all production declarations enabled:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none
-no-parallel -W -no-skip-unused
```

Behavior executables and imported positive ownership controls run normally and
with GCC AddressSanitizer and UndefinedBehaviorSanitizer. Negative controls must
fail at their marked line with the expected move or lifetime diagnostic.
`TMPDIR` points inside `build/` so the build does not depend on a host `/tmp`.

The combined example adds `-parallel-cc` and sets `VJOBS=1`. This splits generated
C into upstream-managed translation units while limiting native compiler memory
use. The collector freshly compiles and executes the combined program in both
normal and sanitized configurations after verifying module, dependency, source
map, compiler and per-module receipt hashes.

Sanitizer leak detection is disabled. Concrete release checks use native counters,
Arc strong counts and Weak expiry, and ASAN poison probes for original owned
buffers. These checks cover the resource lifetimes exercised by the tests.

## Ownership adaptations verified in this run

The port uses current apostrophe lifetime syntax, consuming owners, explicit
clones and native `sync.arc` shared ownership. Native and sibling services have
typed adapters so the translated local logic can compile independently.

Observed cleanup lowering required explicit destruction of some owned fields
inside custom `Drop` implementations. These implementations reset the original
owning fields or separate a scalar native resource into its own `Drop` value,
allowing the enclosing aggregate to release its other fields. Release tests check
the original resource or allocation, rather than a temporary cloned value.

The accessibility subtree uses an owning lease: construction consumes the node
builder and `finish()` returns it. This enforces the source's exclusive mutable
access through move checking. The negative control rejects accessing the moved
builder while the subtree owns it.

Documentation action lookup is a borrowed `Resources` receiver method with an
explicit return lifetime. Its negative control rejects an action reference that
escapes local resources. The matching positive control retains the owner while
using the borrowed action.

These are checks of the actual APIs and compiler used in this batch. They do not
establish complete equivalence between the current V ownership checker and Rust's
borrow checker.

Formatting used a separate formatter built from the same unmodified upstream
source through the plain bootstrap path; that formatter was never used as the
validation compiler.

Ownership documentation for the validated source revision:
[doc/ownership.md](https://github.com/vlang/v/blob/a00ad8d85bae2603dac4efb7081d614bdf7ae6ac/doc/ownership.md).
