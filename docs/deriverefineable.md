# Derive Refineable

This module translates rank 708, `crates/refineable/derive_refineable/src/derive_refineable.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The Rust Git blob is `c7c8a91ad9b05d054a94c8ca7f55a54c75150d81`.

`derive_refineable` consumes an owned `DeriveInput` and creates a typed `Generation`. It preserves the first matching attribute, ignored nested-meta parser errors and the paths visited before them, duplicate derivations, field order, field visibility, generic parameters, pre-existing predicates, and one appended Clone predicate per wrapped field. Rust generic defaults are removed from the generated implementation parameters, as in `split_for_impl`.

`Generation.v_source` emits V declarations for the caller's module. The caller imports `deriverefineable` and supplies its translated base structure. The output contains a refinement structure, both sets of `refine`, `refined`, `is_superset_of`, and `subtract` methods, conversion, Default, IsEmpty, `is_some`, optional debug formatting, and optional Serialize behavior. Source-local generation is implemented here; this is not an adapter returning prewritten tokens.

## Ownership

The AST owns its strings and collections; APIs taking references borrow them. `refine` clones selected fields from a borrowed refinement. `refined` consumes the base and refinement, moves each patch field once, and takes present payloads without cloning. The generated conversion consumes its input, and subtraction produces new owned values. `Optional[T]` is a zero-or-one owning container with explicit `clone`, `take`, and lifetime-bound `get`; it supports nested Rust `Option<Option<T>>`, including the distinct states None and Some(None). Tests check reference-counted payloads to ensure replacement, extraction, clone, and release preserve ownership.

## Native boundaries

The missing `syn` and `proc_macro` parser is a typed `Parser` interface. `TokenStream` is owned by that parser, which supplies a fully parsed AST, parse failures, resolved V spellings for generic arguments and opaque types, and the nested-meta callback sequence. No Rust-token parser or compiler plugin is claimed to exist in this module.

`VBackend` handles arbitrary additional derive traits, non-Clone Rust predicates, and native `Default`/`Into` expressions. `BuiltinBackend` implements primitive/Option defaults and calls the naming convention of other generated refinement conversions/defaults. Unknown custom defaults and traits fail explicitly so they cannot silently acquire incorrect zero values or missing behavior. Rust const generics need lowering in the native AST adapter; V emission reports an error for unresolved const parameters. Rust restricted visibility is retained as metadata and conservatively emitted as module-private V access because V does not have the equivalent Rust visibility scopes. Trait paths and generic path arguments remain available to adapters.

`get_wrapper_type` preserves the upstream rule that recursive fields use only the final path segment with a `Refinement` suffix and its generic arguments. Already suffixed names remain unchanged. A qualified Rust Option path is not classified as the special optional field and receives another optional wrapper.

The Serialize path omits None fields and empty recursive refinements, while Some(None) remains an explicit JSON null. Other native serialization policies belong to the additional derive adapter. Debug output omits missing fields and adds the non-exhaustive marker if any field is missing.

## Preserved source quirks

The source comment says `is_some` tests whether all fields are Some, but its body returns true when **any** field is Some. The V emitter preserves that body and the original comment. An empty named struct gives Rust an empty bool-returning `is_empty` body; the emitter reports this invalid source expansion explicitly rather than inventing a result. Only the first `refineable` attribute is visited, and the source ignores a nested-meta parse error after any callbacks that already ran.

## Validation

`behavior_test.v` covers classification and wrapper paths, attribute parsing, bounds and generic metadata, generated branch selection, owned optional resources, parser/backend boundaries, and a generated consumer. The generated consumer executes all emitted method families on required, optional, nested optional, and recursive fields. Both normal and AddressSanitizer/UndefinedBehaviorSanitizer builds use the unmodified V ownership compiler. Imported ownership fixtures require rejection of an already consumed derive input and an escaping borrow, with a separate positive clone/move control. `docs/deriverefineable_translation.json` maps all 17 source functions, including methods inside Rust `quote!`, and all four source comments.

Run the focused gate from the repository root:

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
  python3 scripts/validate_after700_batch2.py build/upstream \
  --module deriverefineable --sanitizers --output build/deriverefineable_validation.json
```
