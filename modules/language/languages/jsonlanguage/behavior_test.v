module jsonlanguage

import modules.foundation.utilcore

#include "@VMODROOT/modules/language/languages/jsonlanguage/ownership_checks/counters.h"
fn C.jsonlanguage_reset()
fn C.jsonlanguage_release(u64)
fn C.jsonlanguage_drop_count(int) int
fn release_counter(id u64) { C.jsonlanguage_release(id) }
fn counted_handle(id u64) Handle { return unsafe { native_handle(id,release_counter) } }

fn test_unquote_filter_texts_and_labels_preserve_non_strings_and_invalid_json() {
 mut items := [CompletionItem{filter_text:'"status_bar"'},CompletionItem{filter_text:'"key with \\"escaped\\" quotes"'},CompletionItem{filter_text:'true'},CompletionItem{filter_text:'{}'},CompletionItem{filter_text:'"unterminated'},CompletionItem{}]
 unquote_filter_texts(mut items)
 assert items[0].filter_text or { '' } == 'status_bar'
 assert items[1].filter_text or { '' } == 'key with "escaped" quotes'
 assert items[2].filter_text or { '' } == 'true'
 assert items[3].filter_text or { '' } == '{}'
 assert items[4].filter_text or { '' } == '"unterminated'
 assert items[5].filter_text == none
 mut labels := [CompletionItem{label:'"dark"'},CompletionItem{label:'"value with \\"escaped\\" quotes"'},CompletionItem{label:'true'},CompletionItem{label:'{}'},CompletionItem{label:'"truncated value...'},CompletionItem{label:'"dark"',filter_text:'custom'}]
 unquote_filter_texts(mut labels)
 assert labels[0].filter_text or { '' } == 'dark'
 assert labels[1].filter_text or { '' } == 'value with "escaped" quotes'
 assert labels[2].filter_text == none && labels[3].filter_text == none && labels[4].filter_text == none
 assert labels[5].filter_text or { '' } == 'custom'
}
fn test_json_string_unicode_surrogates_escapes_and_strict_failures() {
 valid := '"\\uD83D\\uDE00\\u00e9\\n\\t\\b\\f\\r\\/\\\\" \n'
 assert decode_json_string(&valid) or { '' } == '😀é\n\t\b\f\r/\\'
 for bad in ['"\\uD800"','"\\uDC00"','"\\uD800\\u0000"','"\\uZZZZ"','"\\q"','"raw\nline"','"ok"junk','"\xff"'] { assert decode_json_string(&bad) == none }
 proxy := json_schema_proxy_settings('http://proxy.example:8080'.to_owned()) or { panic('missing proxy') }
 assert proxy.properties['http'].properties['proxy'].text == 'http://proxy.example:8080'
 assert json_schema_proxy_settings(none) == none
}

struct FakeTasks {
mut:
 file_path string
 has_file bool = true
 fail_load bool
 fail_parse bool
 parsed utilcore.Json
 manager ?string
 scripts []string
 loads int
 parses int
 package_paths []string
}
fn (mut api FakeTasks) project_file(_ u64) ?ProjectFile {
 if !api.has_file { return none }
 return ProjectFile{worktree:counted_handle(1),path:api.file_path.clone()}
}
fn (mut api FakeTasks) load_file(_ u64,_ &string) !string { api.loads++; if api.fail_load { return error('load') }; return '{native JSON input}'.to_owned() }
fn (mut _ FakeTasks) absolute_file_path(_ u64,path &string) string { return '/repo/${*path}' }
fn (mut api FakeTasks) parse_lenient_json(_ &string) !utilcore.Json { api.parses++; if api.fail_parse { return error('parse') }; return api.parsed.clone() }
fn (mut api FakeTasks) package_json_data(path &string,parsed utilcore.Json) PackageJsonData {
 assert parsed.kind == .object
 api.package_paths << path.clone()
 mut manager:=?string(none)
 if value:=api.manager { manager=value.clone() }
 return PackageJsonData{package_manager:manager,scripts:api.scripts.clone()}
}
fn package_tasks_lifetime(mut api FakeTasks) []TaskTemplate {
 provider:=JsonTaskProvider{}
 job:=provider.associated_tasks(counted_handle(2),mut api)
 assert C.jsonlanguage_drop_count(2) == 1
 return job.execute(mut api) or { panic('missing tasks') }
}
fn test_package_tasks_native_file_capture_manager_fallback_and_dynamic_task() {
 C.jsonlanguage_reset()
 mut api:=FakeTasks{file_path:'nested/package.json',parsed:object_value({}),manager:'pnpm',scripts:['build','test']}
 tasks:=package_tasks_lifetime(mut api)
 assert C.jsonlanguage_drop_count(1) == 1
 assert tasks.len == 3
 assert tasks[0].label == 'run build' && tasks[0].command == 'pnpm'
 assert tasks[0].args == ['run','build'] && tasks[0].cwd or { '' } == '$ZED_DIRNAME'
 assert tasks[2].label == 'package script $ZED_CUSTOM_script' && tasks[2].tags == ['package-script']
 assert tasks[2].args == ['run','$ZED_CUSTOM_script']
 assert api.package_paths == ['/repo/nested/package.json']
 api.manager=none
 provider:=JsonTaskProvider{}
 fallback:=provider.associated_tasks(handle(9),mut api).execute(mut api) or { panic('missing fallback') }
 assert fallback[0].command == 'npm'
}
fn test_composer_tasks_unsupported_paths_missing_scripts_and_error_paths() {
 provider:=JsonTaskProvider{}
 mut api:=FakeTasks{file_path:'composer.json',parsed:object_value({'scripts':object_value({'test':string_value('phpunit'),'lint':string_value('lint')})})}
 tasks:=provider.associated_tasks(handle(9),mut api).execute(mut api) or { panic('missing composer') }
 assert tasks.len == 3 && tasks[0].command == 'composer'
 assert tasks[0].args == ['-d','$ZED_DIRNAME','test'] && tasks[0].cwd == none
 assert tasks[2].args == ['-d','$ZED_DIRNAME','$ZED_CUSTOM_script'] && tasks[2].tags == ['composer-script']
 api.file_path='not-package.json'
 before:=api.loads
 assert provider.associated_tasks(handle(9),mut api).execute(mut api) == none
 assert api.loads == before
 api.file_path='composer.json'
 api.parsed=object_value({})
 assert provider.associated_tasks(handle(9),mut api).execute(mut api) == none
 api.fail_load=true
 assert provider.associated_tasks(handle(9),mut api).execute(mut api) == none
 api.fail_load=false;api.fail_parse=true
 assert provider.associated_tasks(handle(9),mut api).execute(mut api) == none
 assert provider.associated_tasks(none,mut api).execute(mut api) == none
 api.has_file=false
 assert provider.associated_tasks(handle(9),mut api).execute(mut api) == none
}

struct FakeNode {
mut:
 install bool
 fail_binary bool
 fail_install bool
 present bool = true
 calls []string
 logs []string
}
fn (mut api FakeNode) npm_package_latest_version(_ u64,package &string) !string { api.calls << 'latest:${*package}';return '4.2.0'.to_owned() }
fn (mut api FakeNode) should_install_npm_package(_ u64,package &string,path &string,container &string,version &string) bool { api.calls << 'check:${*package}:${*path}:${*container}:${*version}';return api.install }
fn (mut api FakeNode) npm_install_latest_packages(_ u64,container &string,packages &[]string) ! { api.calls << 'install:${*container}:${(*packages)[0]}';if api.fail_install { return error('npm failure') } }
fn (mut api FakeNode) binary_path(_ u64) !string { api.calls << 'node'; if api.fail_binary { return error('node missing') };return '/node'.to_owned() }
fn (mut api FakeNode) exists(_ &string) bool { return api.present }
fn (mut api FakeNode) log_error(message &string) { api.logs << message.clone() }
struct FakeDelegate {
mut:
 available bool = true
 lookups []string
}
fn (mut api FakeDelegate) which(_ u64,program &string) ?string { api.lookups << program.clone();if !api.available { return none };return '/bin/${*program}' }
fn (mut _ FakeDelegate) shell_env(_ u64) map[string]string { return {'PATH':'/bin'.to_owned()} }
fn node_jobs_lifetime() {
 mut adapter:=new_json_lsp_adapter(counted_handle(10),counted_handle(11))
 version:='4.2.0';container:='/servers'
 checker:=adapter.check_if_version_installed(&version,&container)
 installer:=adapter.fetch_server_binary('ignored'.to_owned(),container.clone())
 adapter.drop()
 assert C.jsonlanguage_drop_count(10) == 1 && C.jsonlanguage_drop_count(11) == 0
 mut api:=FakeNode{}
 existing:=checker.execute(mut api) or { panic('missing installed') }
 assert *existing.path() == '/node'
 assert *existing.args() == ['/servers/${server_path}','--stdio'] && !existing.has_environment()
 installed:=installer.execute(mut api) or { panic(err) }
 assert *installed.args() == *existing.args()
 assert api.calls[2] == 'install:/servers:${package_name}'
}
fn test_node_installer_jobs_keep_shared_runtime_alive_and_arguments() {
 C.jsonlanguage_reset()
 node_jobs_lifetime()
 assert C.jsonlanguage_drop_count(11) == 1
 adapter:=new_json_lsp_adapter(handle(1),handle(2))
 mut api:=FakeNode{}
 assert adapter.fetch_latest_server_version(mut api) or { '' } == '4.2.0'
 assert adapter.name() == 'json-language-server' && adapter.is_primary_zed_json_schema_adapter()
 assert adapter.language_ids() == {'JSON':'json','JSONC':'jsonc'}
 options:=adapter.initialization_options() or { panic('missing init') }
 assert options.properties['provideFormatter'].boolean
 mut delegate_api:=FakeDelegate{}
 delegate:=handle(3)
 binary:=adapter.check_if_user_installed(&delegate,mut delegate_api) or { panic('missing binary') }
 assert *binary.path() == '/bin/vscode-json-language-server' && *binary.args() == ['--stdio']
 assert binary.has_environment()
 env:=binary.environment_copy() or { panic('missing environment') }
 assert env['PATH'] == '/bin'
 second_env:=binary.environment_copy() or { panic('lost environment') }
 assert second_env['PATH'] == '/bin'
 delegate_api.available=false
 assert adapter.check_if_user_installed(&delegate,mut delegate_api) == none
}
fn test_node_install_and_cache_errors_and_should_install_decision() {
 adapter:=new_json_lsp_adapter(handle(1),handle(2))
 mut api:=FakeNode{install:true}
 version:='1.0.0';container:='/servers'
 assert adapter.check_if_version_installed(&version,&container).execute(mut api) == none
 api.install=false;api.fail_binary=true
 assert adapter.check_if_version_installed(&version,&container).execute(mut api) == none
 api.fail_binary=false;api.fail_install=true
 if _:=adapter.fetch_server_binary('ignored',container.clone()).execute(mut api) { assert false } else { assert err.msg() == 'npm failure' }
 api.fail_install=false;api.present=false
 assert adapter.cached_server_binary(container.clone(),mut api) == none
 assert api.logs.last().contains('missing executable')
 api.present=true;api.fail_binary=true
 assert adapter.cached_server_binary(container.clone(),mut api) == none
 assert api.logs.last() == 'node missing'
 api.fail_binary=false
 binary:=adapter.cached_server_binary(container.clone(),mut api) or { panic('missing cached') }
 assert *binary.args() == ['/servers/${server_path}','--stdio']
}

struct FakeWorkspace {
mut:
 root string = '/repo'
 schemas utilcore.Json
 settings ?utilcore.Json
 proxy_enabled bool
 proxy_url string
 locations []string
 resolved []string
}
fn (mut api FakeWorkspace) worktree_root(_ u64) string { return api.root.clone() }
fn (mut _ FakeWorkspace) worktree_id(_ u64) u64 { return 77 }
fn (mut api FakeWorkspace) all_schema_file_associations(_ u64,location SettingsLocation) utilcore.Json { assert location.worktree_id == 77;api.locations << location.path.clone();return api.schemas.clone() }
fn (mut api FakeWorkspace) proxy() ?string { return if api.proxy_enabled { api.proxy_url.clone() } else { none } }
fn settings_copy(api &FakeWorkspace) ?utilcore.Json { if value:=api.settings { return value.clone() };return none }
fn (mut api FakeWorkspace) language_server_settings(_ u64,name &string) ?utilcore.Json { assert *name == 'json-language-server';return settings_copy(api) }
fn (mut api FakeWorkspace) resolve_relative_path(_ u64,path string) string { api.resolved << path.clone();return '/resolved/${path}' }
fn test_workspace_configuration_schema_union_proxy_precedence_and_requested_path() {
 original:=object_value({'url':string_value('https://schema.example/base')})
 settings:=object_value({'json':object_value({'format':object_value({'enable':boolean_value(false)}),'schemas':array_value([original.clone(),object_value({'url':string_value('./extra.json')}),object_value({'url':string_value('~/home.json')})])}),'http':object_value({'proxy':string_value('project proxy')})})
 mut api:=FakeWorkspace{schemas:array_value([original]),settings:settings,proxy_enabled:true,proxy_url:'http://automatic-proxy'}
 adapter:=new_json_lsp_adapter(handle(1),handle(2))
 result:=adapter.workspace_configuration(handle(3),Uri{scheme:'file',file_path:'/repo/nested/settings.json'},false).execute(mut api)
 assert api.locations == ['nested/settings.json']
 assert result.properties['json'].properties['validate'].properties['enable'].boolean
 assert !result.properties['json'].properties['format'].properties['enable'].boolean
 assert result.properties['http'].properties['proxy'].text == 'project proxy'
 schema_values:=result.properties['json'].properties['schemas'].clone()
 assert schema_values.items.len == 3
 assert schema_values.items[1].properties['url'].text == '/resolved/./extra.json'
 assert schema_values.items[2].properties['url'].text == '/resolved/~/home.json'
 assert api.resolved == ['./extra.json','~/home.json']
}
fn test_workspace_path_defaults_shape_guards_and_preservation() {
 mut api:=FakeWorkspace{schemas:array_value([]utilcore.Json{})}
 for uri in [Uri{scheme:'https',file_path:'/repo/file'},Uri{scheme:'file',file_path:'/repo-other/file'},Uri{scheme:'file'}] {
  adapter:=new_json_lsp_adapter(handle(1),handle(2))
  result:=adapter.workspace_configuration(handle(3),uri,false).execute(mut api)
  assert result.properties['json'].properties['schemas'].items.len == 0
 }
 assert api.locations == ['','','']
 delegate:=handle(9)
 assert worktree_root(&delegate,none,mut api) == none
 unchanged:=worktree_root(&delegate,string_value('literal'),mut api) or { panic('missing') }
 assert unchanged.text == 'literal'
 input:=object_value({'json':object_value({'schemas':array_value([string_value('raw'),object_value({'url':boolean_value(true)}),object_value({'url':string_value('/absolute')}),object_value({'url':string_value('https://remote')})])})})
 preserved:=worktree_root(&delegate,input,mut api) or { panic('missing') }
 assert preserved.properties['json'].properties['schemas'].items.len == 4 && api.resolved.len == 0
 request:='C:\\repo\\folder\\file.json';root:='C:\\repo'
 assert relative_in_worktree(&request,&root,true) == 'folder/file.json'
 nested:='/repo/sub/../file.json';unix_root:='/repo'
 assert relative_in_worktree(&nested,&unix_root,false) == 'file.json'
 escaping:='/repo/../file.json'
 assert relative_in_worktree(&escaping,&unix_root,false) == ''
}

struct FakeReleases {
mut:
 assets []Asset
 present bool
 fail_download bool
 fail_copy bool
 fail_read bool
 fail_entry int = -1
 entries []string
 cursor int
 calls []string
 logs []string
}
fn (mut api FakeReleases) latest_github_release(_ u64,repository &string,prerelease bool,asset_metadata bool) !Release {
 assert *repository == 'zed-industries/package-version-server' && prerelease && !asset_metadata
 api.calls << 'latest'
 mut assets:=[]Asset{}
 for asset in &api.assets { assets << Asset{name:asset.name.clone(),browser_download_url:asset.browser_download_url.clone(),digest:clone_asset_digest(asset)} }
 return Release{tag_name:'v1'.to_owned(),assets:assets}
}
fn (mut api FakeReleases) metadata_exists(_ &string) bool { api.calls << 'metadata';return api.present }
fn (mut api FakeReleases) http_get(_ u64,url &string,follow bool) !Handle { assert follow;api.calls << 'download:${*url}';if api.fail_download { return error('network') };return counted_handle(21) }
fn (mut api FakeReleases) extract_zip(destination &string,response u64) ! { assert response == 21;api.calls << 'zip:${*destination}' }
fn (mut api FakeReleases) extract_tar_gzip(destination &string,response u64) ! { assert response == 21;api.calls << 'tar:${*destination}' }
fn (mut api FakeReleases) copy_file(source &string,destination &string) ! { api.calls << 'copy:${*source}:${*destination}';if api.fail_copy { return error('copy failure') } }
fn (mut api FakeReleases) remove_except(container &string,keep &string) { api.calls << 'remove:${*container}:${*keep}' }
fn (mut api FakeReleases) read_directory(_ &string) !Handle { if api.fail_read { return error('read directory') };api.cursor=0;return counted_handle(22) }
fn (mut api FakeReleases) next_entry(_ u64) !DirectoryStep {
 if api.cursor == api.fail_entry { return error('entry failure') }
 if api.cursor >= api.entries.len { return DirectoryStep{end:true} }
 path:=api.entries[api.cursor].clone();api.cursor++
 return DirectoryStep{path:path}
}
fn (mut api FakeReleases) log_error(message &string) { api.logs << message.clone() }
fn test_release_asset_selection_all_platforms_digest_and_error_contexts() {
 adapter:=NodeVersionAdapter{}
 assert adapter.name() == 'package-version-server'
 delegate:=handle(20)
 mut api:=FakeReleases{assets:[Asset{name:'package-version-server-x86_64-unknown-linux-gnu.tar.gz',browser_download_url:'https://host/server.tar.gz',digest:'sha256:abc'},Asset{name:'package-version-server-aarch64-apple-darwin.tar.gz',browser_download_url:'https://host/mac.tar.gz'},Asset{name:'package-version-server-x86_64-pc-windows-msvc.zip',browser_download_url:'https://host/windows.zip'}]}
 linux:=Platform{os_name:'linux',architecture:'x86_64'}
 selected:=adapter.fetch_latest_server_version(&delegate,&linux,mut api) or { panic(err) }
 assert selected.name == 'v1' && selected.url.ends_with('.tar.gz') && selected.digest or { '' } == 'sha256:abc'
 mac:=Platform{os_name:'macos',architecture:'aarch64'}
 assert (adapter.fetch_latest_server_version(&delegate,&mac,mut api) or { panic(err) }).url == 'https://host/mac.tar.gz'
 windows:=Platform{os_name:'windows',architecture:'x86_64'}
 assert (adapter.fetch_latest_server_version(&delegate,&windows,mut api) or { panic(err) }).url.ends_with('.zip')
 unsupported:=Platform{os_name:'freebsd',architecture:'x86_64'}
 if _:=adapter.fetch_latest_server_version(&delegate,&unsupported,mut api) { assert false } else { assert err.msg() == 'Running on unsupported os: freebsd' }
 missing:=Platform{os_name:'linux',architecture:'riscv64'}
 if _:=adapter.fetch_latest_server_version(&delegate,&missing,mut api) { assert false } else { assert err.msg().contains('package-version-server-riscv64-unknown-linux-gnu.tar.gz') }
 mut user:=FakeDelegate{}
 binary:=adapter.check_if_user_installed(&delegate,mut user) or { panic('missing user binary') }
 assert !binary.has_environment() && binary.args().len == 0 && *binary.path() == '/bin/package-version-server'
}
fn captured_release_job(platform &Platform,url string) ReleaseInstallJob {
 delegate:=counted_handle(20)
 adapter:=NodeVersionAdapter{}
 return adapter.fetch_server_binary(GitHubLspBinaryVersion{name:'v2'.to_owned(),url:url,digest:'ignored by upstream'},'/cache'.to_owned(),&delegate,platform)
}
fn test_release_install_retains_delegate_extracts_copies_cleans_and_drops_response() {
 C.jsonlanguage_reset()
 platform:=Platform{os_name:'windows',architecture:'x86_64'}
 job:=captured_release_job(&platform,'https://host/release.zip'.to_owned())
 assert C.jsonlanguage_drop_count(20) == 0
 mut api:=FakeReleases{}
 binary:=job.execute(mut api) or { panic(err) }
 assert *binary.path() == '/cache/package-version-server-v2.exe'
 assert api.calls == ['metadata','download:https://host/release.zip','zip:/cache/package-version-server-v2-tmp','copy:/cache/package-version-server-v2-tmp/package-version-server.exe:/cache/package-version-server-v2.exe','remove:/cache:/cache/package-version-server-v2.exe']
 assert C.jsonlanguage_drop_count(20) == 1
 assert C.jsonlanguage_drop_count(21) == 1
}
fn test_release_existing_binary_unknown_archive_and_failure_paths() {
 platform:=Platform{os_name:'linux',architecture:'x86_64'}
 mut present:=FakeReleases{present:true}
 existing:=captured_release_job(&platform,'unused'.to_owned()).execute(mut present) or { panic(err) }
 assert *existing.path() == '/cache/package-version-server-v2' && present.calls == ['metadata']
 mut tar:=FakeReleases{}
 _ := captured_release_job(&platform,'https://host/archive.tar.gz'.to_owned()).execute(mut tar) or { panic(err) }
 assert tar.calls[2] == 'tar:/cache/package-version-server-v2-tmp'
 mut unknown:=FakeReleases{}
 _ := captured_release_job(&platform,'https://host/unknown'.to_owned()).execute(mut unknown) or { panic(err) }
 assert unknown.calls.len == 4 && unknown.calls[2].starts_with('copy:')
 mut failed:=FakeReleases{fail_download:true}
 if _ := captured_release_job(&platform,'https://host/archive.zip'.to_owned()).execute(mut failed) { assert false } else { assert err.msg() == 'downloading release: network' }
 C.jsonlanguage_reset()
 mut copy_failed:=FakeReleases{fail_copy:true}
 if _ := captured_release_job(&platform,'https://host/archive.zip'.to_owned()).execute(mut copy_failed) { assert false } else { assert err.msg() == 'copy failure' }
 assert C.jsonlanguage_drop_count(20) == 1
 assert C.jsonlanguage_drop_count(21) == 1
 assert !copy_failed.calls.last().starts_with('remove:')
}
fn test_cached_version_selects_last_directory_entry_and_releases_cursor_on_errors() {
 C.jsonlanguage_reset()
 adapter:=NodeVersionAdapter{}
 mut api:=FakeReleases{entries:['/cache/older','/cache/latest-tmp']}
 binary:=adapter.cached_server_binary('/cache'.to_owned(),mut api) or { panic('missing cached') }
 assert *binary.path() == '/cache/latest-tmp'
 assert C.jsonlanguage_drop_count(22) == 1
 api.fail_entry=1
 assert adapter.cached_server_binary('/cache'.to_owned(),mut api) == none
 assert api.logs.last() == 'entry failure' && C.jsonlanguage_drop_count(22) == 2
 api.fail_entry = -1;api.entries.clear()
 assert adapter.cached_server_binary('/cache'.to_owned(),mut api) == none
 assert api.logs.last() == 'no cached binary' && C.jsonlanguage_drop_count(22) == 3
 api.fail_read=true
 assert adapter.cached_server_binary('/cache'.to_owned(),mut api) == none
 assert api.logs.last() == 'read directory' && C.jsonlanguage_drop_count(22) == 3
}
fn cancelled_jobs_lifetime() {
 mut adapter:=new_json_lsp_adapter(counted_handle(30),counted_handle(31))
 version:='1.0.0';container:='/cache'
 check:=adapter.check_if_version_installed(&version,&container)
 install:=adapter.fetch_server_binary('ignored',container.clone())
 explicitly_discarded:=adapter.fetch_server_binary('ignored',container.clone())
 drop_owned(explicitly_discarded)
 workspace:=adapter.workspace_configuration(counted_handle(32),none,false)
 assert C.jsonlanguage_drop_count(30) == 0 && C.jsonlanguage_drop_count(31) == 0
 assert check.version == version
 assert install.container == container
 assert !workspace.windows
 mut api:=FakeTasks{file_path:'package.json',parsed:object_value({})}
 provider:=JsonTaskProvider{}
 tasks:=provider.associated_tasks(handle(2),mut api)
 assert tasks.files.len == 1
}
fn test_cancellation_releases_unexecuted_task_and_installer_captures() {
 C.jsonlanguage_reset()
 cancelled_jobs_lifetime()
 assert C.jsonlanguage_drop_count(30) == 1
 assert C.jsonlanguage_drop_count(31) == 1
 assert C.jsonlanguage_drop_count(32) == 1
 assert C.jsonlanguage_drop_count(1) == 1
}
