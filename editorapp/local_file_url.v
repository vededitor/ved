// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import net.urllib
import os
import utilpaths

fn is_file_url_reference(reference &string) bool {
	if reference.len < 6 || (*reference)[4] != `:` || (*reference)[5] != `/` { return false }
	prefix := (*reference)[..4]
	scheme := prefix.to_lower_ascii()
	drop_owned(prefix)
	defer { drop_owned(scheme) }
	return scheme == 'file'
}

fn resolve_local_file_url(reference &string) !OpenTarget {
	url := urllib.parse(*reference) or { return error('Invalid file URL.') }
	defer { drop_owned(url) }
	host := url.host.to_lower_ascii()
	defer { drop_owned(host) }
	if host != '' && host != 'localhost' { return error('Only local file URLs are supported.') }
	if user := url.user {
		if user.username.len != 0 || user.password_set { return error('File URLs cannot contain credentials.') }
	}
	if !utf8.validate_str(url.path) { return error('The file URL path must be valid UTF-8.') }
	path := utilpaths.url_path_to_path(&url.path, utilpaths.local_style())
	defer { drop_owned(path) }
	if !os.is_abs_path(path) { return error('A file URL must contain an absolute local path.') }
	$if windows {
		if path.len < 3 || path[1] != `:` { return error('A file URL must contain an absolute local drive path.') }
	}
	resolved := document_path(&path)!
	kind := project_entry_type(&resolved)
	if kind !in [.regular, .directory] {
		drop_owned(resolved)
		return error('No existing local file or folder matches the URL.')
	}
	return OpenTarget{ path: resolved, directory: kind == .directory, existing_only: true }
}
