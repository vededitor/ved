module lspservertree

import sync.arc

struct FakeHost {
mut:
	root string='pkg'
	enabled bool=true
	desired []string
	available []arc.Arc[Adapter]
	loaded map[string]arc.Arc[Adapter]
	opt_in map[string]bool
	settings map[string]LspSettings
	toolchain ?Toolchain
	registered []string
	reordered []string
	toolchain_calls int
}
fn (host &FakeHost) manifest_root(_ u64,path &ProjectPath,_ ?&string,_ &arc.Arc[ManifestDelegate]) ProjectPath {return ProjectPath{path.worktree_id,host.root.clone()}}
fn (host &FakeHost) language_settings(_ &ProjectPath,_ &string) LanguageSettings {return LanguageSettings{host.enabled,host.desired.clone()}}
fn (host &FakeHost) available_adapters(_ u64,_ &string) []arc.Arc[Adapter] {return host.available.clone()}
fn (host &FakeHost) adapter_opt_in(adapter &Adapter,_ &string) bool {return adapter.name in host.opt_in}
fn (_ &FakeHost) customized_language_servers(settings &LanguageSettings,available &[]string) []string {return if settings.requested.len==0 {available.clone()} else {settings.requested.clone()}}
fn (host &FakeHost) load_available_adapter(_ u64,name &string) ?arc.Arc[Adapter] {if *name !in host.loaded {return none};return host.loaded[*name].clone()}
fn (mut host FakeHost) register_adapter(_ u64,_ string,adapter arc.Arc[Adapter]) {host.registered<<adapter.get().name.clone();host.available<<adapter}
fn (host &FakeHost) adapter_settings(_ &ProjectPath,name &string) ?LspSettings {if *name !in host.settings {return none};return host.settings[*name].clone()}
fn (mut host FakeHost) reorder_adapters(_ u64,_ &string,adapters []arc.Arc[Adapter]) {
	host.reordered.clear()
	for i in 0..adapters.len {host.reordered<<adapters[i].get().name.clone()}
}
fn (mut host FakeHost) active_toolchain(_ u64,_ &ProjectPath,_ string) ?Toolchain {host.toolchain_calls++;return copied_toolchain(&host)}
fn copied_toolchain(host &FakeHost) ?Toolchain {if value:=host.toolchain {return value.clone()};return none}
fn tree() LanguageServerTree {return new(arc.new(NativeHandle{id:100}),arc.new(NativeHandle{id:101}),arc.new(NativeHandle{id:102}))}
fn adapter(name string) arc.Arc[Adapter] {return arc.new(Adapter{name:name})}
fn delegate() arc.Arc[ManifestDelegate] {return arc.new(ManifestDelegate{arc.new(NativeHandle{})})}
fn nodes(mut tree LanguageServerTree,language string,mut host Host) []LanguageServerTreeNode {
	delegated:=delegate()
	mut iterator:=tree.walk(ProjectPath{1,'pkg/file.v'},language,none,&delegated,mut host)
	mut result:=[]LanguageServerTreeNode{}
	for {if value:=iterator.next() {result<<value} else {break}}
	return result
}
fn init_named(disposition &arc.Arc[LaunchDisposition]) ?u64 {return if disposition.get().server_name=='a' {?u64(10)} else {?u64(20)}}
fn init_zero(_ &arc.Arc[LaunchDisposition]) ?u64 {return u64(0)}
fn init_max(_ &arc.Arc[LaunchDisposition]) ?u64 {return ~u64(0)}
fn no_init(_ &arc.Arc[LaunchDisposition]) ?u64 {return none}
fn unexpected_init(_ &arc.Arc[LaunchDisposition]) ?u64 {panic('initializer should not run')}
fn initialize_thread(node LanguageServerTreeNode) u64 {return node.server_id_or_init(init_max) or {panic('node disappeared')}}

fn test_weak_nodes_once_initialization_zero_max_and_concurrent_publication() {
	owner:=arc.new(inner_new('a',ProjectPath{},LspSettings{},none))
	node:=node_from(owner.downgrade())
	assert node.server_id()==none && node.server_id_or_init(no_init)==none
	assert (node.server_id_or_init(init_zero) or {panic('missing')})==0
	assert (node.server_id_or_init(unexpected_init) or {panic('missing')})==0
	other:=arc.new(inner_new('b',ProjectPath{},LspSettings{},none))
	concurrent:=node_from(other.downgrade())
	first:=spawn initialize_thread(concurrent.clone())
	second:=spawn initialize_thread(concurrent.clone())
	first_id:=first.wait()
	second_id:=second.wait()
	assert first_id==~u64(0) && second_id==~u64(0)
	expired:=expired_node()
	assert expired.name()==none && expired.server_id_or_init(unexpected_init)==none
}
fn expired_node() LanguageServerTreeNode {owner:=arc.new(inner_new('gone',ProjectPath{},LspSettings{},none));return node_from(owner.downgrade())}
fn test_adapter_selection_opt_in_loading_deduplication_and_settings_order() {
	mut host:=FakeHost{available:[adapter('a'),adapter('b')],loaded:{'extension':adapter('extension')},opt_in:{'b':true}}
	tree:=tree()
	path:=ProjectPath{1,'pkg'}
	language:='V'
	first:=tree.adapters_for_language(&path,&language,mut host)
	assert first.len==1 && first[0].adapter.get().name=='a' && host.reordered==['a']
	host.desired=['b','extension','missing','a','b']
	second:=tree.adapters_for_language(&path,&language,mut host)
	assert second.len==3 && host.reordered==['b','extension','a'] && host.registered==['extension']
	host.enabled=false
	assert tree.adapters_for_language(&path,&language,mut host).len==0
}
fn test_walk_is_lazy_replaces_only_uninitialized_nodes_and_tracks_language_sets() {
	mut host:=FakeHost{available:[adapter('a'),adapter('b')]}
	mut tree:=tree()
	mut selected:=[]LanguageServerTreeNode{}
	{
		delegated:=delegate()
		mut walk:=tree.walk(ProjectPath{1,'file'},'V',none,&delegated,mut host)
		selected<<walk.next() or {panic('missing node')}
	}
	assert tree.instances[0].roots[0].servers.len==1 && host.toolchain_calls==1
	old:=selected[0].clone()
	all:=nodes(mut tree,'Rust',mut host)
	assert old.name()==none && all.len==2 && host.toolchain_calls==3
	assert (all[0].server_id_or_init(init_named) or {panic('missing')})==10
	again:=nodes(mut tree,'V',mut host)
	assert (again[0].server_id() or {panic('missing')})==10 && all[1].name()==none && host.toolchain_calls==4
	assert tree.instances[0].roots[0].servers[0].languages==['Rust','V']
	tree.remove_nodes(&[u64(10)])
	assert again[0].name()==none && tree.instances[0].roots[0].servers.len==1
}
fn test_get_uses_settings_order_and_register_reused_preserves_existing_initialized_node() {
	mut host:=FakeHost{available:[adapter('a'),adapter('b')]}
	mut tree:=tree()
	values:=nodes(mut tree,'V',mut host)
	for i in 0..values.len {_=values[i].server_id_or_init(init_named)}
	host.desired=['b','a']
	{
		delegated:=delegate()
		mut ids:=tree.get(ProjectPath{1,'file'},'V',none,&delegated,mut host)
		assert (ids.next() or {panic('missing')})==20 && (ids.next() or {panic('missing')})==10 && ids.next()==none
	}
	tree.register_reused(2,'Rust',values[0].clone())
	assert tree.instances[1].roots[0].path=='' && tree.instances[1].roots[0].servers[0].languages==['Rust']
	other_owner:=arc.new(inner_new('a',ProjectPath{},LspSettings{},none))
	other:=node_from(other_owner.downgrade())
	_=other.server_id_or_init(init_max)
	tree.register_reused(2,'V',other)
	assert (tree.instances[1].roots[0].servers[0].node.get().id() or {panic('missing')})==10
	assert tree.instances[1].roots[0].servers[0].languages==['Rust','V']
}
fn rebased_nodes(mut rebase ServerTreeRebase,mut host Host) []LanguageServerTreeNode {
	mut iterator:=rebase.walk(ProjectPath{1,'pkg/file'},'V',none,delegate(),mut host)
	mut result:=[]LanguageServerTreeNode{}
	for {if node:=iterator.next() {result<<node} else {break}}
	return result
}
fn test_rebase_reuses_only_launch_requirements_and_reports_unreferenced_ids_sorted() {
	mut host:=FakeHost{available:[adapter('a'),adapter('b')],settings:{'a':LspSettings{binary:'same',initialization_options:'same',settings:'old'}}}
	mut old:=tree()
	values:=nodes(mut old,'V',mut host)
	for i in 0..values.len {_=values[i].server_id_or_init(init_named)}
	host.desired=['a']
	host.settings['a']=LspSettings{binary:'same',initialization_options:'same',settings:'new'}
	mut dynamic:=old.rebase()
	reused:=rebased_nodes(mut dynamic,mut host)
	assert (reused[0].server_id() or {panic('missing reused ID')})==10
	result:=dynamic.finish()
	assert result.removed.len==1 && result.removed[0].id==20 && result.removed[0].name=='b'
	host.settings['a']=LspSettings{binary:'changed',initialization_options:'same',settings:'new'}
	mut restart:=old.rebase()
	changed:=rebased_nodes(mut restart,mut host)
	assert changed[0].server_id()==none
	removed:=restart.finish()
	assert removed.removed.len==2 && removed.removed[0].id==10 && removed.removed[1].id==20
	host.settings['a']=LspSettings{binary:'same',initialization_options:'same'}
	host.toolchain=Toolchain{'new toolchain'}
	mut toolchain_change:=old.rebase()
	assert rebased_nodes(mut toolchain_change,mut host)[0].server_id()==none
}
fn test_rebase_lookup_matches_worktree_root_and_adapter_and_exposes_mutable_new_tree() {
	mut host:=FakeHost{available:[adapter('a')]}
	mut old:=tree()
	old_nodes:=nodes(mut old,'V',mut host)
	_=old_nodes[0].server_id_or_init(init_named)
	host.root='other'
	mut rebase:=old.rebase()
	assert rebased_nodes(mut rebase,mut host)[0].server_id()==none
	{
		mut fresh:=rebase.server_tree()
		fresh.register_reused(3,'V',old_nodes[0].clone())
	}
	result:=rebase.finish()
	assert result.removed.len==0
}
