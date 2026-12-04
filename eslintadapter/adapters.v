// SPDX-License-Identifier: GPL-3.0-or-later
module eslintadapter

import sync.arc
import json2

pub const current_version = '3.0.24'
pub const current_version_tag_name = 'release/3.0.24'
pub const server_path = 'vscode-eslint/server/out/eslintServer.js'
pub const server_name = 'eslint'

pub enum AssetKind { tar_gz zip }

pub struct Version implements Copy {
pub:
	major u64
	minor u64
	patch u64
}

pub struct GitHubLspBinaryVersion {
pub:
	name string
	digest ?string
	url string
}

pub struct LanguageServerBinary {
pub:
	path string
	env ?map[string]string
	arguments []string
}

pub struct InstalledVersion {
pub:
	path string
	version Version
}

pub struct DirectoryEntry {
pub:
	path string
	name string
}

// Missing smol directory streams are owning interfaces; errors occur at next().
pub interface DirectoryStream {
mut:
	next() !DirectoryNext
	drop()
}

// External filesystem, package asset, and native IO operations. No IO is fabricated.
pub interface InstallHost {
	build_asset_url(repository &string, tag &string, kind AssetKind) !string
	metadata(path &string) !
	remove_matching(directory &string)
	read_dir(path &string) !DirectoryStream
	rename(source &string, destination &string) !
	remove_file(path &string) !
	create_dir_all(path &string) !
	copy(source &string, destination &string) !
mut:
	drop()
}

pub interface NodeHost {
	binary_path() !string
	run_npm_subcommand(directory &string, command &string, arguments &[]string) !
mut:
	drop()
}

pub interface FileSystem {
	is_file(path &string) bool
mut:
	drop()
}

// globset compilation is an external sibling dependency, not a partial glob parser.
pub interface GlobMatcher {
	is_match(path &string) bool
mut:
	drop()
}

pub interface LspDelegate {
	worktree_root_path() string
	worktree_root_uri() string
	worktree_id() u64
	read_package_installed_version(directory &string, package &string) !VersionLookup
	npm_package_installed_version(package &string) !InstalledVersionLookup
	download_server_binary(url &string, destination &string, kind AssetKind) !
	compile_glob_literal_separator(pattern &string) !GlobMatcher
mut:
	drop()
}

pub struct SettingsLocation {
pub:
	worktree_id u64
	path string
}

pub interface SettingsHost {
	language_server_settings_for(location &SettingsLocation, server &string) ?json2.Any
	merge_json_value_into(source &json2.Any, mut destination json2.Any)
mut:
	drop()
}

// Native Uri decoding supplies scheme and decoded file path. Invalid URI-to-path
// conversion is represented by none, matching Uri::to_file_path().ok().
pub struct Uri {
pub:
	scheme string
	file_path ?string
}

pub struct NodeRuntime {
pub:
	backend arc.Arc[NodeHost]
	install arc.Arc[InstallHost]
}

pub fn (node &NodeRuntime) clone() NodeRuntime {
	return NodeRuntime{ backend: node.backend.clone(), install: node.install.clone() }
}

pub struct EsLintLspAdapter {
pub:
	node NodeRuntime
	fs arc.Arc[FileSystem]
}

pub fn new(node NodeRuntime, fs arc.Arc[FileSystem]) EsLintLspAdapter {
	return EsLintLspAdapter{ node: node, fs: fs }
}

pub fn (adapter &EsLintLspAdapter) name() string {
	return server_name.to_owned()
}

pub fn (adapter &EsLintLspAdapter) code_action_kinds() ?[]string {
	return ['quickfix'.to_owned(), 'source.fixAll.eslint'.to_owned()]
}

fn github_asset_kind() AssetKind {
	$if windows { return .zip } $else { return .tar_gz }
}

pub struct DirectoryNext {
pub:
    entry ?DirectoryEntry
}
pub struct VersionLookup implements Copy {
pub:
    value ?Version
}
pub struct InstalledVersionLookup {
pub:
    value ?InstalledVersion
}

// The async method owns even its unused Option<Toolchain> argument until completion.
pub interface ToolchainHost {
mut:
    drop()
}

pub struct Toolchain {
pub:
    native arc.Arc[ToolchainHost]
}
