// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

// Keep embed-file conversion in this module. The pinned ownership compiler
// otherwise expands an unqualified EmbedFileData method in an importing
// module's ThreadRuntime initializer.
pub fn default_thread_title_prompt() string {
	return $embed_file('summarize_thread_prompt.txt').to_string()
}

pub fn default_thread_detailed_summary_prompt() string {
	return $embed_file('summarize_thread_detailed_prompt.txt').to_string()
}

pub fn default_thread_compaction_prompt() string {
	return $embed_file('compaction_prompt.txt').to_string()
}
