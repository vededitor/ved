// SPDX-License-Identifier: GPL-3.0-or-later
module languageregistry

import sync.arc

// If the language is already loaded, resolve with it immediately.
// If the language is already being loaded, then add this
// channel to a list that will be sent to when the load completes.
// Otherwise, start loading the language.
pub fn (registry &LanguageRegistry) load_language(id u64,host &Host) arc.Arc[Resource] {
	channel:=host.new_language_channel()
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	for language in state.languages {
		if language.get().id==id {host.send_language(&channel.tx,LanguageResult{languages:[language.clone()]});return channel.rx}
	}
	available:=host.available_get(&state.available,id) or {
		host.send_language(&channel.tx,LanguageResult{errors:[failure('language not found')]})
		return channel.rx
	}
	if id in state.loading {
		mut waiters:=state.loading[id].clone()
		waiters<<channel.tx
		state.loading[id]=waiters
	} else {
		state.loading[id]=[channel.tx]
		host.spawn_language(LanguageLoadWork{registry:registry.clone(),id:id,name:available.name.clone(),loader:available.loader.clone()})
	}
	return channel.rx
}
pub fn (registry &LanguageRegistry) get_or_load_language(id ?u64,host &Host) arc.Arc[Resource] {
	if language_id:=id {return registry.load_language(language_id,host)}
	channel:=host.new_language_channel()
	host.send_language(&channel.tx,LanguageResult{errors:[failure('language not found')]})
	return channel.rx
}

pub struct LanguageLoadWork {
pub:
	registry LanguageRegistry
	id u64
	name string
	loader arc.Arc[Resource] @[required]
}
fn (work &LanguageLoadWork) load(host &Host) LanguageResult {
	loaded:=host.load_language(&work.loader) or {return LanguageResult{errors:[host.error_failure(err)]}}
	mut grammars:=[]arc.Arc[Resource]{}
	with_queries:=loaded.config.grammar.len>0
	if with_queries {
		rx:=work.registry.get_or_load_grammar(loaded.config.grammar[0].clone(),host)
		result:=host.await_grammar(&rx) or {return LanguageResult{errors:[host.error_failure(err)]}}
		if result.errors.len>0 {return LanguageResult{errors:result.errors.clone()}}
		if result.grammars.len!=1 {return LanguageResult{errors:[failure('grammar future returned no value')]}}
		grammars=result.grammars.clone()
	}
	if language:=host.construct_language(work.id,loaded,grammars,with_queries) {return LanguageResult{languages:[language]}}
	else {return LanguageResult{errors:[host.error_failure(err)]}}
}
pub fn (work LanguageLoadWork) run(host &Host) {
	result:=work.load(host)
	if result.errors.len>0 {host.log('error','failed to load language ${work.name}:\n${failure_at(&result.errors).get().message}')}
	mut guard:=work.registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	if _:=host.available_get(&state.available,work.id) {
		if result.languages.len>0 {state.add(language_at(&result.languages).clone(),host)}
		state.mark_language_loaded(work.id,host)
		waiters:=state.loading[work.id].clone()
		state.loading.delete(work.id)
		for tx in waiters {
			if result.languages.len>0 {host.send_language(&tx,LanguageResult{languages:result.languages.clone()})}
			else if result.errors.len>0 {host.send_language(&tx,LanguageResult{errors:[wrap_failure('failed to load language ${work.name}: ${failure_at(&result.errors).get().message}',failure_at(&result.errors))]})}
		}
		return
	}
	waiters:=state.loading[work.id].clone()
	state.loading.delete(work.id)
	replacement:=host.find_exact_name(&state.available,&work.name)
	guard.drop()
	if waiters.len==0 {return}
	if language:=replacement {
		rx:=work.registry.load_language(language.id,host)
		forward:=host.await_language(&rx) or {LanguageResult{errors:[failure('language not found')]}}
		for tx in waiters {
			if forward.languages.len>0 {host.send_language(&tx,LanguageResult{languages:forward.languages.clone()})}
			else if forward.errors.len>0 {host.send_language(&tx,LanguageResult{errors:[wrap_failure('failed to load language ${work.name}: ${failure_at(&forward.errors).get().message}',failure_at(&forward.errors))]})}
		}
	} else {
		for tx in waiters {host.send_language(&tx,LanguageResult{errors:[failure('language not found')]})}
	}
}

pub fn (registry &LanguageRegistry) get_or_load_grammar(name arc.Arc[Text],host &Host) arc.Arc[Resource] {
	channel:=host.new_grammar_channel()
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	key:=name.get().value.clone()
	if key !in state.grammars {
		host.send_grammar(&channel.tx,GrammarResult{errors:[failure('no such grammar ${key}')]})
		return channel.rx
	}
	grammar:=state.grammars[key].clone()
	match grammar.kind {
		.failed {host.send_grammar(&channel.tx,GrammarResult{errors:grammar.errors.clone()})}
		.native,.loaded {host.send_grammar(&channel.tx,GrammarResult{grammars:grammar.grammar.clone()})}
		.loading {
			mut waiters:=grammar.waiters.clone()
			waiters<<channel.tx
			state.grammars[key]=AvailableGrammar{name:grammar.name.clone(),kind:.loading,paths:grammar.paths.clone(),waiters:waiters}
		}
		.unloaded {
			host.log('trace','start loading grammar ${key}')
			if grammar.paths.len!=1 {panic('unloaded grammar requires one native path')}
			state.grammars[key]=AvailableGrammar{name:grammar.name.clone(),kind:.loading,paths:grammar.paths.clone(),waiters:[channel.tx]}
			host.spawn_grammar(GrammarLoadWork{registry:registry.clone(),name:name,path:grammar.paths[0].clone()})
		}
	}
	return channel.rx
}
pub struct GrammarLoadWork {pub: registry LanguageRegistry;name arc.Arc[Text] @[required];path NativePath}
fn (work &GrammarLoadWork) load(host &Host) GrammarResult {
	bytes:=host.read_file(&work.path) or {return GrammarResult{errors:[host.error_failure(err)]}}
	name:=host.path_stem(&work.path) or {return GrammarResult{errors:[failure('invalid grammar filename')]}}
	parser:=host.parser()
	store:=host.take_wasm_store(&parser)
	mut result:=GrammarResult{}
	if grammar:=host.load_wasm(&store,&name,&bytes) {result=GrammarResult{grammars:[grammar]}}
	else {result=GrammarResult{errors:[host.error_failure(err)]}}
	host.put_wasm_store(&parser,store)
	return result
}
pub fn (work GrammarLoadWork) run(host &Host) {
	result:=work.load(host)
	name:=work.name.get().value.clone()
	host.log('trace','finish loading grammar ${name}')
	mut guard:=work.registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	mut waiters:=[]arc.Arc[Resource]{}
	if name in state.grammars && state.grammars[name].kind==.loading {waiters=state.grammars[name].waiters.clone()}
	stored_name:=if name in state.grammars {state.grammars[name].name.clone()} else {work.name.clone()}
 value:=if result.grammars.len>0 {AvailableGrammar{name:stored_name.clone(),kind:.loaded,paths:[work.path.clone()],grammar:result.grammars.clone()}}
 else {AvailableGrammar{name:stored_name.clone(),kind:.failed,errors:result.errors.clone()}}
 state.grammars[name]=value
	for tx in waiters {host.send_grammar(&tx,result.clone())}
}
