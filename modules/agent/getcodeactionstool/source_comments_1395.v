module getcodeactionstool

// Source-comment reference for rank 1395.
// Upstream: crates/agent/src/tools/get_code_actions_tool.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L13: Gets the list of available code actions at a symbol location from the language server.
// L14:
// L15: Code actions include quick fixes, refactorings, and other automated transformations suggested by the language server (e.g. "Add missing import", "Extract to function").
// L16:
// L17: Returns a numbered list of available actions. Use apply_code_action with the corresponding number to apply one.
// L18:
// L19: Before using this tool, use read_file or grep to find the exact symbol name and line number.
// L22: The symbol to get code actions for.
