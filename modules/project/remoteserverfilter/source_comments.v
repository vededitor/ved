module remoteserverfilter

// Original production commentary, retained with the corresponding source map.
//! Fuzzy filtering for the remote-projects modal.
//!
//! At construction time we build [`FilterData`]: a flat list of
//! [`StringMatchCandidate`]s with one candidate per project for servers that
//! have projects, and one candidate per server (over the host name) for
//! project-less servers and SSH-config-only entries. Each candidate matches
//! against the displayed host plus any search-only alias (the real SSH host
//! when a nickname hides it), so a server stays findable by either name. Each
//! candidate is tagged with [`CandidateMeta`] recording which server (and
//! project, if any) it represents. This snapshot is reused for every
//! keystroke; we only rebuild it when the set of servers changes.
//!
//! On each query, `fuzzy_nucleo::match_strings[_async]` returns matches sorted
//! by score. [`build_filter_results`] regroups those matches by server (a
//! server with N projects can contribute up to N matches) and folds each
//! bucket into a single [`FilteredServer`] carrying highlight positions and
//! the best score across its candidates.
//!
//! Projects inside a [`FilteredServer`] are intentionally ordered by fuzzy
//! score, not by their position in the source list — when a query matches
//! only the host name, the server's projects come back ranked by how well
//! each one also matched.
//!
//! The caller stores the resulting `Vec<FilteredServer>` in
//! [`DefaultState::filtered_servers`] and renders by looking up each
//! `server_index` / `project_index` against the unchanged source list.
/// Byte length of the host text that is actually displayed (and thus
/// highlightable) as the server's primary label. Host match positions at
/// or beyond this are dropped — they fall inside the search-only alias.
/// Byte length of the full searchable host text (display host plus any
/// alias), used to find where the project-path portion of the combined
/// candidate string begins.
// `FilterData::build` emits either one host-only candidate or one
// candidate per project for a server, never a mix, so the `None` arm
// assigning `host_positions` can't clobber positions accumulated by
// the `Some` arm.
// +1 accounts for the single-byte space separator in
// format!("{search_host} {paths}") used by FilterData::build.
// Positions inside the search-only host alias (between the
// displayed host and the separator) are dropped from both
// sides — they index into content that isn't shown anywhere.
