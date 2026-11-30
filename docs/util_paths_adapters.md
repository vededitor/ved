# Rank 68: utility path adapters

The translation covers `crates/util/src/paths.rs` from Zed `1ee5d079e0c70319134f3579db345be210b808bb`, production lines1–1604: 68 bodies, six extension-trait declarations, 294 comments and25 macro invocations. The inline Rust test module1605–3716 is excluded from production; focused executable V regressions include its boundary cases. The source crate is Apache-2.0, preserved in all V headers.

## Implemented local behavior

`Path` owns OS-encoded bytes and an explicit `PathStyle`. Unix byte paths can be non-UTF8; Windows input validation accepts WTF-8 with unpaired surrogates, while rejecting separately encoded surrogate pairs. Component parsing preserves disk, verbatim-disk, UNC, verbatim-UNC, device and other verbatim prefixes. Prefix equality follows parsed Rust components, including ASCII drive-letter folding while keeping ordinary components and UNC server/share names case-sensitive. `normalize_path`, strict `normalize_lexically`, subtree insertion/containment, exact suffix stripping, hidden/multiple extensions, WSL conversion and URL path conversion remain local V code.

`parse_position` implements the source regex's alternatives, greediness and anchors as named V helpers. Its first `:(row,column)` alternative is intentionally unanchored at the end. Successful captures use Unicode-trimmed input; the fallback reparses the original string, preserving whitespace and path separators. u32 overflow is an absent row/column independently. Literal-path canonicalization takes priority over suffix parsing, then the local parent walk finds an existing prefix and appends missing children in reverse order.

Natural numeric comparison preserves u128 overflow's lexical fallback and the leading-zero length tie. Natural sorting lowercases ASCII only; the separate extension/case-group branches use full Unicode contracts. Directories participate in extension comparisons to preserve transitivity; mixed mode retains the source's deferred whole-path tie-break. Standard path extension sorting remains case-sensitive.

`PathWithPosition`'s Serde derive has explicit `position_serialize` and `position_deserialize` functions: path is a Unicode string; absent row/column serialize as null; decoding requires path, rejects null/non-string paths, out-of-range or noninteger u32 values and duplicate known fields, and tolerates unknown fields. This retains the wire shape independently of V's owning path representation.

## Missing external services

| Contract | Required host behavior | Local logic retained |
|---|---|---|
| `PathHooks.home` | `dirs::home_dir`, returning an owned path or failure | Lazy one-time cache; exact crate-test home paths; compaction platform gate |
| `PathHooks.current_dir`, `canonicalize` | Native canonical paths and original failure conditions | First literal attempt, suffix parse, parent walk, fallback and error context |
| `PathHooks.simplify` | Exact `dunce::simplified` semantics | Windows-only simplification; verbatim UNC rewrite; reuse existing Arc when unchanged |
| `PathHooks.quote` | Exact requested `ShellKind::try_quote` behavior | Invalid UTF8 and quote-failure context remain distinct |
| `GlobHooks.compile` | `GlobBuilder` syntax/errors and requested `backslash_escape` | Strict vs lenient collection; invalid-pattern callback; ownership of earlier successful compilations |
| `GlobHooks.combine`, `matches` | Exact `GlobSet` compilation and matching, including platform separators | Relative source filtering, prefix/suffix shortcut, relative-path trailing separator retry, standard-path single query |
| `UnicodeHooks` | Rust-version full Unicode lowercase expansion, Lowercase/Uppercase/Decimal_Number properties and Debug printable-character membership | ASCII fast paths, ordering, suffix capture selection, UTF8/WTF8 decoding and debug escaping |
| `Url.reserve` | Fallible reservation returning the actual owned empty byte buffer with at least the requested capacity, or an allocation error | Reservation is attempted at the source location; the V loops populate this returned backing buffer and propagate failure before decoding |
| `Url` | A validated `url::Url` snapshot with canonical scheme/host and percent-encoded path segments, including whether a base/path segment iterator exists | Host restrictions, runtime path style, percent decoding, strict UTF8, encoded drive rules and slash handling |

Missing callable services return explicit adapter errors or panic where the Rust surface has no error return. They do not claim successful native work. Empty default glob sets are the source-defined match-nothing value. The test glob backend recognizes only explicitly exercised patterns; it is a deterministic fixture, not a substitute production glob engine. No real filesystem, shell or network operations are run by the tests.

## Ownership contracts

Every module build requires actual `-ownership`. `Path`, `RemotePathBuf`, `PathWithPosition`, `PathMatcher` and returned collections are owning aggregates. Mutations borrow with `mut`; read operations take explicit borrows; constructors, path mapping and protocol conversion consume their inputs. Exporting a field from a consumed aggregate uses an independent clone where needed to avoid the pinned compiler's partial-move cleanup defect.

`SharedPath` and `SanitizedPath` hold real `sync.arc.Arc` storage. Unchanged consuming casts preserve allocation identity and owner counts. Returned Rust borrowed path/string projections are represented as owning snapshots; they may outlive the original owner safely. `sanitized_cast_arc_ref` returns a retained Arc rather than an escaping borrowed Arc. The `Context` home cache is shared across cloned contexts and guarded by `sync.Mutex`; each context represents one native configuration/application instance.

Glob service, pattern and set handles have actual reference-counted `NativeLease` values. The release callback runs at the final strong owner. The host must keep any compiled-set dependencies alive in its set lease; borrowed pattern handles passed to `combine` are valid only for that call. A callback must not retain a raw pointer into a borrowed V argument. Clone/retain an owner when handing data to native storage.

## Platform and allocation boundaries

Both Unix and Windows algorithms are executable on the Linux validation host through explicit styles and platform values. Windows native filesystem/dunce/shell adapters and browser URL parsing are not implemented here. The explicit fallible `Vec/String::try_reserve` operations use `Url.reserve` and return an owned byte buffer, retaining the source error path. Subsequent V allocation behavior follows its runtime policy. Allocation leak detection is outside the ASan gate: non-builtin V standard-library internals retain their documented GC policy. Native resource lifetime is established separately by exact acquisition/final-release counts and weak-owner checks.

The owned snapshots used for borrowed projections add allocations, and component comparison currently materializes component arrays. The lowered suffix matcher can rescan a long unsuccessful run of colons and has a quadratic worst case, unlike the Rust regex engine's bounded linear search. The differential check establishes capture results for its recorded cases; it is not a throughput or complexity benchmark. These costs do not change the path or suffix results.

## Rust derived equality, ordering and hashing

Use `position_equal` and `sanitized_equal` for the Rust `Eq`/`PartialEq` contracts. They compare parsed path components, so separately allocated paths with equivalent separator spellings and disk-letter casing remain equal. These helpers deliberately represent semantic path values; V's storage-oriented aggregate comparison is not this contract.

`sanitized_compare` and `sanitized_partial_compare` delegate the exact `std::path::Path::cmp` primitive to `PathOrderHooks`. The callback returns -1,0,1 for Less,Equal,Greater; the partial comparison always returns a value. `sanitized_hash` delegates the one underlying path. `position_hash` writes its path,row,column in source field order. `HashHooks.path` and `option_u32` are the exact native `Hash` primitives, preserving component equivalence, Option discriminants and the selected hasher's encoding. `Hasher` owns a unique `NativeLease`, has no clone API, and requires a mutable borrow for writes. Tests compare separately allocated component-equivalent values, record write order and verify final native hasher release.

All eight source derive sites are recorded separately from the production body inventory. `clone_position`, `clone_remote_path`, `clone_matcher` and `clone_wsl_path` make independent owned strings or retain real Arc owners as appropriate. Explicit Debug helpers preserve compact Rust struct/field names, source field order, enum variant spelling and `Some(n)`/`None`. These string-returning helpers expose compact Debug output; integration with a host formatter's alternate/width flags remains a formatter boundary. `wsl_path_equal` retains raw `OsString` byte equality, so repeated separators are significant there. Sort enums use V's ordinary value-copy and equality behavior, with explicit Rust defaults and Debug spellings; the unit `NormalizeError` has explicit equality and Debug helpers.
