// SPDX-License-Identifier: GPL-3.0-or-later
//
// Provenance of the V language assets and behavior:
//
// - queries/*.scm, snippets/v.json and config.toml are ported from
//   metif12/zed-vlang (MIT), which follows vlang/vscode-vlang (GPL-2.0) for
//   its TextMate scopes. The queries target undivisible/tree-sitter-v (ISC).
// - The VLS adapter behavior (VLS_V_COMMAND, settings forwarding, completion
//   labels, MCP context servers) follows zed-vlang's src/lib.rs (MIT) and the
//   capabilities documented by vlang/vls (GPL-2.0).
// - The task presets mirror the task enum of vscode-vlang (GPL-2.0).
//
// Only data and behavior were taken from the GPL-2.0 projects; no GPL-2.0
// source code was copied into this GPL-3.0-or-later module.
module vlang
