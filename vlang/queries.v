// SPDX-License-Identifier: GPL-3.0-or-later
module vlang

// The ten query assets Zed's language loader knows; V ships eight of them.
pub const query_names = ['brackets', 'highlights', 'indents', 'outline', 'overrides', 'redactions',
	'runnables', 'textobjects']

fn embedded_query(name &string) ?string {
	return match *name {
		'brackets' { $embed_file('queries/brackets.scm').to_string() }
		'highlights' { $embed_file('queries/highlights.scm').to_string() }
		'indents' { $embed_file('queries/indents.scm').to_string() }
		'outline' { $embed_file('queries/outline.scm').to_string() }
		'overrides' { $embed_file('queries/overrides.scm').to_string() }
		'redactions' { $embed_file('queries/redactions.scm').to_string() }
		'runnables' { $embed_file('queries/runnables.scm').to_string() }
		'textobjects' { $embed_file('queries/textobjects.scm').to_string() }
		else { none }
	}
}

// queries returns every embedded query keyed by Zed's asset name.
pub fn queries() map[string]string {
	mut result := map[string]string{}
	for name in query_names {
		if source := embedded_query(&name) {
			result[name.clone()] = source
		}
	}
	return result
}
