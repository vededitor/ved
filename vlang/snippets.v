// SPDX-License-Identifier: GPL-3.0-or-later
module vlang

import json2

pub struct Snippet {
pub:
	prefix      string
	body        []string
	description string
}

// snippets decodes the embedded 71-entry V/veb snippet set. A malformed asset
// yields an empty set rather than taking the editor down.
pub fn snippets() map[string]Snippet {
	text := $embed_file('snippets/v.json').to_string()
	return json2.decode[map[string]Snippet](text) or { map[string]Snippet{} }
}

pub fn snippet_count() int {
	return snippets().len
}
