module editorconfigstore

import sync.arc
import os

pub struct Section implements IClone {pub: pattern string props map[string]string}
pub struct Editorconfig implements IClone {pub: is_root bool sections []Section}
pub struct Properties {pub mut: values map[string]string}
// ec4rs parsing, pattern matching and fallback rules are sibling operations.
// A concrete parser must preserve ec4rs semantics, including glob syntax.
pub interface Ec4rs {
	parse_root(contents &string) !bool
	parse_sections(contents &string) ![]Section
	applies_to(section &Section,path &string) bool
	use_fallbacks(mut properties Properties)
}
pub fn from_str(contents &string,parser &Ec4rs) !Editorconfig {
	root:=parser.parse_root(contents) or {return error('creating editorconfig parser: '+err.msg())}
	sections:=parser.parse_sections(contents) or {return error('parsing editorconfig sections: '+err.msg())}
	return Editorconfig{root,sections}
}
pub struct LocalSettingsPath implements IClone {pub: outside bool path string}
pub struct ConfigEntry {pub: content string parsed ?Editorconfig}
pub struct ConfigRef {pub: path LocalSettingsPath entry arc.Arc[ConfigEntry]}
pub struct WorktreeState {
pub mut:
	internal_configs map[string]arc.Arc[ConfigEntry]
	external_config_paths map[string]bool
}
pub struct Lease implements Drop {
pub:
	id u64
	release fn(u64)=no_release
}
fn no_release(_ u64) {}
pub fn (mut lease Lease) drop(){lease.release(lease.id)}
pub struct ExternalConfigChanged {pub: path LocalSettingsPath content ?string affected_worktree_ids []u64}
pub interface Fs {load(path &string) !string}
pub struct DiscoveryJob {pub: worktree_id u64 root arc.Arc[string] fs arc.Arc[Fs]}
pub struct WatchJob {pub: directory arc.Arc[string] fs arc.Arc[Fs]}
// Schedulers own each job and lease. A discovery runs run_discovery; every
// config stream value invokes watch_content. Lease drop cancels the task and
// its watch_config_file child; callbacks must stop once the store is dropped.
pub interface Runtime {
mut:
	start_discovery(job DiscoveryJob) Lease
	start_watch(job WatchJob) Lease
	emit(event ExternalConfigChanged)
	log_error(message string)
}
pub struct EditorconfigStore {
pub:
	parser Ec4rs
pub mut:
	external_entries map[string]arc.Arc[ConfigEntry]
	worktree_state map[u64]WorktreeState
	local_external_config_watchers map[string]Lease
	local_external_config_discovery_tasks map[u64]Lease
}
pub fn (mut store EditorconfigStore) set_configs(worktree_id u64,path LocalSettingsPath,content ?string) ! {
	if text:=content {
		if worktree_id !in store.worktree_state {store.worktree_state[worktree_id]=WorktreeState{}}
		if path.outside {
			store.worktree_state[worktree_id].external_config_paths[path.path.clone()]=true
			if current:=store.external_entries[path.path] {if current.get().content==text {return}}
			parsed:=from_str(&text,&store.parser) or {
				store.external_entries[path.path.clone()]=arc.new(ConfigEntry{content:text.clone()})
				return error('Editorconfig '+os.join_path(path.path,'.editorconfig')+': '+err.msg())
			}
			store.external_entries[path.path.clone()]=arc.new(ConfigEntry{text.clone(),parsed})
		} else {
			if current:=store.worktree_state[worktree_id].internal_configs[path.path] {if current.get().content==text {return}}
			parsed:=from_str(&text,&store.parser) or {
				store.worktree_state[worktree_id].internal_configs[path.path.clone()]=arc.new(ConfigEntry{content:text.clone()})
				return error('Editorconfig '+os.join_path(path.path,'.editorconfig')+': '+err.msg())
			}
			store.worktree_state[worktree_id].internal_configs[path.path.clone()]=arc.new(ConfigEntry{text.clone(),parsed})
		}
	} else if path.outside {
		if worktree_id in store.worktree_state {store.worktree_state[worktree_id].external_config_paths.delete(path.path)}
		mut still_used:=false
		for _,state in store.worktree_state {if path.path in state.external_config_paths {still_used=true;break}}
		if !still_used {store.external_entries.delete(path.path);store.local_external_config_watchers.delete(path.path)}
	} else if worktree_id in store.worktree_state {store.worktree_state[worktree_id].internal_configs.delete(path.path)}
}
pub fn (mut store EditorconfigStore) remove_for_worktree(id u64) {
	store.local_external_config_discovery_tasks.delete(id)
	if id !in store.worktree_state {return}
	paths:=store.worktree_state[id].external_config_paths.keys()
	store.worktree_state.delete(id)
	mut used:=map[string]bool{}
	for _,state in store.worktree_state {for path,_ in state.external_config_paths {used[path.clone()]=true}}
	for path in paths {if path !in used {store.external_entries.delete(path.clone());store.local_external_config_watchers.delete(path)}}
}
pub fn (store &EditorconfigStore) has_worktree_state(id u64) bool {
	return id in store.worktree_state || id in store.local_external_config_discovery_tasks
}
pub fn (store &EditorconfigStore) internal_configs(id u64) []ConfigRef {
	mut result:=[]ConfigRef{}
	if id !in store.worktree_state {return result}
	mut paths:=store.worktree_state[id].internal_configs.keys();paths.sort()
	for path in paths {result<<ConfigRef{LocalSettingsPath{false,path.clone()},store.worktree_state[id].internal_configs[path].clone()}}
	return result
}
pub fn (store &EditorconfigStore) external_configs(id u64) []ConfigRef {
	mut result:=[]ConfigRef{}
	if id !in store.worktree_state {return result}
	mut paths:=store.worktree_state[id].external_config_paths.keys();paths.sort()
	for path in paths {if entry:=store.external_entries[path] {result<<ConfigRef{LocalSettingsPath{true,path.clone()},entry.clone()}}}
	return result
}
pub fn (store &EditorconfigStore) local_editorconfig_settings(id u64) []ConfigRef {
	mut result:=store.external_configs(id)
	result<<store.internal_configs(id)
	return result
}
fn (store &EditorconfigStore) external_content(path &string) ?string {
	if *path !in store.external_entries {return none}
	return store.external_entries[*path].get().content.clone()
}
pub fn (mut store EditorconfigStore) discover_local_external_configs_chain(id u64,root arc.Arc[string],fs arc.Arc[Fs],mut runtime Runtime) {
	// We should only have one discovery task per worktree.
	if id in store.local_external_config_discovery_tasks {return}
	task:=runtime.start_discovery(DiscoveryJob{id,root,fs})
	store.local_external_config_discovery_tasks[id]=task
}
pub fn run_discovery(job &DiscoveryJob,mut store EditorconfigStore,mut runtime Runtime) {
	mut paths:=[]string{}
	mut current:=parent_path(job.root.get())
	for {
		dir:=current or {break}
		file:=os.join_path(dir,'.editorconfig')
		if _:=job.fs.get().load(&file) {paths<<dir.clone()}
		current=parent_path(&dir)
	}
	for dir in paths {
		if job.worktree_id !in store.worktree_state {store.worktree_state[job.worktree_id]=WorktreeState{}}
		// Register membership before watchers emit their first value, so they
		// can route events to the right worktrees. set_configs populates this again.
		store.worktree_state[job.worktree_id].external_config_paths[dir.clone()]=true
		if dir in store.local_external_config_watchers {
			if content:=store.external_content(&dir) {
				runtime.emit(ExternalConfigChanged{LocalSettingsPath{true,dir.clone()},content,[job.worktree_id]})
			} else {runtime.log_error('Watcher exists for '+dir+' but no config found in external_configs')}
		} else {
			task:=watch_local_external_config(job.fs.clone(),arc.new(dir.clone()),mut runtime)
			store.local_external_config_watchers[dir.clone()]=task
		}
	}
}
fn parent_path(path &string) ?string {
	if *path=='' || *path==os.path_separator {return none}
	parent:=os.dir(*path)
	if parent==*path {return none}
	return if parent=='.' {''} else {parent.clone()}
}
pub fn watch_local_external_config(fs arc.Arc[Fs],directory arc.Arc[string],mut runtime Runtime) Lease {
	return runtime.start_watch(WatchJob{directory,fs})
}
pub fn watch_content(store &EditorconfigStore,directory &string,text string,mut runtime Runtime) {
	content:=if text=='' {?string(none)} else {?string(text)}
	mut ids:=store.worktree_state.keys();ids.sort()
	mut affected:=[]u64{}
	for id in ids {if *directory in store.worktree_state[id].external_config_paths {affected<<id}}
	runtime.emit(ExternalConfigChanged{LocalSettingsPath{true,directory.clone()},content,affected})
}
pub fn (store &EditorconfigStore) properties(id u64,path &string) ?Properties {
	internal_exists:=id in store.worktree_state && store.worktree_state[id].internal_configs.len>0
	external:=store.external_configs(id)
	if !internal_exists && external.len==0 {return none}
	mut properties:=Properties{}
	mut internal_root:=false
	if id in store.worktree_state {
		if entry:=store.worktree_state[id].internal_configs[''] {if parsed:=entry.get().parsed {internal_root=parsed.is_root}}
	}
	if !internal_root {
		for entry in external {
			if parsed:=entry.entry.get().parsed {
				if parsed.is_root {properties=Properties{}}
				for section in parsed.sections {apply_relevant_properties(&section,path,mut properties,&store.parser)}
			}
		}
	}
	if id in store.worktree_state {
		mut configs:=[]arc.Arc[ConfigEntry]{}
		mut ancestor:=path.clone()
		for {
			if entry:=store.worktree_state[id].internal_configs[ancestor] {
				config:=entry.get().parsed or {return none}
				configs<<entry.clone()
				if config.is_root {break}
			}
			ancestor=parent_path(&ancestor) or {break}
		}
		for i:=configs.len-1;i>=0;i-- {
			config:=configs[i].get().parsed or {return none}
			if config.is_root {properties=Properties{}}
			for section in config.sections {apply_relevant_properties(&section,path,mut properties,&store.parser)}
		}
	}
	store.parser.use_fallbacks(mut properties)
	return properties
}
pub fn apply_relevant_properties(section &Section,path &string,mut properties Properties,parser &Ec4rs) {
	if !parser.applies_to(section,path) {return}
	for key,value in section.props {
		if key in ['indent_style','indent_size','tab_width','end_of_line','max_line_length','insert_final_newline','trim_trailing_whitespace'] {properties.values[key.clone()]=value.clone()}
	}
}
