# Ownership in ranks 45, 47 and 49

The `displaymap`, `markdownpreview` and `hoverpopover` ports are compiled with
`-ownership -enable-globals -nocache -no-parallel`. The compiler executable is
the same artifact recorded for ranks 50/52/54; its SHA-256 hash was verified
before use. [The toolchain record](ranks_45_47_49_toolchain.json) identifies it
and links the matching [V ownership documentation](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).

## Mapping Rust ownership into V

| Rust ownership boundary | V representation |
| --- | --- |
| Owned state, requests, strings and collections | Owning values transferred to consuming parameters or returned to their new owner |
| `&self`, `&str` and immutable collection inputs | Explicit borrowed parameters; no unchecked returned raw views are exposed |
| `&mut self` and exclusive updates | `mut` parameters; callers retain their owning value after the call |
| `Arc` and strong entity handles | `sync.arc.Arc` with explicit cloning for another owner |
| `Weak`, weak entities and weak asynchronous captures | `sync.arc.Weak`; completion paths check whether the target still exists |
| Reference-counted native resources | A typed strong handle whose final release invokes its host callback exactly once |
| Shared highlights and retained snapshots | Shared owners or explicit independent clones according to the source boundary |
| Tasks and move closures | Owning continuation state containing the request/capture leases needed until completion or cancellation |
| A bounded borrowed string prefix | Borrow the input and return independently owned bytes |
| A borrowed display-coordinate converter | Retain cursor state only; each mapping explicitly borrows its snapshot and resets cursors when snapshot identity changes |

Native integer identifiers are routing information. The V strong and weak
handles provide ownership behavior; an identifier alone retains no resource.

## Compiler-specific lowering

These ports follow the observed compiler constraints documented in
[the ranks 44/46/48 ownership guide](ranks_44_46_48_ownership.md). Ordinary
functions carry ownership-sensitive method implementations where the pinned
compiler's imported-method metadata does not preserve local cleanup or
ownership of returned values. Thin wrappers are used where the resulting
lifetime behavior is validated.

Optional native owners and borrowed map entries need explicit ownership
acquisition before their payload is destructured. The ports use owning
containers, transfer through extraction, or explicit clones at those boundaries.
They do not disable ownership diagnostics to make a build pass.

Ownership checks also distinguish collection parameters from explicit owning
structs. A raw array parameter did not reject caller reuse at a boundary that
intended to consume its editor payload. Such consuming inputs use an owning
wrapper, with a negative fixture through the actual public API. Borrowed
collection inputs retain independent copies when the callee must store them.

### Returned-view provenance

The negative checks exposed a limitation in the pinned compiler: some returned
borrowed string views and structs containing a returned source reference did
not prevent moving the original owner while the view remained live. Adding an
explicit lifetime alone did not repair that check.

The hover helper therefore borrows its input and returns a bounded, independently
owned prefix. Its caller can safely move the original string after the call.
The display converter stores no snapshot reference: every mapping call borrows
the supplied snapshot, and a different snapshot identity resets all retained
cursor positions. A caller cannot map using a moved snapshot because the
explicit borrow at that call is rejected. These are deliberate API lowerings;
the ports do not claim that the compiler enforces the unsupported returned loans.

The compiler smoke validation exercises an owning aggregate's borrowed read
and consuming call, scope cleanup of an Arc clone, and Weak expiration after
the last strong owner leaves scope. A separate invalid program must be rejected
when it reads an aggregate after a consuming call. Module checks exercise the
public ownership boundaries and actual resource release behavior.

## External dependencies

Source-local production logic belongs to the translated modules. Missing native
and sibling services have typed adapter contracts, described in these guides:

- [Display map adapters](display_map_adapters.md)
- [Markdown preview adapters](markdown_preview_adapters.md)
- [Hover popover adapters](hover_popover_adapters.md)

The host must supply the external operations needed by a particular execution
path. This batch validates the three modules with focused fixtures and a
combined production example. It does not establish a native Zed GUI or migrate
the older modules' lifetime syntax to the current compiler.

## Repeating validation

```sh
export V_COMPILER=/absolute/path/to/v_ownership
./scripts/build_ranks_45_47_49.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_45_47_49.py /path/to/pinned/zed
for module in displaymap markdownpreview hoverpopover; do
  ./scripts/test_${module}.sh
  python3 scripts/check_${module}_ownership.py
done
./scripts/sanitize_ranks_45_47_49.sh
```

The source audit independently checks byte hashes, all 286 production function
bodies, one trait declaration, 232 comments and 40 macro invocations. Four
display-map test helpers and the trailing inline Rust test modules are excluded
under the existing `top50.txt` rule. Function mappings and preserved comments
demonstrate source coverage; they do not by themselves prove behavior.
The audit also compares the preview migration and queries with the exact Rust
SQL, then exercises replacement, BLOB paths, workspace isolation, defaults,
strict column types and cascading deletion in SQLite.

Full-module builds use `-no-skip-unused -shared`, so declarations not reached
by the example are compiled too. The focused regression and ownership checks
cover behavior and lifetime properties separately. Exact results are recorded
in [the validation record](ranks_45_47_49_validation.json).

Each regression suite checks actual native allocation and final-release counts.
The sanitizer runner builds those suites with `-gc none` and GCC AddressSanitizer
to catch invalid accesses and frees. Leak detection is disabled because V's
standard-library allocation policy remains separate from the native leases;
these checks do not claim a whole-program allocator leak audit.
