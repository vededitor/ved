// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

struct CargoVcsGit implements IClone {
	sha1 ?string
}

struct CargoVcsInfo implements IClone {
	git         ?CargoVcsGit
	path_in_vcs ?string
}

struct RegistryPermalinkInput implements IClone {
	provider_registry_id u64
	provider             string
	remote               string
	sha                  string
	path                 string
	start                u32
	end                  u32
}

// Filesystem I/O, TOML parsing and provider operations are external modules.
// Ancestor selection, required-field checks, path rebasing and request order
// remain local. A missing reply is a pending result, never a successful URL.
pub fn get_permalink_in_rust_registry_src(path string, start u32, end u32, provider_registry_id u64, mut fs PathHost) PathQuery[string] {
	style := PathStyle.local()
	mut current := style.parent(path)
	mut directory := ?string(none)
	mut vcs_json := ''
	for {
		ancestor := current or { break }
		query := path_native('fs.load', style.join(ancestor.clone(), '.cargo_vcs_info.json'), mut fs)
		if !query.ready { return PathQuery[string]{ request_id: query.request_id } }
		result := query.value or { PathNativeResult{ failure: 'missing native load result' } }
		if result.failure == none {
			directory = ancestor.clone()
			vcs_json = result.text.clone()
			break
		}
		current = style.parent(ancestor)
	}
	dir := directory or { return PathQuery[string]{ ready: true, failure: 'No .cargo_vcs_info.json found in parent directories' } }
	vcs := json2.decode[CargoVcsInfo](vcs_json) or { return PathQuery[string]{ ready: true, failure: err.msg() } }
	git := vcs.git or { return PathQuery[string]{ ready: true, failure: 'missing field `git`' } }
	sha := git.sha1 or { return PathQuery[string]{ ready: true, failure: 'missing field `sha1`' } }
	path_in_vcs := vcs.path_in_vcs or { return PathQuery[string]{ ready: true, failure: 'missing field `path_in_vcs`' } }
	manifest_path := style.join(dir.clone(), 'Cargo.toml')
	manifest_query := path_native('fs.load', manifest_path, mut fs)
	if !manifest_query.ready { return PathQuery[string]{ request_id: manifest_query.request_id } }
	manifest := manifest_query.value or { return PathQuery[string]{ ready: true, failure: 'missing native manifest result' } }
	if manifest.failure != none {
		return PathQuery[string]{ ready: true, failure: manifest.failure }
	}
	// The TOML module supplies the required CargoPackage.repository string.
	parsed_query := fs.query('toml.parse_cargo_manifest', manifest_path, manifest.text, 0, 'registry-permalink')
	if !parsed_query.ready { return PathQuery[string]{ request_id: parsed_query.request_id } }
	parsed := parsed_query.value or { return PathQuery[string]{ ready: true, failure: 'missing TOML result' } }
	if parsed.failure != none {
		return PathQuery[string]{ ready: true, failure: parsed.failure }
	}
	remote_query := fs.query('hosting.parse_git_remote_url', parsed.text, provider_registry_id.str(), 0, 'registry-permalink')
	if !remote_query.ready { return PathQuery[string]{ request_id: remote_query.request_id } }
	remote := remote_query.value or { return PathQuery[string]{ ready: true, failure: 'parsing package.repository field of manifest' } }
	remote_failure := remote.failure or { '' }
	if remote.failure != none {
		return PathQuery[string]{ ready: true, failure: 'parsing package.repository field of manifest: ${remote_failure}' }
	}
	relative := style.strip_prefix(path, dir) or { return PathQuery[string]{ ready: true, failure: 'path is not inside its selected package directory' } }
	repo_path := repo_path_from_native(style.join(path_in_vcs, relative), style) or { return PathQuery[string]{ ready: true, failure: 'invalid path: ${err}' } }
	input := RegistryPermalinkInput{ provider_registry_id: provider_registry_id, provider: remote.data['provider'] or { '' }, remote: remote.data['remote'] or { '' }, sha: sha.clone(), path: repo_path, start: start, end: end }
	url_query := fs.query('hosting.build_permalink', input.provider, json2.encode(input.clone(),
		escape_unicode: true
		time_as_unix:   true
	), 0, 'registry-permalink')
	if !url_query.ready { return PathQuery[string]{ request_id: url_query.request_id } }
	url := url_query.value or { return PathQuery[string]{ ready: true, failure: 'missing permalink result' } }
	if url.failure != none { return PathQuery[string]{ ready: true, failure: url.failure } }
	return PathQuery[string]{ ready: true, value: url.text.clone(), completed_at: url.completed_at }
}
