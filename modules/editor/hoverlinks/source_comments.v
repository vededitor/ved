// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module hoverlinks

// hover_links.rs:L103:C001
// /// Navigate to an LSP-given location whose buffer may not be loaded yet.

// hover_links.rs:L104:C002
// /// Used by inlay-hint hover, code-lens references, and document-link

// hover_links.rs:L105:C003
// /// targets that point inside a workspace file (e.g. `file:///foo#9,16`).

// hover_links.rs:L109:C004
// /// Convert a `documentLink` target URI into a [`HoverLink`], reusing the

// hover_links.rs:L110:C005
// /// existing navigation paths: `file://` URIs go through the LSP location

// hover_links.rs:L111:C006
// /// pipeline (so an optional `#line[,column]` fragment is honored), while

// hover_links.rs:L112:C007
// /// any other scheme is opened as a regular URL.

// hover_links.rs:L162:C008
// // Exclude definition links that points back to cursor position.

// hover_links.rs:L163:C009
// // (i.e., currently cursor upon definition).

// hover_links.rs:L277:C010
// // A file link resolving to the buffer we are already in is not a navigation:

// hover_links.rs:L278:C011
// // opening it returns `Navigated::Yes`, which suppresses the go-to-definition

// hover_links.rs:L279:C012
// // fallback, so the click appears to do nothing. Same rule as

// hover_links.rs:L280:C013
// // `exclude_link_to_position` above, one level coarser — file rather than position.

// hover_links.rs:L541:C014
// // Record the requested position so a mouse move on the same point short-circuits

// hover_links.rs:L542:C015
// // instead of re-querying, even when the server returns no `originSelectionRange`

// hover_links.rs:L543:C016
// // (which would otherwise leave `symbol_range` empty).

// hover_links.rs:L548:C017
// // LSP document links take priority: the server explicitly

// hover_links.rs:L549:C018
// // declares which ranges are clickable, so they are more

// hover_links.rs:L550:C019
// // accurate than the heuristic-based URL/file detection.

// hover_links.rs:L551:C020
// //

// hover_links.rs:L552:C021
// // Resolution is deduplicated by `LspStore`; awaiting here only

// hover_links.rs:L553:C022
// // blocks until either the cached resolved entry is returned or

// hover_links.rs:L554:C023
// // the in-flight `Shared` task completes.

// hover_links.rs:L581:C024
// // LSP-provided document link wins over heuristic URL/file

// hover_links.rs:L582:C025
// // detection at the same position: the server tells us the

// hover_links.rs:L583:C026
// // exact range and target, while `find_url`/`find_file` are

// hover_links.rs:L584:C027
// // best-effort text matches.

// hover_links.rs:L611:C028
// // Always also collect LSP definitions so that cmd-click

// hover_links.rs:L612:C029
// // reveals every applicable target (e.g. a position that

// hover_links.rs:L613:C030
// // carries both a document link and a definition).

// hover_links.rs:L651:C031
// // Clear any existing highlights

// hover_links.rs:L662:C032
// // Even if we have no click target yet (e.g. an

// hover_links.rs:L663:C033
// // unresolved document link), record the link's range

// hover_links.rs:L664:C034
// // so subsequent mouse moves on the same link

// hover_links.rs:L665:C035
// // short-circuit in `show_link_definition`.

// hover_links.rs:L692:C036
// // If no symbol range returned from language server, use the surrounding word.

// hover_links.rs:L705:C037
// // When the server reports no `originSelectionRange`, fall back

// hover_links.rs:L706:C038
// // to the highlighted word as the symbol range so that hovering

// hover_links.rs:L707:C039
// // elsewhere within the same symbol reuses this result instead

// hover_links.rs:L708:C040
// // of issuing another request.

// hover_links.rs:L747:C041
// // When no links are found, we don't want to completely

// hover_links.rs:L748:C042
// // throw away the `HoveredLinkState`, we'll want to at least

// hover_links.rs:L749:C043
// // keep the `trigger_point` around in order to avoid sending

// hover_links.rs:L750:C044
// // multiple requests for the same point.

// hover_links.rs:L786:C045
// // Check if we didn't find the starting whitespace or if we didn't reach the start of the buffer

// hover_links.rs:L801:C046
// // Check if we didn't find the ending whitespace or if we read more or equal than LIMIT

// hover_links.rs:L802:C047
// // which at this point would happen only if we reached the end of buffer

// hover_links.rs:L845:C048
// // Skip leading whitespace

// hover_links.rs:L853:C049
// // Skip trailing whitespace

// hover_links.rs:L890:C050
// /// After opening a file, navigate the editor to the row/column position if present.

// hover_links.rs:L947:C051
// // Compute the highlight range for a pattern_range within the candidate string.

// hover_links.rs:L955:C052
// // For each candidate extracted by link_pattern_file_candidates, try resolving in order:

// hover_links.rs:L956:C053
// // 1. The raw candidate string

// hover_links.rs:L957:C054
// // 2. The path portion after stripping `:row:col` suffix

// hover_links.rs:L958:C055
// // 3. With language-specific file extensions appended to raw candidate

// hover_links.rs:L959:C056
// // 4. With language-specific file extensions appended to stripped path

// hover_links.rs:L961:C057
// // Try the raw candidate first.

// hover_links.rs:L973:C058
// // Parse row:col suffix once per candidate for use in fallback attempts.

// hover_links.rs:L974:C059
// // This handles patterns like `file.rs:83:1`, `file.rs:83`, and `file.rs:20:in`.

// hover_links.rs:L978:C060
// // Try resolving just the path portion (without :row:col).

// hover_links.rs:L992:C061
// // Try with language-specific suffixes.

// hover_links.rs:L1014:C062
// // Try with language-specific suffixes on the stripped path.

// hover_links.rs:L1041:C063
// // Generates candidate file paths by stripping common punctuation wrappers.

// hover_links.rs:L1042:C064
// // Handles markdown patterns like [title](path), `path`, (path), as well as

// hover_links.rs:L1043:C065
// // partial wrappers where punctuation only appears on one side (e.g. path) or path`).

// hover_links.rs:L1044:C066
// // Returns candidates ordered from most-specific (most trimmed) to least-specific (raw).

// hover_links.rs:L1049:C067
// // Punctuation that commonly wraps file paths in prose/markdown

// hover_links.rs:L1058:C068
// // Trim leading and trailing punctuation iteratively

// hover_links.rs:L1062:C069
// // Trim leading punctuation

// hover_links.rs:L1071:C070
// // Trim trailing punctuation

// hover_links.rs:L1080:C071
// // Add trimmed candidate first (highest priority) if it differs from original

// hover_links.rs:L1085:C072
// // Extract markdown link destination: [title](path) or ](path) -> path

// hover_links.rs:L1086:C073
// // This also handles bare (path) wrapping.

// hover_links.rs:L1091:C074
// // Avoid duplicate if punctuation trimming already found this

// hover_links.rs:L1098:C075
// // Always include the raw candidate as fallback (lowest priority)

// hover_links.rs:L1121:C076
// // Escaped whitespace

// hover_links.rs:L1133:C077
// // Quote characters open a quoted region that is stripped from the

// hover_links.rs:L1134:C078
// // returned filename. Backticks and parens are NOT treated this way —

// hover_links.rs:L1135:C079
// // they are kept as part of the token so that downstream candidate

// hover_links.rs:L1136:C080
// // generation (link_pattern_file_candidates) can trim them and produce

// hover_links.rs:L1137:C081
// // a tight highlight range via make_range.

// hover_links.rs:L1158:C082
// // Skip escaped whitespace

// hover_links.rs:L1172:C083
// // If we're inside quotes, we stop when we come across the next quote

// hover_links.rs:L1177:C084
// // Otherwise, we skip the quote
