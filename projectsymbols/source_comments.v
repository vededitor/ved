// SPDX-License-Identifier: GPL-3.0-or-later
module projectsymbols

// Original production comments from the pinned Rust source.
// Note if you make changes to this, also change `agent_ui::completion_provider::search_symbols`
// Try to support rust-analyzer's path based symbols feature which
// allows to search by rust path syntax, in that case we only want to
// filter names by the last segment
// Ideally this was a first class LSP feature (rich queries)
