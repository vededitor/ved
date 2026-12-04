# Streaming edit parser

Port of rank 334, `crates/agent/src/tools/edit_session/streaming_parser.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

All eight production functions are implemented. The parser retains growing-input delta detection, old/new text ordering, simultaneous-field holdback, finalization of prior and unseen edits, UTF-8 boundary repair, and non-final trailing backslash/newline holdback. Every production source comment is indexed in `source_comments.v`; Rust terminology is adapted beside the V logic.

## Ownership and adapters

`StreamingParser implements Owned` owns its state array. Public methods mutably borrow the parser; strings and edit arrays are immutable borrows. Produced event arrays and chunk strings transfer independent ownership to the caller, allowing partial inputs to be dropped after a call. Finalization borrows and mutates the parser, matching Rust's `&mut self`.

Local `PartialEdit` and `Edit` DTOs stand in for the untranslated parent edit-session module. Optional text fields distinguish absence from an explicitly empty value. Edit event variants use a scalar discriminator with the same payload fields; write events retain a single content chunk. Dynamic arrays replace SmallVec, preserving order. The private previous-edit helper returns an empty event array for Rust's None case, which is equivalent for all callers. No production parser behavior is stubbed.

## Validation

Seven behavior groups cover delta ordering, Unicode repair, field reordering and simultaneous fields, prior-edit finalization, unseen empty edits, and final escape/newline flushing. Compile a test file directly to avoid requiring the compiler's separate vtest helper:

```sh
TMPDIR="$PWD/build/tmp" "$V_COMPILER" -ownership -gc none -no-parallel -no-skip-unused -o build/streamingeditparser_tests streamingeditparser/parser_test.v
build/streamingeditparser_tests
```

The enclosing batch report records the actual upstream compiler revision and results. Regenerate source mappings and comments using `python3 scripts/record_streaming_ports.py /path/to/pinned/zed`.
