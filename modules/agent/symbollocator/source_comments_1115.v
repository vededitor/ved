module symbollocator

// Source comments: crates/agent/src/tools/symbol_locator.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L12: Identifies a specific symbol (declaration or usage) in the source code.
// L13:
// L14: Use the file path, line number, and symbol name from file outlines, grep results, or other tool outputs to populate these fields.
// L17: The relative path of the file containing the symbol (e.g. "crates/editor/src/editor.rs").
// L20: The 1-based line number where the symbol appears. Use the line numbers from file outlines or grep results.
// L23: The name of the symbol (function name, type name, variable name, etc.)
// L102: Searches for `needle` in a char iterator, returning the byte offset of the
// L103: first occurrence without collecting the full iterator into a string.
// L104:
// L105: Equivalent to [`str::find`]
// L137: Resolves this locator into a concrete buffer and position.
// L138:
// L139: Opens the file at `file_path`, then searches for `symbol_name` on the
// L140: specified `line`. Returns an error if the file can't be found, the line
// L141: is out of range, or the symbol name doesn't appear on that line.
// L142: If the symbol name appears multiple times on the line, uses the first
// L143: occurrence.
// L212: limited character sets to increase odds of finding matches
