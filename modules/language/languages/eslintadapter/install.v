// SPDX-License-Identifier: GPL-3.0-or-later
module eslintadapter

import sync.arc

pub fn eslint_server_binary_arguments(path &string) []string {
	return ['--max-old-space-size=8192'.to_owned(), path.clone(), '--stdio'.to_owned()]
}

pub fn build_destination_path(container_dir &string) string {
	owned := OwnedPath{ value: path_join(container_dir, 'vscode-eslint-' + current_version) }
	return string(owned.value).to_owned()
}

pub fn (adapter &EsLintLspAdapter) fetch_latest_server_version() !GitHubLspBinaryVersion {
	repository := 'microsoft/vscode-eslint'
	tag := current_version_tag_name
	url := adapter.node.install.get().build_asset_url(&repository, &tag, github_asset_kind())!
	return GitHubLspBinaryVersion{ name: current_version.to_owned(), url: url }
}

// An owning future payload keeps exactly the Rust async move captures. The host
// may schedule run(); cancellation drops the task and releases both Arc clones.
pub struct FetchServerTask {
	version GitHubLspBinaryVersion
	container_dir string
	delegate arc.Arc[LspDelegate]
	node NodeRuntime
}

pub fn (adapter &EsLintLspAdapter) fetch_server_binary(version GitHubLspBinaryVersion, container_dir string, delegate &arc.Arc[LspDelegate]) FetchServerTask {
	return FetchServerTask{
		version: version
		container_dir: container_dir
		delegate: delegate.clone()
		node: adapter.node.clone()
	}
}

pub fn (task FetchServerTask) run() !LanguageServerBinary {
	return run_fetch_server_task(task)
}

fn metadata_exists(host &InstallHost, path &string) bool {
	host.metadata(path) or { return false }
	return true
}

fn run_fetch_server_task(task FetchServerTask) !LanguageServerBinary {
	destination := build_destination_path(&task.container_dir)
	server := path_join(&destination, server_path)
	install := task.node.install.get()
	node := task.node.backend.get()
	if !metadata_exists(install, &server) {
		install.remove_matching(&task.container_dir)
		task.delegate.get().download_server_binary(&task.version.url, &destination, github_asset_kind())!
		mut entries := new_directory_cursor(install.read_dir(&destination)!)
		defer { entries.drop() }
		first_result := entries.next()!
		first := first_result.entry or { return error('missing first file') }
		repo_root := path_join(&destination, 'vscode-eslint')
		install.rename(&first.path, &repo_root)!
		$if windows {
			source := path_join(&repo_root, '$' + 'shared')
			client := path_join(&repo_root, 'client', 'src', 'shared')
			server_shared := path_join(&repo_root, 'server', 'src', 'shared')
			handle_symlink(install, &source, &client)!
			handle_symlink(install, &source, &server_shared)!
		}
		install_command := 'install'
		run_script := 'run-script'
		empty := []string{}
		compile := ['compile']
		node.run_npm_subcommand(&repo_root, &install_command, &empty)!
		node.run_npm_subcommand(&repo_root, &run_script, &compile)!
	}
	return LanguageServerBinary{
		path: node.binary_path()!
		arguments: eslint_server_binary_arguments(&server)
	}
}

pub fn (adapter &EsLintLspAdapter) cached_server_binary(container_dir string) ?LanguageServerBinary {
	destination := build_destination_path(&container_dir)
	server := path_join(&destination, server_path)
	if !metadata_exists(adapter.node.install.get(), &server) { return none }
	node := adapter.node.backend.get().binary_path() or { return none }
	return LanguageServerBinary{ path: node, arguments: eslint_server_binary_arguments(&server) }
}

// Windows archive symlinks are replaced with directories and immediate file copies.
pub fn handle_symlink(host &InstallHost, source &string, destination &string) ! {
	if !metadata_exists(host, source) {
		return error('Directory ' + *source + ' is not present')
	}
	if metadata_exists(host, destination) { host.remove_file(destination)! }
	host.create_dir_all(destination)!
	mut entries := new_directory_cursor(host.read_dir(source)!)
	defer { entries.drop() }
	for {
		next := entries.next()!
		entry := next.entry or { break }
		path := path_join(destination, entry.name)
		host.copy(&entry.path, &path)!
	}
}

// A concrete RAII carrier makes native directory-handle destruction explicit.
// Its idempotent destructor also covers early errors with an explicit defer.
struct DirectoryCursor implements Drop {
mut:
	streams []DirectoryStream
	closed bool
}

fn new_directory_cursor(stream DirectoryStream) DirectoryCursor {
	return DirectoryCursor{ streams: [stream] }
}

fn (mut cursor DirectoryCursor) next() !DirectoryNext {
	return cursor.streams[0].next()
}

@[markused]
fn (mut cursor DirectoryCursor) drop() {
	if cursor.closed { return }
	cursor.closed = true
	for cursor.streams.len > 0 {
		stream := cursor.streams.pop()
		drop_owned(stream)
	}
	unsafe { cursor.streams.free() }
}
