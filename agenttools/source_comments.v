// SPDX-License-Identifier: GPL-3.0-or-later
module agenttools

// Complete original production-comment ledger from the pinned Rust source.
// Executable implementations adapt these explanations to V ownership and UI2.
// Source line 43
// /// Deserialize a value that may have been provided as a JSON-encoded string
// Source line 44
// /// instead of the structured value. Some models occasionally stringify nested
// Source line 45
// /// arguments, so we accept either form.
// Source line 104
// /// Every built-in tool name, determined at compile time.
// Source line 140
// /// Returns whether the tool with the given name supports the given provider.
// Source line 150
// /// Returns whether the tool with the given name may be provided to an
// Source line 151
// /// agent in a restricted workspace. Unknown tools (e.g. MCP tools) are
// Source line 152
// /// considered allowed.
// Source line 162
// /// A list of all built-in tools
// Source line 184
// // Adding a tool here (and constructing it in `Thread::add_default_tools`) is
// Source line 185
// // not enough to make the model actually receive it. Three further gates will
// Source line 186
// // silently drop the tool rather than fail to compile:
// Source line 187
// //
// Source line 188
// // 1. `assets/settings/default.json`: the `write` and `ask` agent profiles each
// Source line 189
// //    carry an explicit `tools` allowlist. `Thread::enabled_tools` filters out
// Source line 190
// //    any tool not present there with value `true`, so it never reaches the
// Source line 191
// //    model.
// Source line 192
// // 2. `test_all_tools_are_in_tool_info_or_excluded` in
// Source line 193
// //    `crates/settings_ui/src/pages/tool_permissions_setup.rs`: every tool must
// Source line 194
// //    be in the permission-UI `TOOLS` list (if it calls
// Source line 195
// //    `decide_permission_from_settings`) or in `EXCLUDED_TOOLS`.
// Source line 196
// // 3. `tool_feature_flag_enabled`: some tools are gated behind a feature flag and
// Source line 197
// //    are dropped unless it is active. The agent-profile UI uses the same gate so
// Source line 198
// //    it never offers a tool the agent can't actually use.
// Source line 226
// /// Some built-in tools are gated behind a feature flag and only become usable
// Source line 227
// /// once that flag is active. Tools without a flag are always available.
// Source line 228
// ///
// Source line 229
// /// This is the single source of truth for that gating: `Thread::enabled_tools`
// Source line 230
// /// uses it to decide what the model receives, and the agent-profile
// Source line 231
// /// configuration UI uses it to decide what to offer — so the UI can never list
// Source line 232
// /// a tool the agent would silently drop (see #56778).
