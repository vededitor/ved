module editorconfigstore
import sync.arc
struct TestParser {}
fn (_ &TestParser) parse_root(text &string) !bool {return text.starts_with('root=true')}
fn (_ &TestParser) parse_sections(text &string) ![]Section {
	if text.contains('INVALID') {return error('bad section')}
	mut props:=map[string]string{}
	for line in text.split_into_lines() {if line.contains('=') {parts:=line.split_nth('=',2);if parts[0]!='root' {props[parts[0].clone()]=parts[1].clone()}}}
	return [Section{'*',props}]
}
fn (_ &TestParser) applies_to(section &Section,path &string) bool {return section.pattern=='*' || path.ends_with(section.pattern)}
fn (_ &TestParser) use_fallbacks(mut properties Properties) {if 'tab_width' !in properties.values {if size:=properties.values['indent_size'] {properties.values['tab_width']=size.clone()}}}
fn test_internal_root_and_ancestor_precedence() {
	mut store:=EditorconfigStore{parser:TestParser{}}
	path:='src/main.rs'
	assert store.properties(1,&path)==none
	store.set_configs(1,LocalSettingsPath{true,'/parent'},'indent_size=2') or {panic(err)}
	store.set_configs(1,LocalSettingsPath{false,''},'root=true\nindent_size=4\ncharset=utf-8') or {panic(err)}
	store.set_configs(1,LocalSettingsPath{false,'src'},'indent_size=8') or {panic(err)}
	props:=store.properties(1,&path) or {panic('missing')}
	assert props.values['indent_size']=='8' && props.values['tab_width']=='8'
	assert 'charset' !in props.values
	store.set_configs(1,LocalSettingsPath{false,'src'},none) or {panic(err)}
	root:=store.properties(1,&path) or {panic('missing')}
	assert root.values['indent_size']=='4'
}
fn test_invalid_cache_recovery_and_sorted_snapshots() {
	mut store:=EditorconfigStore{parser:TestParser{}}
	path:='a/file'
	if _:=store.set_configs(1,LocalSettingsPath{false,'a'},'INVALID') {assert false} else {assert err.msg().contains('a/.editorconfig')}
	assert store.properties(1,&path)==none
	store.set_configs(1,LocalSettingsPath{false,'a'},'INVALID') or {panic('same invalid text is cached without reparsing')}
	store.set_configs(1,LocalSettingsPath{true,'/b'},'indent_size=2') or {panic(err)}
	store.set_configs(1,LocalSettingsPath{true,'/a'},'indent_size=1') or {panic(err)}
	views:=store.local_editorconfig_settings(1)
	assert views.len==3 && views[0].path.path=='/a' && views[1].path.path=='/b' && views[2].path.path=='a'
	store.set_configs(1,LocalSettingsPath{false,'a'},'indent_size=7') or {panic(err)}
	assert views[2].entry.get().content=='INVALID'
	props:=store.properties(1,&path) or {panic('missing')}
	assert props.values['indent_size']=='7'
}
fn test_shared_external_removal() {
	mut store:=EditorconfigStore{parser:TestParser{}}
	store.set_configs(1,LocalSettingsPath{true,'/parent'},'indent_size=2') or {panic(err)}
	store.set_configs(2,LocalSettingsPath{true,'/parent'},'indent_size=2') or {panic(err)}
	store.remove_for_worktree(1)
	assert '/parent' in store.external_entries
	assert store.has_worktree_state(2) && !store.has_worktree_state(1)
	store.set_configs(2,LocalSettingsPath{true,'/parent'},none) or {panic(err)}
	assert '/parent' !in store.external_entries
}
struct TestFs {files map[string]string}
fn (fs &TestFs) load(path &string) !string {if text:=fs.files[*path] {return text.clone()};return error('missing')}
struct TestRuntime {
mut:
	jobs []DiscoveryJob
	watches []WatchJob
	events []ExternalConfigChanged
	errors []string
}
fn (mut runtime TestRuntime) start_discovery(job DiscoveryJob) Lease {runtime.jobs<<job;return Lease{id:u64(runtime.jobs.len)}}
fn (mut runtime TestRuntime) start_watch(job WatchJob) Lease {runtime.watches<<job;return Lease{id:u64(runtime.watches.len)}}
fn (mut runtime TestRuntime) emit(event ExternalConfigChanged) {runtime.events<<event}
fn (mut runtime TestRuntime) log_error(message string) {runtime.errors<<message}
fn test_discovery_dedup_membership_and_watch_events() {
	mut store:=EditorconfigStore{parser:TestParser{}}
	mut runtime:=TestRuntime{}
	fs:=arc.new(Fs(TestFs{files:{'/parent/.editorconfig':'indent_size=2','/.editorconfig':'indent_size=1'}}))
	store.discover_local_external_configs_chain(1,arc.new('/parent/project'.to_owned()),fs.clone(),mut runtime)
	store.discover_local_external_configs_chain(1,arc.new('/parent/project'.to_owned()),fs.clone(),mut runtime)
	assert runtime.jobs.len==1 && store.has_worktree_state(1)
	job:=DiscoveryJob{1,arc.new('/parent/project'.to_owned()),fs.clone()}
	run_discovery(&job,mut store,mut runtime)
	assert runtime.watches.len==2
	assert '/parent' in store.worktree_state[1].external_config_paths
	dir:='/parent'
	watch_content(&store,&dir,'',mut runtime)
	assert runtime.events.len==1 && runtime.events[0].content==none
	assert runtime.events[0].affected_worktree_ids==[u64(1)]
	store.set_configs(1,LocalSettingsPath{true,'/parent'},'indent_size=2') or {panic(err)}
	other:=DiscoveryJob{2,arc.new('/parent/project'.to_owned()),fs.clone()}
	run_discovery(&other,mut store,mut runtime)
	assert runtime.watches.len==2
	assert runtime.events.len==2 && runtime.events[1].affected_worktree_ids==[u64(2)]
	assert runtime.errors.len==1
	// Delivering another worktree's cached content must retain the store owner.
	assert store.external_entries['/parent'].get().content=='indent_size=2'
	assert runtime.events[1].content or {panic('missing cached event content')}=='indent_size=2'
}
