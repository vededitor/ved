// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv060

// All imports use the current host's typed operations. This module translates
// the 0.6/0.7 wire schema; it never substitutes success for an absent host.
pub interface Host {
mut:
 build_linker(executor &Handle, version &string) !Handle
 github_release_by_tag_name(state Handle, repo string, tag string) !Task[LatestGithubRelease]
 latest_github_release(state Handle, repo string, options GithubReleaseOptions) !Task[LatestGithubRelease]
 insert(state Handle, store Resource, key string, value string) !Task[Unit]
 worktree_ids(state Handle, project Resource) !Task[[]u64]
 id(state Handle, worktree Resource) !Task[u64]
 root_path(state Handle, worktree Resource) !Task[string]
 read_text_file(state Handle, worktree Resource, path string) !Task[string]
 shell_env(state Handle, worktree Resource) !Task[[]EnvVar]
 which(state Handle, worktree Resource, binary_name string) !Task[?string]
 get_settings(state Handle, location ?LatestSettingsLocation, category string, key ?string) !Task[string]
 set_language_server_installation_status(state Handle, name string, status LatestInstallationStatus) !Task[Unit]
 download_file(state Handle, url string, path string, kind DownloadedFileType) !Task[Unit]
 make_file_executable(state Handle, path string) !Task[Unit]
 current_platform(state Handle) !Task[Platform]
 resolve_tcp_template(state Handle, template LatestTcpArgumentsTemplate) !Task[LatestTcpArguments]
}

pub struct LinkerCache implements Owned {mut: entries []Handle}
pub fn linker(mut cache LinkerCache, executor &Handle, mut host Host) !Handle {
 if cache.entries.len>0{return cache.entries[0].clone()}
 value:=host.build_linker(executor,&min_version)!
 cache.entries<<value.clone()
 return value
}
pub struct WasmState implements Owned {pub: native Handle @[required]}

fn release_from_latest(value LatestGithubRelease) !GithubRelease { return github_release_from_latest(value) }
fn platform_from_latest(value Platform) !Platform { return Platform{os:os_from_latest(value.os),arch:architecture_from_latest(value.arch)} }
pub fn (state &WasmState) github_release_by_tag_name(repo string, tag string, mut host Host) !MappedTask[LatestGithubRelease,GithubRelease] {
 return mapped[LatestGithubRelease,GithubRelease](host.github_release_by_tag_name(state.native.clone(),repo,tag)!,release_from_latest)
}
pub fn (state &WasmState) latest_github_release(repo string, options GithubReleaseOptions, mut host Host) !MappedTask[LatestGithubRelease,GithubRelease] {
 return mapped[LatestGithubRelease,GithubRelease](host.latest_github_release(state.native.clone(),repo,github_release_options_to_latest(options))!,release_from_latest)
}
pub fn (state &WasmState) insert(store Resource, key string, value string, mut host Host) !Task[Unit] {return host.insert(state.native.clone(),store,key,value)}
pub fn (state &WasmState) drop_key_value_store(_ Resource) {
 // We only ever hand out borrows of key-value stores.
}
pub fn (state &WasmState) worktree_ids(project Resource, mut host Host) !Task[[]u64] {return host.worktree_ids(state.native.clone(),project)}
pub fn (state &WasmState) drop_project(_ Resource) {
 // We only ever hand out borrows of projects.
}
pub fn (state &WasmState) id(worktree Resource, mut host Host) !Task[u64] {return host.id(state.native.clone(),worktree)}
pub fn (state &WasmState) root_path(worktree Resource, mut host Host) !Task[string] {return host.root_path(state.native.clone(),worktree)}
pub fn (state &WasmState) read_text_file(worktree Resource, path string, mut host Host) !Task[string] {return host.read_text_file(state.native.clone(),worktree,path)}
pub fn (state &WasmState) shell_env(worktree Resource, mut host Host) !Task[[]EnvVar] {return host.shell_env(state.native.clone(),worktree)}
pub fn (state &WasmState) which(worktree Resource, binary_name string, mut host Host) !Task[?string] {return host.which(state.native.clone(),worktree,binary_name)}
pub fn (state &WasmState) drop_worktree(_ Resource) {
 // We only ever hand out borrows of worktrees.
}
pub fn (state &WasmState) get_settings(location ?SettingsLocation, category string, key ?string, mut host Host) !Task[string] {
 converted:=if x:=location{?LatestSettingsLocation(settings_location_to_latest(x.clone()))}else{none}
 return host.get_settings(state.native.clone(),converted,category,key)
}
pub fn (state &WasmState) set_language_server_installation_status(name string,status InstallationStatus,mut host Host) !Task[Unit] {return host.set_language_server_installation_status(state.native.clone(),name,installation_status_to_latest(status))}
pub fn (state &WasmState) download_file(url string,path string,kind DownloadedFileType,mut host Host) !Task[Unit] {return host.download_file(state.native.clone(),url,path,downloaded_file_type_to_latest(kind))}
pub fn (state &WasmState) make_file_executable(path string,mut host Host) !Task[Unit] {return host.make_file_executable(state.native.clone(),path)}
pub fn (state &WasmState) current_platform(mut host Host) !MappedTask[Platform,Platform] {return mapped[Platform,Platform](host.current_platform(state.native.clone())!,platform_from_latest)}
pub fn (state &WasmState) resolve_tcp_template(template TcpArgumentsTemplate,mut host Host) !MappedTask[LatestTcpArguments,TcpArguments] {return mapped[LatestTcpArguments,TcpArguments](host.resolve_tcp_template(state.native.clone(),tcp_arguments_template_to_latest(template))!,tcp_arguments_from_latest)}
