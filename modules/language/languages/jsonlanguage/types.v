module jsonlanguage

import sync.arc
import modules.foundation.utilcore

pub const server_path = 'node_modules/vscode-langservers-extracted/bin/vscode-json-language-server'
pub const package_name = 'vscode-langservers-extracted'
pub const version_server_name = 'package-version-server'

struct HandleState implements Owned, Drop {
 id u64
 release fn (u64) = release_synthetic
}
fn (mut state HandleState) drop() { state.release(state.id) }
pub struct Handle implements Owned, Drop {
mut:
 state arc.Arc[HandleState]
}
fn release_synthetic(_ u64) {}
pub fn handle(id u64) Handle { return Handle{state:arc.new(HandleState{id:id,release:release_synthetic})} }
// The native release callback must be static and release this resource exactly
// once when the last handle expires; the handle itself never borrows V storage.
@[unsafe]
pub fn native_handle(id u64,release fn (u64)) Handle { return Handle{state:arc.new(HandleState{id:id,release:release})} }
pub fn (handle &Handle) id() u64 { return handle.state.get().id }
pub fn (handle &Handle) clone() Handle { return Handle{state:handle.state.clone()} }
pub fn (handle &Handle) strong_count() u64 { return handle.state.strong_count() }
pub fn (mut handle Handle) drop() { handle.state.drop() }

pub struct LanguageServerBinary implements Owned, Drop {
mut:
 executable string
 environment map[string]string
 has_env bool
 arguments []string
 released bool
}
pub fn (binary &'a LanguageServerBinary) path['a]() &'a string { return &binary.executable }
pub fn (binary &'a LanguageServerBinary) args['a]() &'a []string { return &binary.arguments }
pub fn (binary &LanguageServerBinary) has_environment() bool { return binary.has_env }
pub fn (binary &LanguageServerBinary) environment_copy() ?map[string]string {
 if !binary.has_env { return none }
 return binary.environment.clone()
}
pub fn (mut binary LanguageServerBinary) drop() {
 if binary.released { return }
 binary.released=true
 unsafe { binary.executable.free(); binary.arguments.free(); binary.environment.free() }
}
pub fn language_server_binary(path string,arguments []string) LanguageServerBinary { return LanguageServerBinary{executable:path,arguments:arguments} }
pub fn server_binary_arguments(path &string) []string { return [path.clone(),'--stdio'.to_owned()] }

pub struct CompletionItem implements Owned {
pub mut:
 label string
 filter_text ?string
}
pub struct TaskTemplate implements Owned {
pub:
 label string
 command string
 args []string
 cwd ?string
 tags []string
}
pub struct ProjectFile implements Owned, Drop {
pub mut:
 worktree Handle
 path string
mut:
 released bool
}
pub fn (file &ProjectFile) clone() ProjectFile { return ProjectFile{worktree:file.worktree.clone(),path:file.path.clone()} }
pub fn (mut file ProjectFile) drop() {
 if file.released { return }
 file.released=true
 file.worktree.drop()
 unsafe { file.path.free() }
}
pub struct PackageJsonData implements Owned {
pub:
 package_manager ?string
 scripts []string
}
pub interface TaskApi {
mut:
 project_file(buffer u64) ?ProjectFile
 load_file(worktree u64,path &string) !string
 absolute_file_path(worktree u64,path &string) string
 parse_lenient_json(text &string) !utilcore.Json
 package_json_data(path &string,parsed utilcore.Json) PackageJsonData
}
pub interface NodeApi {
mut:
 npm_package_latest_version(node u64,package &string) !string
 should_install_npm_package(node u64,package &string,server &string,container &string,latest_version &string) bool
 npm_install_latest_packages(node u64,container &string,packages &[]string) !
 binary_path(node u64) !string
 exists(path &string) bool
 log_error(message &string)
}
pub interface DelegateApi {
mut:
 which(delegate u64,program &string) ?string
 shell_env(delegate u64) map[string]string
}
pub struct Uri implements Owned {
pub:
 scheme string
 file_path ?string
}
pub struct SettingsLocation implements Owned {
pub:
 worktree_id u64
 path string
}
pub interface WorkspaceApi {
mut:
 worktree_root(delegate u64) string
 worktree_id(delegate u64) u64
 all_schema_file_associations(languages u64,location SettingsLocation) utilcore.Json
 proxy() ?string
 language_server_settings(delegate u64,name &string) ?utilcore.Json
 resolve_relative_path(delegate u64,path string) string
}
pub struct Asset implements Owned {
pub:
 name string
 browser_download_url string
 digest ?string
}
pub struct Release implements Owned {
pub:
 tag_name string
 assets []Asset
}
pub struct GitHubLspBinaryVersion implements Owned {
pub:
 name string
 url string
 digest ?string
}
pub struct Platform implements Owned {
pub:
 os_name string
 architecture string
}
pub struct DirectoryStep implements Owned {
pub:
 end bool
 path string
}
pub interface ReleaseApi {
mut:
 latest_github_release(delegate u64,repository &string,prerelease bool,asset_metadata bool) !Release
 metadata_exists(path &string) bool
 http_get(delegate u64,url &string,follow_redirects bool) !Handle
 extract_zip(destination &string,response u64) !
 extract_tar_gzip(destination &string,response u64) !
 copy_file(source &string,destination &string) !
 remove_except(container &string,keep &string)
 read_directory(container &string) !Handle
 next_entry(cursor u64) !DirectoryStep
 log_error(message &string)
}

pub fn object_value(properties map[string]utilcore.Json) utilcore.Json { return utilcore.Json{kind:.object,properties:properties} }
pub fn array_value(items []utilcore.Json) utilcore.Json { return utilcore.Json{kind:.array,items:items} }
pub fn string_value(text string) utilcore.Json { return utilcore.Json{kind:.string,text:text} }
pub fn boolean_value(value bool) utilcore.Json { return utilcore.Json{kind:.boolean,boolean:value} }
fn join_path(container &string,child string) string {
 if container.len == 0 { return child }
 if container.ends_with('/') || container.ends_with('\\') { return '${*container}${child}' }
 return '${*container}/${child}'
}
