// SPDX-License-Identifier: GPL-3.0-or-later
module languageregistry

import sync.arc

pub fn (registry &LanguageRegistry) language_for_name(name &string,host &Host) arc.Arc[Resource] {
	mut guard:=registry.state.read(); defer { guard.drop() };
	id:=host.find_name(&guard.value().available,name)
	guard.drop()
	return registry.get_or_load_language(id,host)
}
pub fn (registry &LanguageRegistry) language_name_for_extension(extension &string,host &Host) ?string {
	mut guard:=registry.state.try_read() or {return none}; defer { guard.drop() };
	return host.find_extension(&guard.value().available,extension)
}
pub fn (registry &LanguageRegistry) language_for_name_or_extension(name &string,host &Host) arc.Arc[Resource] {
	mut guard:=registry.state.read(); defer { guard.drop() };
	id:=host.find_name_or_extension(&guard.value().available,name)
	guard.drop()
	return registry.get_or_load_language(id,host)
}
pub fn (registry &LanguageRegistry) available_language_for_name(name &string,host &Host) ?AvailableLanguage {mut guard:=registry.state.read(); defer { guard.drop() };;return host.find_exact_name(&guard.value().available,name)}
/// Look up a language by its modeline name (vim filetype or emacs mode).
///
/// This performs a case-insensitive match against:
/// 1. Explicit modeline aliases defined in the language config
/// 2. The language's grammar name
/// 3. The language name itself
pub fn (registry &LanguageRegistry) available_language_for_modeline_name(name &string,host &Host) ?AvailableLanguage {mut guard:=registry.state.read(); defer { guard.drop() };;return host.find_modeline(&guard.value().available,name)}
pub fn (registry &LanguageRegistry) language_for_file(file &arc.Arc[Resource],content &[]arc.Arc[Resource],host &Host) ?u64 {
	probe:=host.file_probe(file,content)
	mut paths:=probe.paths.clone()
	if probe.windows {
		for path in probe.paths {
			if text:=host.path_utf8(&path) {if text.contains('\\') {paths<<host.path_from_utf8(text.replace('\\','/'))}}
		}
	}
	return registry.language_for_file_internal(&FileProbe{...probe,paths:paths},host)
}
pub fn (registry &LanguageRegistry) language_for_file_path(path &NativePath,host &Host) ?u64 {
	return registry.language_for_file_internal(&FileProbe{filename:host.path_filename(path),paths:[path.clone()]},host)
}
pub fn (registry &LanguageRegistry) load_language_for_file_path(path &NativePath,host &Host) arc.Arc[Resource] {
	return registry.get_or_load_language(registry.language_for_file_path(path,host),host)
}
pub fn (registry &LanguageRegistry) language_for_file_internal(probe &FileProbe,host &Host) ?u64 {mut guard:=registry.state.read(); defer { guard.drop() };;return host.find_for_file(&guard.value().available,probe)}

pub fn (sender &ServerStatusSender) subscribe(host &Host) StatusStream {
	channel:=host.new_status_channel()
	mut guard:=sender.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	id:=state.next_id
	state.next_id++
	state.senders[id]=channel.tx
	return StatusStream{receiver:channel.rx,subscription:StatusSubscription{state:sender.state.clone(),id:id}}
}
@[markused]
pub fn (mut subscription StatusSubscription) drop() {
	if subscription.released {return}
	subscription.released=true
	mut guard:=subscription.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	state.senders.delete(subscription.id)
	guard.drop()
	subscription.state.drop()
}
pub fn (sender &ServerStatusSender) send(source ?u64,name string,status arc.Arc[Resource],host &Host) {
	mut guard:=sender.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	for id in state.senders.keys() {
		channel:=state.senders[id].clone()
		if !host.send_status(&channel,ServerStatus{source:source,name:name.clone(),status:status.clone()}) {state.senders.delete(id)}
	}
}
pub fn (registry &LanguageRegistry) update_lsp_binary_status(name string,status arc.Arc[Resource],host &Host) {registry.status.send(none,name,status,host)}
pub fn (registry &LanguageRegistry) update_lsp_binary_status_for_entity(entity u64,name string,status arc.Arc[Resource],host &Host) {registry.status.send(entity,name,status,host)}
pub fn (registry &LanguageRegistry) language_server_binary_statuses(host &Host) StatusStream {return registry.status.subscribe(host)}

pub struct ConfigLoader {pub: config LanguageConfig}
pub fn (loader &ConfigLoader) run() LoadedLanguage {return LoadedLanguage{config:loader.config.clone()}}
pub fn (registry &LanguageRegistry) register_test_language(config LanguageConfig,host &Host) {
	name:=config.name.clone()
	grammar:=config.grammar.clone()
	matcher:=config.matcher.clone()
	hidden:=config.hidden
	loader:=host.wrap_config_loader(ConfigLoader{config:config})
	registration:=LanguageRegistration{name:name,grammar:grammar,matcher:matcher,hidden:hidden,loader:loader}
	registry.register_language(registration,none,host)
}
/// Register a fake language server and adapter
/// The returned channel receives a new instance of the language server every time it is started
pub fn (registry &LanguageRegistry) register_fake_lsp(language string,adapter arc.Arc[Resource],host &Host) arc.Arc[Resource] {
	parts:=host.fake_adapter_parts(adapter)
	name:=parts.adapter.get().name.clone()
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	state.add_cached_adapter(&language,host.new_cached_adapter(parts.adapter),host)
	guard.drop()
	return registry.register_fake_lsp_server(name,parts.capabilities,parts.initializer,host)
}
/// Register a fake lsp adapter (without the language server)
pub fn (registry &LanguageRegistry) register_fake_lsp_adapter(language string,adapter arc.Arc[Resource],host &Host) {
	parts:=host.fake_adapter_parts(adapter)
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	state.add_cached_adapter(&language,host.new_cached_adapter(parts.adapter),host)
}
/// Register a fake language server (without the adapter)
/// The returned channel receives a new instance of the language server every time it is started
pub fn (registry &LanguageRegistry) register_fake_lsp_server(name string,capabilities arc.Arc[Resource],initializer []arc.Arc[Resource],host &Host) arc.Arc[Resource] {
	channel:=host.new_fake_channel()
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	state.fake_servers[name]=FakeServerEntry{capabilities:capabilities,initializer:initializer,tx:channel.tx}
	return channel.rx
}
pub fn (registry &LanguageRegistry) register_fake_available_lsp_adapter(name string,adapter arc.Arc[Resource],host &Host) {
	parts:=host.fake_adapter_parts(adapter)
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	state.available_adapters[name]=parts.adapter
}
pub fn (registry &LanguageRegistry) has_fake_lsp_server(name &string) bool {mut guard:=registry.state.read(); defer { guard.drop() };;return *name in guard.value().fake_servers}

pub fn (registry &LanguageRegistry) create_fake_language_server(id u64,name &string,binary arc.Arc[Resource],host &Host) ?arc.Arc[Resource] {
 mut guard:=registry.state.write(); defer {guard.drop()}
 mut state:=unsafe{guard.value()}
 if *name !in state.fake_servers {return none}
 entry:=state.fake_servers[*name].clone()
 pair:=host.new_fake_server(id,binary,name,&entry.capabilities)
 state.fake_servers[*name]=FakeServerEntry{capabilities:entry.capabilities.clone(),initializer:entry.initializer.clone(),tx:entry.tx.clone(),servers:[pair.fake.clone()]}
 if entry.initializer.len>0 {host.initialize_fake(resource_at(&entry.initializer),&pair.fake)}
 // Emit synchronously so tests can reliably observe server creation even if the LSP startup
 // task hasn't progressed to initialization yet.
 host.send_fake(&entry.tx,pair.fake)
 return pair.server
}
