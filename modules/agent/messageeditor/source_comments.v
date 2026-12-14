// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module messageeditor

// message_editor.rs:L209:C001
// // This may be called synchronously from inside a `MessageEditor`

// message_editor.rs:L210:C002
// // update (e.g. when pasting a slash command triggers completions),

// message_editor.rs:L211:C003
// // so we defer the emit to avoid a reentrant update panic.

// message_editor.rs:L253:C004
// /// Emitted when the user opens slash-command autocomplete in this

// message_editor.rs:L254:C005
// /// editor. Used by `ThreadView` to fire the global-skills scan

// message_editor.rs:L255:C006
// /// trigger; see `NativeAgent::ensure_skills_scan_started`.

// message_editor.rs:L257:C007
// /// Emitted when the user confirms a local slash command (scrolling,

// message_editor.rs:L258:C008
// /// exporting, feedback) in this editor's completion popup. `ThreadView`

// message_editor.rs:L259:C009
// /// handles it by running the corresponding action; see

// message_editor.rs:L260:C010
// /// `handle_message_editor_event`.

// message_editor.rs:L270:C011
// /// Each command type defines how its entries are invoked, and only `command` entries are

// message_editor.rs:L271:C012
// /// invoked as `/name`. ACP forbids showing any other type as a slash command, including

// message_editor.rs:L272:C013
// /// types Zed doesn't know. `AcpThread` keeps the complete list.

// message_editor.rs:L366:C014
// // A bitmap and image files in the clipboard are usually the same image (e.g. a

// message_editor.rs:L367:C015
// // screenshot saved to a temporary file), so skip image files when there's a bitmap.

// message_editor.rs:L814:C016
// // Two acceptance paths:

// message_editor.rs:L815:C017
// //

// message_editor.rs:L816:C018
// // 1. Direct name match. Covers bare slash commands

// message_editor.rs:L817:C019
// //    (`/help`), MCP prompts that were prefixed at the

// message_editor.rs:L818:C020
// //    agent because of a server-name collision

// message_editor.rs:L819:C021
// //    (`/github.create_pr`), and skills (whose bare name

// message_editor.rs:L820:C022
// //    is registered for the unqualified `/<name>` form).

// message_editor.rs:L821:C023
// //

// message_editor.rs:L822:C024
// // 2. Trusted native skill scope qualifier `/<scope>:<name>`. The popup

// message_editor.rs:L823:C025
// //    inserts this colon-separated form to disambiguate

// message_editor.rs:L824:C026
// //    same-named skills, so the validator splits on the

// message_editor.rs:L825:C027
// //    LAST `:` to recover scope + bare name. Skill

// message_editor.rs:L826:C028
// //    names are restricted to `[a-z0-9-]+` (no colons),

// message_editor.rs:L827:C029
// //    so the rightmost colon is always the scope/name

// message_editor.rs:L828:C030
// //    boundary — this lets scope labels (e.g. worktree

// message_editor.rs:L829:C031
// //    root names) themselves contain colons. The

// message_editor.rs:L830:C032
// //    scope is allowed to be empty: `/:<name>` is the

// message_editor.rs:L831:C033
// //    qualified form for a global skill (see

// message_editor.rs:L832:C034
// //    `SkillSource::scope_prefix`). The validator then

// message_editor.rs:L833:C035
// //    checks the `available_skills` slice for an entry

// message_editor.rs:L834:C036
// //    whose `skill.name` matches the bare name and

// message_editor.rs:L835:C037
// //    whose `skill.source` equals the typed scope

// message_editor.rs:L836:C038
// //    (including empty for globals). Without this

// message_editor.rs:L837:C039
// //    branch, every autocomplete pick of a same-named

// message_editor.rs:L838:C040
// //    skill would be rejected as "not supported"

// message_editor.rs:L839:C041
// //    before reaching the resolver.

// message_editor.rs:L872:C042
// /// Render the available-commands list for error messages. Trusted native skills

// message_editor.rs:L873:C043
// /// are shown in their qualified `/<scope>:<name>` form so users

// message_editor.rs:L874:C044
// /// see the exact text the popup would insert — otherwise the

// message_editor.rs:L875:C045
// /// listing would contain confusing duplicates like `/foo, /foo`

// message_editor.rs:L876:C046
// /// when both a global and a project-local skill share a name.

// message_editor.rs:L877:C047
// /// Globals carry an empty scope and so render as `/:<name>`.

// message_editor.rs:L968:C048
// /// Snapshots the editor's current draft into a list of `ContentBlock`s

// message_editor.rs:L969:C049
// /// without awaiting any pending mention resolution.

// message_editor.rs:L1145:C050
// // Insert creases for pasted clipboard selections that:

// message_editor.rs:L1146:C051
// // 1. Contain exactly one selection

// message_editor.rs:L1147:C052
// // 2. Have an associated file path

// message_editor.rs:L1148:C053
// // 3. Span multiple lines (not single-line selections)

// message_editor.rs:L1149:C054
// // 4. Belong to a file that exists in the current project

// message_editor.rs:L1271:C055
// // Handle text paste with potential markdown mention links before

// message_editor.rs:L1272:C056
// // clipboard context entries so markdown text still pastes as text.

// message_editor.rs:L1306:C057
// // Get the actual inserted text from the buffer (may differ due to auto-indent)

// message_editor.rs:L1340:C058
// // Create the confirmation task based on the mention URI type.

// message_editor.rs:L1341:C059
// // This properly loads file content, fetches URLs, etc.

// message_editor.rs:L1364:C060
// // Drop the tx after inserting to signal the crease is ready

// message_editor.rs:L1756:C061
// // This also replaces read-only transcript content; input actions such as

// message_editor.rs:L1757:C062
// // Editor::clear intentionally cannot modify those buffers.

// message_editor.rs:L2168:C063
// /// Walks the editor's creases in order, interleaving plain-text chunks from

// message_editor.rs:L2169:C064
// /// `text` with mention blocks produced from `resolve`.

// message_editor.rs:L2282:C065
// /// Parses markdown mention links in the format `[@name](uri)` from text.

// message_editor.rs:L2283:C066
// /// Returns a vector of (range, MentionUri) pairs where range is the byte range in the text.

// message_editor.rs:L2291:C067
// // Find the matching closing bracket for the name, handling nested brackets.

// message_editor.rs:L2292:C068
// // Start at the '[' character so find_matching_bracket can track depth correctly.

// message_editor.rs:L2299:C069
// // Check for opening parenthesis immediately after

// message_editor.rs:L2305:C070
// // Find the matching closing parenthesis for the URI, handling nested parens

// message_editor.rs:L2316:C071
// // Try to parse the URI as a MentionUri

// message_editor.rs:L2327:C072
// /// Finds the position of the matching closing bracket, handling nested brackets.

// message_editor.rs:L2328:C073
// /// The input `text` should start with the opening bracket.

// message_editor.rs:L2329:C074
// /// Returns the index of the matching closing bracket relative to `text`.
