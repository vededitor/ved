# Map lookup followed by insertion fixtures — rank 767

This module translates all 74 functions and 43 comment tokens from the 573-line
Rust lint input file `tooling/lints/ui/map_lookup_then_insert.rs`, pinned to
`1ee5d079e0c70319134f3579db345be210b808bb`. The complete function/comment inventory
is `docs/maplookuplint_translation.json`; the original diagnostic rationale is
retained in `maplookuplint/source_comments.v`.

The source is a set of lint examples, not the lint implementation itself. Their
runtime behavior is implemented in V: absent/present lookup branches, mutable
updates, lazy defaults, key-derived defaults, set insertion results, vector
appending, borrowed-to-owned key conversions, clone/deref aliases, distinct
collections and keys, deferred insertion, and deliberately nonidentity inherent
conversion methods. Rust and Clippy diagnostic matching is outside this module.

String arguments that Rust takes by value use the `OwnedString` wrapper and
consume their caller owner. This explicit aggregate prevents V from inferring
a borrowed plain-string parameter from a map lookup or insertion body. Collection
arguments use mutable borrows; string and byte slice arguments borrowed by Rust
remain borrowed. Map insertion owns independent key storage. `DisguisedKey` is
explicitly `Owned`, retaining Rust's move behavior for a non-Copy scalar wrapper.
Its inherent `clone` increments and `to_owned` doubles the key; `trait_clone`
separately represents the derived Rust Clone trait's identity copy.

V maps back both HashMap and BTreeMap examples because these fixtures do not
observe ordering or iteration. Membership maps represent sets. Byte-array keys
use a bijective hexadecimal encoding so NUL and invalid UTF-8 bytes remain
distinct and independent of the caller's storage. The source's custom hash
builder changes hashing, not the lookup/insertion results these examples expose.
No general replacement for a sorted collection or Rust hash implementation is
claimed by this fixture module.

`EntryMap` and `CustomMap` are empty fixture types in the Rust source; their
getters still return none and their insertions still do nothing. `EntryMap.entry`
and `global_map` intentionally retain the upstream `unimplemented!()` panic.
The deferred insertion closure is represented by a closed owning capture and
destroyed without being run, so the caller's collection remains unchanged. Its
`run` method preserves the insertion body and receives the mutable map borrow
only if invoked. This avoids the current compiler's missing destruction for
captured lambdas passed to `drop_owned`. The empty entry point is exposed
as `main_fixture` so the library can be imported by a combined example.

Validation compiles every production declaration with V ownership enabled and
runs 16 behavior groups, including dynamically allocated keys, Unicode byte
lengths, binary keys, present/missing branches, distinct-key methods, and the
unused closure. Four negative fixtures reject reuse of consumed string wrappers, their
underlying string on construction, scalar-wrapper keys, and encoded byte keys. An imported positive control verifies borrowed keys and
independent map storage. Behavior and positive-control programs also run with
ASan/UBSan; the receipt identifies the actual unmodified upstream compiler.

```sh
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/validate_after700_batch2.py build/upstream \
  --module maplookuplint --sanitizers \
  --output build/maplookuplint_validation.json
```

## Explicit cleanup checks

The byte encoder owns its scratch array through `ByteScratch`, and `byte_key`
returns an `OwnedString` so callers receive an explicit owner. Lookups and
insertions release their encoded key on every branch. Numeric formatting uses
owned string fields initialized directly from each conversion, avoiding a
compiler-inserted clone that would leave a temporary unowned. Mutated aliases
replace their owned field with an ordinary assignment, which releases the old
string. Both evaluations of a side-effecting key retain separate scoped owners.

`cleanup_test.v` adds focused checks for discarded and invoked captures, present
and missing binary keys, numeric/generated keys, and mutated/cloned aliases.
Building it with `-d track_heap` enables the official compiler allocation hooks
and a fixed-storage tracker in `ownership_checks/heap_checks.h`. Each measured
scope must perform allocations and finish with zero live allocations. The hooks
observe actual frees; they do not alter allocation or cleanup behavior. The same
focused checks are also run with ASan/UBSan. This establishes release for these
source-local paths without claiming that all standard-library allocations under
`-gc none` are leak-free.

```sh
V_SKIP_VVMRC=1 build/toolchain/v/v3_ownership -ownership -nocache -b c \
  -cc gcc -gc none -no-parallel -W -no-skip-unused -d track_heap \
  -o build/maplookuplint_cleanup_heap maplookuplint/cleanup_test.v
build/maplookuplint_cleanup_heap
```
