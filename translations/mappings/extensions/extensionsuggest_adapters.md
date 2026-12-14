# extensionsuggest translation adapters

## Source and scope

`crates/extension_suggest/src/extension_suggest.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 867). All production functions and comments are mapped in the adjacent translation JSON. Inline Rust tests are replaced by focused V behavior tests.

## External integration

All 69 extension groups and 251 path suffixes are reproduced exactly. Filename lookup precedes extension lookup; matching is case-sensitive. Arc allocations are shared across suffixes of a single extension. The Rust OnceLock becomes an explicit immutable Registry: construct once with suggested_extensions() and retain at application scope. RelPath is represented by a borrowed normalized slash-separated relative path. Additional-language suggestions return an owned copy instead of a reference to process-static data.

## Ownership

Registry owns the suffix map and its Arc handles. Lookups borrow both path and Registry, then clone only the matched Arc and move the matched filename into a new Arc. SuggestedExtension.clone adds strong owners to the same allocations. Returned suggestions remain valid after the Registry is dropped.

## Validation

Unmodified V 0.5.3 `cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`: production shared build with `-ownership -gc none -no-skip-unused -W`; three behavior groups compiled directly from `behavior_test.v` with ownership and ran successfully; imported positive fixture ran successfully; moved-owner fixture was rejected as expected. These checks validate the module and adapter behavior, not a native desktop attachment.
