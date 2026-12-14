module lspservertree

import sync.arc

// The LSP tree chooses the servers for a project path. RPC peers do not see
// this tree: a host lookup may reuse a running server when a client asks to
// start one.
pub struct ProjectPath implements IClone {pub: worktree_id u64 path string}
// The native settings adapter supplies canonical, complete value encodings for
// these sibling types. Equality therefore compares values, not JSON spelling.
pub struct LspSettings implements IClone {pub: binary ?string initialization_options ?string settings ?string}
pub struct Toolchain implements IClone {pub: canonical_value string}
pub struct Adapter {pub: name string id u64 owner arc.Arc[NativeHandle]=arc.new(NativeHandle{})}
pub struct LanguageSettings {pub: enabled bool=true requested []string}
pub struct NativeHandle implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
fn no_release(_ u64) {}
pub fn (mut handle NativeHandle) drop() {if !handle.closed {handle.closed=true;handle.release(handle.id)}}
pub struct ManifestDelegate {pub: handle arc.Arc[NativeHandle]}
// A disposition is a request to launch a server at a subproject's root path.
pub struct LaunchDisposition {pub: server_name string path ProjectPath settings arc.Arc[LspSettings] toolchain ?Toolchain}
pub struct InnerTreeNode {
pub:
	state arc.Atomic[u32]
	id_value arc.Atomic[u64]
	disposition arc.Arc[LaunchDisposition]
}
// Weak nodes represent initialized or soon-to-be-initialized servers. They do
// not keep a node alive after its tree entry disappears.
pub struct LanguageServerTreeNode implements IClone {pub: weak arc.Weak[InnerTreeNode]}
pub type Initialize = fn (&arc.Arc[LaunchDisposition]) ?u64
pub fn node_from(weak arc.Weak[InnerTreeNode]) LanguageServerTreeNode {return LanguageServerTreeNode{weak}}
pub fn inner_new(name string,path ProjectPath,settings LspSettings,toolchain ?Toolchain) InnerTreeNode {
	return InnerTreeNode{arc.new_atomic(u32(0)),arc.new_atomic(u64(0)),arc.new(LaunchDisposition{name,path,arc.new(settings),toolchain})}
}
pub fn (node &InnerTreeNode) id() ?u64 {if node.state.load()==2 {return node.id_value.load()};return none}
// OnceLock accepts every u64 ID, including zero and the maximum value. A
// separate atomic state publishes the value; competing initializers wait only
// for the winning value to be published, never rerunning their callback here.
fn (node &InnerTreeNode) get_or_initialize(id u64) u64 {
	if node.state.compare_and_swap(u32(0),u32(1)) {node.id_value.store(id);node.state.store(u32(2));return id}
	for node.state.load()!=2 {}
	return node.id_value.load()
}
// Returns None while uninitialized or after the node leaves the tree.
pub fn (node &LanguageServerTreeNode) server_id() ?u64 {
	mut inner:=node.weak.upgrade() or {return none}
	defer {inner.drop()}
	return inner.get().id()
}
// Initialize only if needed. The user callback is consumed once by this call;
// competing callbacks can run before OnceLock chooses the winning ID.
pub fn (node &LanguageServerTreeNode) server_id_or_init(initialize Initialize) ?u64 {
	mut inner:=node.weak.upgrade() or {return none}
	defer {inner.drop()}
	if id:=inner.get().id() {return id}
	id:=initialize(&inner.get().disposition) or {return none}
	return inner.get().get_or_initialize(id)
}
// Return the adapter's name while the weak node can still be upgraded.
pub fn (node &LanguageServerTreeNode) name() ?string {
	mut inner:=node.weak.upgrade() or {return none}
	defer {inner.drop()}
	return inner.get().disposition.get().server_name.clone()
}
pub struct ServerEntry implements IClone {pub: name string pub mut: node arc.Arc[InnerTreeNode] languages []string}
pub struct RootEntry implements IClone {pub: path string pub mut: servers []ServerEntry}
pub struct WorktreeEntry implements IClone {pub: id u64 pub mut: roots []RootEntry}
pub struct AdapterSettings implements IClone {pub: settings LspSettings adapter arc.Arc[Adapter]}
pub struct LanguageServerTree {
pub:
	manifest_tree arc.Arc[NativeHandle]
	languages arc.Arc[NativeHandle]
	toolchains arc.Arc[NativeHandle]
pub mut:
	instances []WorktreeEntry
}
// Sorted arrays retain the Rust BTreeMap/BTreeSet key order while making every
// borrowed node's storage explicit to V. AdapterSettings retains IndexMap order.
pub fn new(manifest_tree arc.Arc[NativeHandle],languages arc.Arc[NativeHandle],toolchains arc.Arc[NativeHandle]) LanguageServerTree {
	return LanguageServerTree{manifest_tree:manifest_tree,languages:languages,toolchains:toolchains}
}
pub interface Host {
mut:
	manifest_root(manifest_tree u64,path &ProjectPath,manifest_name ?&string,delegate &arc.Arc[ManifestDelegate]) ProjectPath
	language_settings(path &ProjectPath,language &string) LanguageSettings
	available_adapters(registry u64,language &string) []arc.Arc[Adapter]
	adapter_opt_in(adapter &Adapter,language &string) bool
	customized_language_servers(settings &LanguageSettings,available &[]string) []string
	load_available_adapter(registry u64,name &string) ?arc.Arc[Adapter]
	register_adapter(registry u64,language string,adapter arc.Arc[Adapter])
	adapter_settings(path &ProjectPath,name &string) ?LspSettings
	reorder_adapters(registry u64,language &string,adapters []arc.Arc[Adapter])
	active_toolchain(store u64,path &ProjectPath,language string) ?Toolchain
}
pub fn (tree &LanguageServerTree) manifest_location_for_path(path &ProjectPath,manifest_name ?&string,delegate &arc.Arc[ManifestDelegate],mut host Host) ProjectPath {
	// The subproject root is where language settings select language servers.
	return host.manifest_root(tree.manifest_tree.get().id,path,manifest_name,delegate)
}
fn adapter_for_name(available &[]arc.Arc[Adapter],name &string) ?arc.Arc[Adapter] {
	for i in 0..available.len {if (*available)[i].get().name==*name {return (*available)[i].clone()}}
	return none
}
fn select_adapter(available &[]arc.Arc[Adapter],name &string,registry u64,language &string,mut host Host) ?arc.Arc[Adapter] {
	if existing:=adapter_for_name(available,name) {return existing}
	loaded:=host.load_available_adapter(registry,name) or {return none}
	host.register_adapter(registry,language.clone(),loaded.clone())
	return loaded
}
fn adapter_handles(selected &[]AdapterSettings) []arc.Arc[Adapter] {
	mut handles:=[]arc.Arc[Adapter]{}
	for i in 0..selected.len {handles<<(*selected)[i].adapter.clone()}
	return handles
}
fn selected_index(selected &[]AdapterSettings,name &string) int {
	for i in 0..selected.len {if (*selected)[i].adapter.get().name==*name {return i}}
	return -1
}
pub fn (tree &LanguageServerTree) adapters_for_language(location &ProjectPath,language &string,mut host Host) []AdapterSettings {
	settings:=host.language_settings(location,language)
	if !settings.enabled {return []AdapterSettings{}}
	available:=host.available_adapters(tree.languages.get().id,language)
	mut default_names:=[]string{}
	for i in 0..available.len {if !host.adapter_opt_in(available[i].get(),language) {default_names<<available[i].get().name.clone()}}
	desired:=host.customized_language_servers(&settings,&default_names)
	mut selected:=[]AdapterSettings{}
	for desired_name in desired {
		adapter:=select_adapter(&available,&desired_name,tree.languages.get().id,language,mut host) or {continue}
		adapter_settings:=host.adapter_settings(location,&adapter.get().name) or {LspSettings{}}
		found:=selected_index(&selected,&adapter.get().name)
		if found>=0 {selected[found]=AdapterSettings{adapter_settings,adapter}} else {selected<<AdapterSettings{adapter_settings,adapter}}
	}
	// Reorder after loading all requested adapters, so native and extension
	// loading order cannot override the order requested by settings.
	host.reorder_adapters(tree.languages.get().id,language,adapter_handles(&selected))
	// Return an independent owning container after the native registry consumes
	// its own list of shared adapter handles.
	return selected.clone()
}
struct EntryIndex {worktree int root int server int}
fn (tree &LanguageServerTree) entry_index(path &ProjectPath,name &string) ?EntryIndex {
	for w in 0..tree.instances.len {
		if tree.instances[w].id!=path.worktree_id {continue}
		for r in 0..tree.instances[w].roots.len {
			if tree.instances[w].roots[r].path!=path.path {continue}
			for s in 0..tree.instances[w].roots[r].servers.len {if tree.instances[w].roots[r].servers[s].name==*name {return EntryIndex{w,r,s}}}
		}
	}
	return none
}
fn (mut tree LanguageServerTree) ensure_root(path &ProjectPath) (int,int) {
	mut w:=0
	for w<tree.instances.len && tree.instances[w].id<path.worktree_id {w++}
	if w==tree.instances.len || tree.instances[w].id!=path.worktree_id {tree.instances.insert(w,WorktreeEntry{id:path.worktree_id})}
	mut r:=0
	for r<tree.instances[w].roots.len && tree.instances[w].roots[r].path<path.path {r++}
	if r==tree.instances[w].roots.len || tree.instances[w].roots[r].path!=path.path {tree.instances[w].roots.insert(r,RootEntry{path:path.path.clone()})}
	return w,r
}
fn add_language(mut languages []string,language &string) {
	mut i:=0
	for i<languages.len && languages[i]<*language {i++}
	if i==languages.len || languages[i]!=*language {languages.insert(i,language.clone())}
}
fn init_one(mut tree LanguageServerTree,path &ProjectPath,language &string,adapter &AdapterSettings,mut host Host) LanguageServerTreeNode {
	w,r:=tree.ensure_root(path)
	name:=&adapter.adapter.get().name
	mut s:=0
	for s<tree.instances[w].roots[r].servers.len && tree.instances[w].roots[r].servers[s].name<*name {s++}
	exists:=s<tree.instances[w].roots[r].servers.len && tree.instances[w].roots[r].servers[s].name==*name
	if !exists {
		toolchain:=host.active_toolchain(tree.toolchains.get().id,path,language.clone())
		tree.instances[w].roots[r].servers.insert(s,ServerEntry{name:name.clone(),node:arc.new(inner_new(name.clone(),path.clone(),adapter.settings.clone(),toolchain))})
	} else if tree.instances[w].roots[r].servers[s].node.get().id()==none {
		toolchain:=host.active_toolchain(tree.toolchains.get().id,path,language.clone())
		tree.instances[w].roots[r].servers[s].node=arc.new(inner_new(name.clone(),path.clone(),adapter.settings.clone(),toolchain))
	}
	add_language(mut tree.instances[w].roots[r].servers[s].languages,language)
	return node_from(tree.instances[w].roots[r].servers[s].node.downgrade())
}
// Iterators retain Rust's lazy node creation and lookup. In particular, an
// unconsumed walk must not create or replace nodes for later adapters.
pub struct Walk['a] {
mut:
	tree &'a LanguageServerTree
	host &'a Host
	index int
	root ProjectPath
	language string
	adapters []AdapterSettings
}
pub fn (mut iterator Walk['a]) next['a]() ?LanguageServerTreeNode {
	if iterator.index>=iterator.adapters.len {return none}
	i:=iterator.index
	iterator.index++
	return init_one(mut iterator.tree,&iterator.root,&iterator.language,&iterator.adapters[i],mut iterator.host)
}
pub fn (mut tree LanguageServerTree) init_with_adapters['a](root ProjectPath,language string,adapters []AdapterSettings,mut host Host) Walk['a] {
	return Walk['a]{tree:&tree,host:&host,root:root,language:language,adapters:adapters}
}
// All server root points for this path and language, initialized or pending.
pub fn (mut tree LanguageServerTree) walk['a](path ProjectPath,language string,manifest_name ?&string,delegate &arc.Arc[ManifestDelegate],mut host Host) Walk['a] {
	root:=tree.manifest_location_for_path(&path,manifest_name,delegate,mut host)
	adapters:=tree.adapters_for_language(&root,&language,mut host)
	return tree.init_with_adapters(root,language,adapters,mut host)
}
pub struct ServerIds['a] {
	tree &'a LanguageServerTree
	root ProjectPath
	adapters []AdapterSettings
mut:
	index int
}
pub fn (mut iterator ServerIds['a]) next['a]() ?u64 {
	for iterator.index<iterator.adapters.len {
		i:=iterator.index
		iterator.index++
		entry:=iterator.tree.entry_index(&iterator.root,&iterator.adapters[i].adapter.get().name) or {continue}
		if id:=iterator.tree.instances[entry.worktree].roots[entry.root].servers[entry.server].node.get().id() {return id}
	}
	return none
}
pub fn (tree &'a LanguageServerTree) get_with_adapters['a](root ProjectPath,adapters []AdapterSettings) ServerIds['a] {return ServerIds['a]{tree:tree,root:root,adapters:adapters}}
// All initialized server IDs for the given path, in settings order.
pub fn (tree &'a LanguageServerTree) get['a](path ProjectPath,language string,manifest_name ?&string,delegate &arc.Arc[ManifestDelegate],mut host Host) ServerIds['a] {
	root:=tree.manifest_location_for_path(&path,manifest_name,delegate,mut host)
	adapters:=tree.adapters_for_language(&root,&language,mut host)
	return tree.get_with_adapters(root,adapters)
}
// Rebase incrementally after settings changes, preserving running servers whose
// launch requirements are unchanged (for example, unaffected Python servers).
pub fn (tree &LanguageServerTree) rebase() ServerTreeRebase {return rebase_new(tree)}
// Remove initialized nodes whose IDs were requested; retain pending nodes.
pub fn (mut tree LanguageServerTree) remove_nodes(ids &[]u64) {
	for w in 0..tree.instances.len {
		for r in 0..tree.instances[w].roots.len {
			mut s:=tree.instances[w].roots[r].servers.len-1
			for s>=0 {
				if id:=tree.instances[w].roots[r].servers[s].node.get().id() {if id in *ids {tree.instances[w].roots[r].servers.delete(s)}}
				s--
			}
		}
	}
}
pub fn (mut tree LanguageServerTree) register_reused(worktree u64,language string,reused LanguageServerTreeNode) {
	mut node:=reused.weak.upgrade() or {return}
	defer {node.drop()}
	root:=ProjectPath{worktree,''}
	w,r:=tree.ensure_root(&root)
	name:=&node.get().disposition.get().server_name
	mut s:=0
	for s<tree.instances[w].roots[r].servers.len && tree.instances[w].roots[r].servers[s].name<*name {s++}
	if s==tree.instances[w].roots[r].servers.len || tree.instances[w].roots[r].servers[s].name!=*name {
		tree.instances[w].roots[r].servers.insert(s,ServerEntry{name:name.clone(),node:node.clone()})
	} else if tree.instances[w].roots[r].servers[s].node.get().id()==none {tree.instances[w].roots[r].servers[s].node=node.clone()}
	add_language(mut tree.instances[w].roots[r].servers[s].languages,&language)
}
pub struct ServerIdentity {pub: id u64 name string}
pub struct ServerTreeRebase {
pub mut:
	old_contents []WorktreeEntry
	new_tree LanguageServerTree
	// All initialized IDs seen in the old tree, in BTreeMap key order.
	all_server_ids []ServerIdentity
}
fn insert_server_identity(mut values []ServerIdentity,id u64,name string) {
	mut i:=0
	for i<values.len && values[i].id<id {i++}
	if i<values.len && values[i].id==id {values[i]=ServerIdentity{id,name}} else {values.insert(i,ServerIdentity{id,name})}
}
pub fn rebase_new(old &LanguageServerTree) ServerTreeRebase {
	mut ids:=[]ServerIdentity{}
	for w in 0..old.instances.len {for r in 0..old.instances[w].roots.len {for s in 0..old.instances[w].roots[r].servers.len {
		node:=&old.instances[w].roots[r].servers[s].node
		if id:=node.get().id() {insert_server_identity(mut ids,id,node.get().disposition.get().server_name.clone())}
	}}}
	return ServerTreeRebase{old.instances.clone(),new(old.manifest_tree.clone(),old.languages.clone(),old.toolchains.clone()),ids}
}
pub struct RebaseWalk['a] {
mut:
	rebase &'a ServerTreeRebase
	host &'a Host
	index int
	root ProjectPath
	language string
	adapters []AdapterSettings
}
fn old_node(contents &[]WorktreeEntry,path &ProjectPath,name &string) ?arc.Arc[InnerTreeNode] {
	for w in 0..contents.len {if (*contents)[w].id==path.worktree_id {
		for r in 0..(*contents)[w].roots.len {if (*contents)[w].roots[r].path==path.path {
			for s in 0..(*contents)[w].roots[r].servers.len {if (*contents)[w].roots[r].servers[s].name==*name {return (*contents)[w].roots[r].servers[s].node.clone()}}
		}}
	}}
	return none
}
fn initialize_reused(node &LanguageServerTreeNode,contents &[]WorktreeEntry) bool {
	mut live:=node.weak.upgrade() or {return false}
	defer {live.drop()}
	if live.get().id()!=none {return true}
	disposition:=live.get().disposition.get()
	mut old:=old_node(contents,&disposition.path,&disposition.server_name) or {return true}
	defer {old.drop()}
	previous:=old.get().disposition.get()
	// Compare only restart requirements. Dynamic settings are delivered through
	// DidChangeConfiguration and must not restart an otherwise reusable server.
	if disposition.toolchain==previous.toolchain && disposition.settings.get().binary==previous.settings.get().binary && disposition.settings.get().initialization_options==previous.settings.get().initialization_options {
		if id:=old.get().id() {_=live.get().get_or_initialize(id)}
	}
	return true
}
pub fn (mut iterator RebaseWalk['a]) next['a]() ?LanguageServerTreeNode {
	for iterator.index<iterator.adapters.len {
		i:=iterator.index
		iterator.index++
		node:=init_one(mut iterator.rebase.new_tree,&iterator.root,&iterator.language,&iterator.adapters[i],mut iterator.host)
		// Inspect and initialize the query result before exposing it to the caller.
		if initialize_reused(&node,&iterator.rebase.old_contents) {return node}
	}
	return none
}
pub fn (mut rebase ServerTreeRebase) walk['a](path ProjectPath,language string,manifest_name ?&string,delegate arc.Arc[ManifestDelegate],mut host Host) RebaseWalk['a] {
	root:=rebase.new_tree.manifest_location_for_path(&path,manifest_name,&delegate,mut host)
	adapters:=rebase.new_tree.adapters_for_language(&root,&language,mut host)
	return RebaseWalk['a]{rebase:&rebase,host:&host,root:root,language:language,adapters:adapters}
}
pub struct RebaseResult {pub: tree LanguageServerTree removed []ServerIdentity}
// IDs no longer referenced by the rebuilt tree can now be shut down.
pub fn (rebase ServerTreeRebase) finish() RebaseResult {
	mut preserved:=[]u64{}
	for w in 0..rebase.new_tree.instances.len {for r in 0..rebase.new_tree.instances[w].roots.len {for s in 0..rebase.new_tree.instances[w].roots[r].servers.len {
		if id:=rebase.new_tree.instances[w].roots[r].servers[s].node.get().id() {if id !in preserved {preserved<<id}}
	}}}
	mut removed:=[]ServerIdentity{}
	for i in 0..rebase.all_server_ids.len {if rebase.all_server_ids[i].id !in preserved {removed<<ServerIdentity{rebase.all_server_ids[i].id,rebase.all_server_ids[i].name.clone()}}}
	return RebaseResult{rebase.new_tree,removed}
}
pub fn (mut rebase ServerTreeRebase) server_tree() &LanguageServerTree {return &rebase.new_tree}
