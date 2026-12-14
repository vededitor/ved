// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module languageregistry
import sync.arc
struct TestState {
mut:
 next u64 = 1
 next_language u64 = 1
 notifications int
 restored int
 available map[u64]AvailableLanguage
 configs map[u64]LanguageConfig
 language_jobs []LanguageLoadWork
 grammar_jobs []GrammarLoadWork
 language_results map[u64]LanguageResult
 grammar_results map[u64]GrammarResult
 status_results map[u64]ServerStatus
 closed map[u64]bool
 fail_grammar bool
}
struct TestHost implements IClone { state Cell[TestState] = cell(TestState{}); released arc.Atomic[int] = arc.new_atomic(0) }
struct TestNative implements Drop { released arc.Atomic[int] }
fn (mut value TestNative) drop() {value.released.add(1)}
fn (host &TestHost) token(id u64) arc.Arc[Resource] {return resource(id,TestNative{released:host.released.clone()})}
fn (host &TestHost) channel() Channel {mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};id:=state.next;state.next++;owner:=host.token(id);return Channel{tx:owner.clone(),rx:owner}}
fn (host &TestHost) config(name string, grammar bool) LanguageConfig {return LanguageConfig{name:name,matcher:host.token(1000),grammar:if grammar {[shared_text('grammar')]} else {[]arc.Arc[Text]{}}}}
fn (host &TestHost) new_available_languages() arc.Arc[Resource] { return host.token(0) }
fn (host &TestHost) new_watch() Channel { return host.channel() }
fn (host &TestHost) plain_text() arc.Arc[Language] { return arc.new(Language{id:0,config:host.config('Plain Text',false),native:host.token(1001)}) }
fn (host &TestHost) available_add(available &arc.Arc[Resource], value AvailableLanguage) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.available[value.id]=value }
fn (host &TestHost) available_register(available &arc.Arc[Resource], registration LanguageRegistration, manifest ?string, origin Origin) ?bool { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};mut previous:=false;mut old_ids:=[]u64{};for id,value in state.available {if value.name==registration.name {if origin==.extension && value.origin==.native{return none};previous=value.loaded;old_ids<<id}};for id in old_ids {state.available.delete(id)};id:=state.next_language;state.next_language++;state.available[id]=AvailableLanguage{id:id,name:registration.name,grammar:registration.grammar,matcher:registration.matcher,hidden:registration.hidden,manifest_name:manifest,loader:registration.loader,origin:origin};return previous }
fn (host &TestHost) remove_extension_languages(available &arc.Arc[Resource], names &[]string) []string { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};mut removed:=[]string{};for id in state.available.keys() {value:=state.available[id].clone();if value.origin==.extension && value.name in *names {removed<<value.name.clone();state.available.delete(id)}};return removed }
fn (host &TestHost) unloaded_names(available &arc.Arc[Resource]) []string { mut guard:=host.state.read(); defer { guard.drop() };;mut values:=[]string{};for _,value in guard.value().available {if !value.loaded {values<<value.name.clone()}};return values }
fn (host &TestHost) mark_all_unloaded(available &arc.Arc[Resource]) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};for id in state.available.keys() {old:=state.available[id].clone();state.available[id]=AvailableLanguage{...old,loaded:false}} }
fn (host &TestHost) mark_loaded(available &arc.Arc[Resource], id u64) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};old:=state.available[id].clone();state.available[id]=AvailableLanguage{...old,loaded:true} }
fn (host &TestHost) available_get(available &arc.Arc[Resource], id u64) ?AvailableLanguage { mut guard:=host.state.read(); defer { guard.drop() };;if id in guard.value().available {return guard.value().available[id].clone()};return none }
fn (host &TestHost) find_name(available &arc.Arc[Resource], name &string) ?u64 { mut guard:=host.state.read(); defer { guard.drop() };;for id,value in guard.value().available {if value.name.to_lower()==name.to_lower() {return id}};return none }
fn (host &TestHost) find_name_or_extension(available &arc.Arc[Resource], name &string) ?u64 { panic('unused find_name_or_extension') }
fn (host &TestHost) find_extension(available &arc.Arc[Resource], extension &string) ?string { panic('unused find_extension') }
fn (host &TestHost) find_exact_name(available &arc.Arc[Resource], name &string) ?AvailableLanguage { mut guard:=host.state.read(); defer { guard.drop() };;for _,value in guard.value().available {if value.name==*name {return value.clone()}};return none }
fn (host &TestHost) find_modeline(available &arc.Arc[Resource], name &string) ?AvailableLanguage { panic('unused find_modeline') }
fn (host &TestHost) find_for_file(available &arc.Arc[Resource], probe &FileProbe) ?u64 { panic('unused find_for_file') }
fn (host &TestHost) file_probe(file &arc.Arc[Resource], content &[]arc.Arc[Resource]) FileProbe { panic('unused file_probe') }
fn (host &TestHost) path_filename(path &NativePath) ?string { panic('unused path_filename') }
fn (host &TestHost) path_utf8(path &NativePath) ?string { panic('unused path_utf8') }
fn (host &TestHost) path_from_utf8(path string) NativePath { panic('unused path_from_utf8') }
fn (host &TestHost) path_join(path &NativePath, name &string) NativePath { panic('unused path_join') }
fn (host &TestHost) notify(sender &arc.Arc[Resource]) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.notifications++ }
fn (host &TestHost) log(level string, message string) {  }
fn (host &TestHost) set_language_theme(language &arc.Arc[Language], theme &arc.Arc[Resource]) {  }
fn (host &TestHost) settings_soft_wrap(value int) int { return value }
fn (host &TestHost) unicode_lowercase(value &string) string {return value.to_lower()}
fn (host &TestHost) default_settings() LanguageSettings { return LanguageSettings{} }
fn (host &TestHost) new_cached_adapter(adapter arc.Arc[Adapter]) arc.Arc[CachedAdapter] { name:=adapter.get().name.clone();return arc.new(CachedAdapter{name:name,adapter:adapter,native:host.token(2000)}) }
fn (host &TestHost) already_loaded_loader() arc.Arc[Resource] { return host.token(99999) }
fn (host &TestHost) new_language_channel() Channel { return host.channel() }
fn (host &TestHost) new_grammar_channel() Channel { return host.channel() }
fn (host &TestHost) new_status_channel() Channel { return host.channel() }
fn (host &TestHost) send_language(sender &arc.Arc[Resource], result LanguageResult) bool { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.language_results[sender.get().id]=result;return true }
fn (host &TestHost) send_grammar(sender &arc.Arc[Resource], result GrammarResult) bool { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.grammar_results[sender.get().id]=result;return true }
fn (host &TestHost) send_status(sender &arc.Arc[Resource], status ServerStatus) bool { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};id:=sender.get().id;if id in state.closed{return false};state.status_results[id]=status;return true }
fn (host &TestHost) await_language(receiver &arc.Arc[Resource]) !LanguageResult { for _ in 0..100 {mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};if receiver.get().id in state.language_results{return state.language_results[receiver.get().id].clone()};if state.language_jobs.len==0{return error('channel canceled')};work:=state.language_jobs.pop();guard.drop();adapter:=Host(host.clone());work.run(&adapter)};return error('executor did not settle') }
fn (host &TestHost) await_grammar(receiver &arc.Arc[Resource]) !GrammarResult { for _ in 0..100 {mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};if receiver.get().id in state.grammar_results{return state.grammar_results[receiver.get().id].clone()};if state.grammar_jobs.len==0{return error('channel canceled')};work:=state.grammar_jobs.pop();guard.drop();adapter:=Host(host.clone());work.run(&adapter)};return error('executor did not settle') }
fn (host &TestHost) load_language(loader &arc.Arc[Resource]) !LoadedLanguage { mut guard:=host.state.read(); defer { guard.drop() };;if loader.get().id !in guard.value().configs{return error('already loaded')};return LoadedLanguage{config:guard.value().configs[loader.get().id].clone()} }
fn (host &TestHost) construct_language(id u64, loaded LoadedLanguage, grammar []arc.Arc[Resource], with_queries bool) !arc.Arc[Language] { return arc.new(Language{id:id,config:loaded.config,native:host.token(3000)}) }
fn (host &TestHost) spawn_language(work LanguageLoadWork) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.language_jobs<<work }
fn (host &TestHost) spawn_grammar(work GrammarLoadWork) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.grammar_jobs<<work }
fn (host &TestHost) read_file(path &NativePath) ![]u8 { return [u8(1),2,3] }
fn (host &TestHost) path_stem(path &NativePath) ?string { return 'grammar'.to_owned() }
fn (host &TestHost) parser() arc.Arc[Resource] { return host.token(4000) }
fn (host &TestHost) take_wasm_store(parser &arc.Arc[Resource]) arc.Arc[Resource] { return host.token(4001) }
fn (host &TestHost) load_wasm(store &arc.Arc[Resource], name &string, bytes &[]u8) !arc.Arc[Resource] { mut guard:=host.state.read(); defer { guard.drop() };;if guard.value().fail_grammar{return error('wasm error')};return host.token(4002) }
fn (host &TestHost) put_wasm_store(parser &arc.Arc[Resource], store arc.Arc[Resource]) { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.restored++ }
fn (host &TestHost) error_failure(error IError) arc.Arc[Failure] { return failure(error.msg()) }
fn (host &TestHost) wrap_config_loader(loader ConfigLoader) arc.Arc[Resource] { mut guard:=host.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};id:=state.next;state.next++;state.configs[id]=loader.config;return host.token(id) }
fn (host &TestHost) new_fake_channel() Channel { return host.channel() }
fn (host &TestHost) fake_adapter_parts(adapter arc.Arc[Resource]) FakeAdapterParts { panic('unused fake_adapter_parts') }

fn registration(name string, fixture &TestHost, host &Host) LanguageRegistration {
 config:=fixture.config(name,false)
 language_name:=config.name.clone()
 matcher:=config.matcher.clone()
 loader:=host.wrap_config_loader(ConfigLoader{config:config})
 return LanguageRegistration{name:language_name,matcher:matcher,loader:loader}
}
fn test_registration_outcome_borrows_and_rejection_count() {
 outcome:=rejected(3)
 assert outcome.removed().len==0
 assert *outcome.registrations()==[LanguageRegistrationStatus.rejected,.rejected,.rejected]
 assert LanguageRegistrationStatus.registered.is_registered()
}
fn test_native_language_precedence_and_atomic_extension_notification() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 registry.register_language(registration('Native',&fixture,&host),none,&host)
 old_version:=registry.version()
 rejected:=registry.update_extension_languages(&[]string{},&[]string{},[registration('Native',&fixture,&host)],&host)
 assert rejected.statuses==[LanguageRegistrationStatus.rejected]
 assert registry.version()==old_version
 before:=registry.version()
 result:=registry.update_extension_languages(&[]string{},&[]string{},[registration('First',&fixture,&host),registration('Second',&fixture,&host)],&host)
 assert result.statuses==[LanguageRegistrationStatus.registered,.registered]
 assert registry.version()==before+1
}
fn test_language_load_coalesces_and_replacement_evicts_old_owner() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 registry.update_extension_languages(&[]string{},&[]string{},[registration('Lang',&fixture,&host)],&host)
 name:='Lang'
 first:=registry.language_for_name(&name,&host)
 second:=registry.language_for_name(&name,&host)
 {mut guard:=fixture.state.read(); defer { guard.drop() };;assert guard.value().language_jobs.len==1}
 first_result:=host.await_language(&first) or {panic(err)}
 second_result:=host.await_language(&second) or {panic(err)}
 assert arc.ptr_eq(language_at(&first_result.languages),language_at(&second_result.languages))
 registry.update_extension_languages(&['Lang'],&[]string{},[registration('Lang',&fixture,&host)],&host)
 replacement:=registry.language_for_name(&name,&host)
 replacement_result:=host.await_language(&replacement) or {panic(err)}
 assert !arc.ptr_eq(language_at(&first_result.languages),language_at(&replacement_result.languages))
}
fn test_stale_language_load_redirects_waiters_to_replacement() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 registry.update_extension_languages(&[]string{},&[]string{},[registration('Lang',&fixture,&host)],&host)
 name:='Lang'
 rx:=registry.language_for_name(&name,&host)
 registry.update_extension_languages(&['Lang'],&[]string{},[registration('Lang',&fixture,&host)],&host)
 result:=host.await_language(&rx) or {panic(err)}
 current:=registry.available_language_for_name(&name,&host) or {panic('missing')}
 assert result.languages.len==1
 assert result.languages[0].get().id==current.id
}
fn test_grammar_failure_restores_store_and_is_cached() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 registry.register_wasm_grammars([WasmGrammar{name:shared_text('grammar'),path:NativePath{bytes:'grammar.wasm'.bytes()}}],&host)
 {mut guard:=fixture.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.fail_grammar=true}
 first:=registry.get_or_load_grammar(shared_text('grammar'),&host)
 result:=host.await_grammar(&first) or {panic(err)}
 assert result.errors[0].get().message=='wasm error'
 {mut guard:=fixture.state.read(); defer { guard.drop() };;assert guard.value().restored==1}
 second:=registry.get_or_load_grammar(shared_text('grammar'),&host)
 cached:=host.await_grammar(&second) or {panic(err)}
 assert arc.ptr_eq(failure_at(&result.errors),failure_at(&cached.errors))
 {mut guard:=fixture.state.read(); defer { guard.drop() };;assert guard.value().grammar_jobs.len==0}
}
fn test_native_grammar_cannot_be_replaced_or_removed_by_extensions() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 original:=fixture.token(5000)
 registry.register_native_grammars([NativeGrammar{name:shared_text('Grammar'),grammar:original.clone()}])
 registry.register_wasm_grammars([WasmGrammar{name:shared_text('Grammar'),path:NativePath{bytes:'grammar.wasm'.bytes()}}],&host)
 registry.remove_languages(&[]string{},&['Grammar'],&host)
 rx:=registry.get_or_load_grammar(shared_text('Grammar'),&host)
 result:=host.await_grammar(&rx) or {panic(err)}
 assert arc.ptr_eq(&original,resource_at(&result.grammars))
}
fn test_adapters_reorder_and_extension_precedence() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 native:=arc.new(Adapter{name:'server',native:fixture.token(50)})
 other:=arc.new(Adapter{name:'other',native:fixture.token(51)})
 registry.register_lsp_adapter('Lang',native.clone(),&host)
 registry.register_lsp_adapter('Lang',other,&host)
 registry.register_lsp_adapter('Lang',arc.new(Adapter{name:'server',extension:true,native:fixture.token(52)}),&host)
 name:='Lang'
 list:=registry.lsp_adapters(&name)
 assert list.len==2
 before:=registry.version()
 registry.reorder_language_servers(&name,[list[1].clone()])
 reordered:=registry.lsp_adapters(&name)
 assert reordered[0].get().name=='other'
 assert reordered[1].get().name=='server'
 assert registry.version()==before
}
fn test_status_subscription_drop_unregisters_and_failed_send_prunes() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 sender:=ServerStatusSender{}
 mut stream:=sender.subscribe(&host)
 {mut guard:=sender.state.read(); defer { guard.drop() };;assert guard.value().senders.len==1}
 stream.subscription.drop()
 {mut guard:=sender.state.read(); defer { guard.drop() };;assert guard.value().senders.len==0}
 other:=sender.subscribe(&host)
 {mut guard:=fixture.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};state.closed[other.receiver.get().id]=true}
 sender.send(none,'server',fixture.token(7000),&host)
 {mut guard:=sender.state.read(); defer { guard.drop() };;assert guard.value().senders.len==0}
}
fn test_language_ids_are_monotonic_and_reload_preserves_settings() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 assert registry.next_language_server_id()==0
 assert registry.next_language_server_id()==1
 before:=registry.language_settings().languages.len
 registry.reload(&host)
 assert registry.to_vec().len==0
 assert registry.language_settings().languages.len==before
 assert registry.reload_count()==1
}

fn (host &TestHost) new_fake_server(id u64,binary arc.Arc[Resource],name &string,capabilities &arc.Arc[Resource]) FakeServerPair {panic('unused new_fake_server')}
fn (host &TestHost) initialize_fake(initializer &arc.Arc[Resource],server &arc.Arc[Resource]) {panic('unused initialize_fake')}
fn (host &TestHost) send_fake(sender &arc.Arc[Resource],server arc.Arc[Resource]) bool {panic('unused send_fake')}

fn test_grammar_name_retains_original_shared_key_on_equal_replacement() {
 fixture:=TestHost{}
 host:=Host(fixture.clone())
 registry:=new_registry(fixture.token(90),&host)
 name:=shared_text('Grammar')
 registry.register_native_grammars([NativeGrammar{name:name.clone(),grammar:fixture.token(700)}])
 registry.register_native_grammars([NativeGrammar{name:shared_text('Grammar'),grammar:fixture.token(701)}])
 names:=registry.grammar_names(&host)
 assert names.len==1
 assert arc.ptr_eq(text_at(&names),&name)
}
