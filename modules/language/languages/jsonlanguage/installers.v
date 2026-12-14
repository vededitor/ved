module jsonlanguage

import modules.foundation.utilcore

pub struct JsonLspAdapter implements Owned, Drop {
mut:
 languages Handle
 node Handle
 released bool
}
pub fn new_json_lsp_adapter(languages Handle,node Handle) JsonLspAdapter { return JsonLspAdapter{languages:languages,node:node} }
pub fn (adapter &JsonLspAdapter) clone() JsonLspAdapter { return new_json_lsp_adapter(adapter.languages.clone(),adapter.node.clone()) }
pub fn (mut adapter JsonLspAdapter) drop() {
 if adapter.released { return }
 adapter.released=true
 adapter.languages.drop()
 adapter.node.drop()
}
pub fn (_ &JsonLspAdapter) name() string { return 'json-language-server'.to_owned() }
pub fn (_ &JsonLspAdapter) initialization_options() ?utilcore.Json { return object_value({'provideFormatter':boolean_value(true)}) }
pub fn (_ &JsonLspAdapter) language_ids() map[string]string { return {'JSON':'json'.to_owned(),'JSONC':'jsonc'.to_owned()} }
pub fn (_ &JsonLspAdapter) is_primary_zed_json_schema_adapter() bool { return true }
pub fn (_ &JsonLspAdapter) process_completions(mut items []CompletionItem) { unquote_filter_texts(mut items) }
pub fn (adapter &JsonLspAdapter) fetch_latest_server_version(mut api NodeApi) !string {
 package := package_name
 return api.npm_package_latest_version(adapter.node.id(),&package)
}
pub fn (_ &JsonLspAdapter) check_if_user_installed(delegate &Handle,mut api DelegateApi) ?LanguageServerBinary {
 program := 'vscode-json-language-server'
 path := api.which(delegate.id(),&program) or { return none }
 environment := api.shell_env(delegate.id())
 return LanguageServerBinary{executable:path,environment:environment,has_env:true,arguments:['--stdio'.to_owned()]}
}
pub struct VersionCheckJob implements Owned, Drop {
mut:
 node Handle
 version string
 container string
 released bool
}
pub fn (mut job VersionCheckJob) drop() {
 if job.released { return }
 job.released=true
 job.node.drop()
 unsafe { job.version.free(); job.container.free() }
}

pub fn (adapter &JsonLspAdapter) check_if_version_installed(version &string,container &string) VersionCheckJob {
 return VersionCheckJob{node:adapter.node.clone(),version:version.clone(),container:container.clone()}
}
pub fn (job VersionCheckJob) execute(mut api NodeApi) ?LanguageServerBinary {
 mut owner:=job
 defer { owner.drop() }
 return owner.run(mut api)
}
fn (job &VersionCheckJob) run(mut api NodeApi) ?LanguageServerBinary {
 path := join_path(&job.container,server_path)
 package := package_name
 if api.should_install_npm_package(job.node.id(),&package,&path,&job.container,&job.version) { return none }
 node_path := api.binary_path(job.node.id()) or { return none }
 return LanguageServerBinary{executable:node_path,arguments:server_binary_arguments(&path)}
}
pub struct NodeInstallJob implements Owned, Drop {
mut:
 node Handle
 container string
 released bool
}
pub fn (mut job NodeInstallJob) drop() {
 if job.released { return }
 job.released=true
 job.node.drop()
 unsafe { job.container.free() }
}

pub fn (adapter &JsonLspAdapter) fetch_server_binary(_latest_version string,container string) NodeInstallJob {
 return NodeInstallJob{node:adapter.node.clone(),container:container}
}
pub fn (job NodeInstallJob) execute(mut api NodeApi) !LanguageServerBinary {
 mut owner:=job
 defer { owner.drop() }
 return owner.run(mut api)
}
fn (job &NodeInstallJob) run(mut api NodeApi) !LanguageServerBinary {
 path := join_path(&job.container,server_path)
 packages := [package_name.to_owned()]
 api.npm_install_latest_packages(job.node.id(),&job.container,&packages)!
 node_path := api.binary_path(job.node.id())!
 return LanguageServerBinary{executable:node_path,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &JsonLspAdapter) cached_server_binary(container string,mut api NodeApi) ?LanguageServerBinary {
 return get_cached_server_binary(container,&adapter.node,mut api)
}
pub fn get_cached_server_binary(container string,node &Handle,mut api NodeApi) ?LanguageServerBinary {
 path := join_path(&container,server_path)
 if !api.exists(&path) {
  message := 'missing executable in directory "${path}"'
  api.log_error(&message)
  return none
 }
 node_path := api.binary_path(node.id()) or {
  message := err.msg()
  api.log_error(&message)
  return none
 }
 return LanguageServerBinary{executable:node_path,arguments:server_binary_arguments(&path)}
}

pub struct NodeVersionAdapter {}
pub fn (_ &NodeVersionAdapter) name() string { return version_server_name.to_owned() }
pub fn (_ &NodeVersionAdapter) fetch_latest_server_version(delegate &Handle,platform &Platform,mut api ReleaseApi) !GitHubLspBinaryVersion {
 repository := 'zed-industries/package-version-server'
 release := api.latest_github_release(delegate.id(),&repository,true,false)!
 os_name := match platform.os_name {
  'macos' { 'apple-darwin' }
  'linux' { 'unknown-linux-gnu' }
  'windows' { 'pc-windows-msvc' }
  else { return error('Running on unsupported os: ${platform.os_name}') }
 }
 suffix := if platform.os_name == 'windows' { '.zip' } else { '.tar.gz' }
 asset_name := '${version_server_name}-${platform.architecture}-${os_name}${suffix}'
 for asset in &release.assets {
  if asset.name == asset_name {
   return GitHubLspBinaryVersion{name:release.tag_name.clone(),url:asset.browser_download_url.clone(),digest:clone_asset_digest(asset)}
  }
 }
 return error('no asset found matching `"${asset_name}"`')
}
fn clone_asset_digest(asset &Asset) ?string { if text := asset.digest { return text.clone() }; return none }
pub fn (_ &NodeVersionAdapter) check_if_user_installed(delegate &Handle,mut api DelegateApi) ?LanguageServerBinary {
 program := version_server_name
 path := api.which(delegate.id(),&program) or { return none }
 return LanguageServerBinary{executable:path}
}
pub struct ReleaseInstallJob implements Owned, Drop {
mut:
 delegate Handle
 version GitHubLspBinaryVersion
 container string
 executable_suffix string
 released bool
}
pub fn (mut job ReleaseInstallJob) drop() {
 if job.released { return }
 job.released=true
 job.delegate.drop()
 drop_owned(job.version)
 unsafe { job.container.free(); job.executable_suffix.free() }
}

pub fn (_ &NodeVersionAdapter) fetch_server_binary(version GitHubLspBinaryVersion,container string,delegate &Handle,platform &Platform) ReleaseInstallJob {
 return ReleaseInstallJob{delegate:delegate.clone(),version:version,container:container,executable_suffix:if platform.os_name == 'windows' { '.exe'.to_owned() } else { ''.to_owned() }}
}
pub fn (job ReleaseInstallJob) execute(mut api ReleaseApi) !LanguageServerBinary {
 mut owner:=job
 defer { owner.drop() }
 return owner.run(mut api)
}
fn (job &ReleaseInstallJob) run(mut api ReleaseApi) !LanguageServerBinary {
 destination := join_path(&job.container,'${version_server_name}-${job.version.name}${job.executable_suffix}')
 temporary := join_path(&job.container,'${version_server_name}-${job.version.name}-tmp')
 if !api.metadata_exists(&destination) {
  mut response := api.http_get(job.delegate.id(),&job.version.url,true) or { return error('downloading release: ${err.msg()}') }
  defer { response.drop() }
  if job.version.url.ends_with('.zip') { api.extract_zip(&temporary,response.id())! }
  else if job.version.url.ends_with('.tar.gz') { api.extract_tar_gzip(&temporary,response.id())! }
  extracted := join_path(&temporary,'${version_server_name}${job.executable_suffix}')
  api.copy_file(&extracted,&destination)!
  api.remove_except(&job.container,&destination)
 }
 return LanguageServerBinary{executable:destination}
}
pub fn (_ &NodeVersionAdapter) cached_server_binary(container string,mut api ReleaseApi) ?LanguageServerBinary {
 return get_cached_version_server_binary(container,mut api)
}
pub fn get_cached_version_server_binary(container string,mut api ReleaseApi) ?LanguageServerBinary {
 cursor := api.read_directory(&container) or { message:=err.msg(); api.log_error(&message); return none }
 mut last := ?string(none)
 for {
  entry := api.next_entry(cursor.id()) or { message:=err.msg(); api.log_error(&message); return none }
  if entry.end { break }
  last = entry.path
 }
 if path := last { return LanguageServerBinary{executable:path} }
 message := 'no cached binary'
 api.log_error(&message)
 return none
}
