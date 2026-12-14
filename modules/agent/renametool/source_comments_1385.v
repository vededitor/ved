module renametool

// Source comments: crates/agent/src/tools/rename_tool.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L14: Renames a symbol across the project using the language server.
// L15:
// L16: This performs a semantic rename, updating all references to the symbol across all files in the project. The language server determines which occurrences to rename based on the symbol's type and scope.
// L17:
// L18: Before using this tool, use read_file or grep to find the exact symbol name and line number.
// L21: The symbol to rename.
// L24: The new name for the symbol.
