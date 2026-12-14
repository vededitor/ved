# Edit-prediction prompt formatting translation

Rank 200, `crates/edit_prediction_cli/src/format_prompt.rs`, is translated in
`formatprompt`. Its 18 production functions and 50 source comments are covered.

The module implements teacher and teacher-jumps prompt construction, response
parsing, cursor-region extraction, code-fence extraction, history truncation,
related-file selection and budgeting, marker placement order, diagnostics
selection, and provider-specific orchestration. Byte ranges preserve Rust's
UTF-8 byte offsets, while inclusive/exclusive row types remain explicit.

Examples own their prompt inputs, output strings, related-file excerpts and
events. Formatting APIs borrow those aggregates. Updating a prompt uses an
exclusive mutable borrow. The orchestration function consumes a real
`sync.arc.Arc[AppState]` and clones that shared owner for context retrieval,
matching Rust's `Arc<EpAppState>` transfer.

`Host` names every external operation from `zeta_prompt`, `headless`, `example`,
`language`, `progress` and `prompt_assets`. Missing adapters return explicit
errors or the source's optional-not-found result. The portable context-retrieval
callback completes before formatting proceeds, preserving the Rust async/await
dependency order; a native host supplies its executor integration. No source-local
formatting, extraction, budget-selection or response-parsing function is a stub.

`SnippetMarkers` and the typed related-file structures carry the data needed by
the external hashed-region formatter. Native adapters provide the full hashing,
patch assembly, unified-diff generation, cursor mapping, prompt assets and
token-format implementations. The marker prefix matches the existing
`zetaprompt` port (`<|marker_`).

The Rust `str::lines` and Unicode `str::trim` behavior is preserved explicitly:
CR is removed only from CRLF terminators, a final unpaired CR remains content,
and Unicode whitespace is recognized around closing fences and `NO_EDITS`.
The saved-prompt excerpt helper keeps its owned temporary strings in one lexical
scope, avoiding duplicate cleanup emitted by the current V backend for the
equivalent nested return. Malformed saved sections still return `none`; only an
absent section uses the prompt-input fallback.

The translation also materializes numeric values taken through borrowed
aggregates before putting them in options and types optional callback arguments
explicitly. These source adaptations keep ownership checking enabled and do not
modify the V compiler.

Compile every declaration using the current unmodified upstream V:

```sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -ownership -W -gc none \
  -cc gcc -nocache -no-parallel -no-skip-unused -shared \
  -o build/libformatprompt.so formatprompt
```

Actual build and behavior results are recorded in `format_prompt_validation.json`.
