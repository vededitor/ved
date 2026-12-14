module contexttoolregistry

// Original production documentation retained with the translated APIs.

// Rust source line 13.
/// Maximum number of characters to show from a tool argument in the

// Rust source line 14.
/// collapsed tool-call header. Longer values are truncated with an ellipsis.

// Rust source line 17.
/// Generates a tool ID for an MCP tool that can be used in settings.

// Rust source line 18.
///

// Rust source line 19.
/// The format is `mcp:<server_id>:<tool_name>` to avoid collisions with built-in tools.

// Rust source line 468.
/// Builds the header label shown for an MCP tool call. When the input is an

// Rust source line 469.
/// object with a single string-valued field, the value is inlined next to the

// Rust source line 470.
/// tool name so the primary argument (e.g. a URL, path, or query) is visible

// Rust source line 471.
/// without expanding the input block — matching the UX of built-in tools like

// Rust source line 472.
/// `Fetch`. All other shapes fall back to the tool name alone.
