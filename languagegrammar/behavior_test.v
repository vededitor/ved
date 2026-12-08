module languagegrammar

import sync.arc

fn grammar_for(fixtures map[string]QueryDefinition) Grammar {
 compiler:=new_compiler(CompilerContext{fixtures:fixtures.clone()},fixture_query_compiler)
 return new(from_language(placeholder_language(7)),compiler)
}
fn definition(names []string) QueryDefinition {return QueryDefinition{capture_names:names}}
fn resolve_context(context &ResolverContext) !Language {return placeholder_language(context.id)}
fn failing_resolver(_ &ResolverContext) !Language {return error('unlinked thread')}
fn native_alive(weak &arc.Weak[NativeLanguage]) bool {if strong:=weak.upgrade() {mut value:=strong;value.drop();return true};return false}
fn release_native_scope() arc.Weak[NativeLanguage] {native:=placeholder_language(11);return native.owner.downgrade()}

fn test_handles_ids_resolvers_and_constructor_error_query() {

 first:=new_grammar_id();second:=default_grammar_id();assert second.value==first.value+1
 native:=placeholder_language(99);mut clone:=native.clone();assert native.owner.strong_count()==2
 clone.owner.drop();assert native.owner.strong_count()==1
 weak:=release_native_scope();assert !native_alive(&weak)
 parseable:=from_resolver(ResolverContext{id:31},resolve_context)
 resolved:=parseable.resolve() or {panic(err)};assert resolved.id()==31
 copied:=parseable.clone();resolved_again:=copied.resolve() or {panic(err)};assert resolved_again.id()==31
 assert parseable.str()=='ParseableLanguage { .. }'
 with_error:=grammar_for({'(ERROR) @error':definition(['error'])})
 assert with_error.error_query!=none
 assert with_error.parseable_language() or {panic(err)}.id()==7
 without_error:=new(from_language(placeholder_language(1)),missing_compiler());assert without_error.error_query==none
 deferred:=new(from_resolver(ResolverContext{},failing_resolver),missing_compiler());assert deferred.error_query==none
 deferred.parseable_language() or {assert err.msg()=='unlinked thread';return}
 assert false
}

fn test_capture_indices_required_optional_prefixes_and_diagnostics() {

 query:=new_query(1,definition(['unknown','name','_helper','start.line','item']),no_release)
 mut captures:=[Capture{name:'item',required:true},Capture{name:'name',required:true},Capture{name:'optional'}]
 mut diagnostics:=[]Diagnostic{};name:='Lang';kind:='outline';prefixes:=['start.']
 assert populate_capture_indices(&query,&name,&kind,&prefixes,mut captures,mut diagnostics)
 assert captures[0].index==?u32(4);assert captures[1].index==?u32(1);assert captures[2].index==none
 assert diagnostics.len==1;assert diagnostics[0].severity==.warning
 assert diagnostics[0].message=="unrecognized capture name 'unknown' in Lang outline TreeSitter query (suppress this warning by prefixing with '_')"
 empty:=new_query(0,definition([]),no_release)
 assert !populate_capture_indices(&empty,&name,&kind,&prefixes,mut captures,mut diagnostics)
 assert diagnostics[1].severity==.error
 assert diagnostics[1].message=='missing required capture(s) in Lang outline TreeSitter query: item, name'
}

fn test_highlight_identifier_order_and_locked_map_snapshot() {
 arg_0:='h'
 arg_1:='variable'
 arg_2:='function.method'
 arg_3:='ignored'
 arg_4:='absent'
 arg_5:='variable'
 grammar:=grammar_for({'h':definition(['function.method','ignored','type.interface','variable','function','property'])}).with_highlights_query(&arg_0) or {panic(err)}
 config:=(&grammar).highlights_config or {panic('missing highlights')}
 assert config.identifier_capture_indices==[u32(3),4,0,5,2]
 grammar.set_highlight_map(HighlightMap{identity:41,entries:{u32(3):u32(9),u32(0):u32(12)}})
 snapshot:=grammar.highlight_map();assert grammar.highlight_map_matches(&snapshot)
 assert grammar.highlight_id_for_name(&arg_1)==?u32(9)
 assert grammar.highlight_id_for_name(&arg_2)==?u32(12)
 assert grammar.highlight_id_for_name(&arg_3)==none;assert grammar.highlight_id_for_name(&arg_4)==none
 grammar.set_highlight_map(HighlightMap{identity:42,entries:{u32(3):u32(18)}})
 assert !grammar.highlight_map_matches(&snapshot);assert snapshot.entries[u32(3)]==9
 assert grammar.highlight_id_for_name(&arg_5)==?u32(18)
}

fn test_outline_captures_and_invalid_replacement_preserves_configuration() {
 arg_0:='good'
 arg_1:='Lang'
 arg_2:='bad'
 arg_3:='Lang'
 first:=grammar_for({'good':definition(['name','annotation','context.extra','close','item','open','context']),'bad':definition(['item'])}).with_outline_query(&arg_0,&arg_1) or {panic(err)}
 config:=(&first).outline_config or {panic('missing outline')}
 assert config.item_capture_ix==4;assert config.name_capture_ix==0;assert config.annotation_capture_ix==?u32(1)
 assert config.context_capture_ix==?u32(6);assert config.extra_context_capture_ix==?u32(2)
 assert config.open_capture_ix==?u32(5);assert config.close_capture_ix==?u32(3)
 second:=first.with_outline_query(&arg_2,&arg_3) or {panic(err)}
 retained:=(&second).outline_config or {panic('invalid query replaced valid configuration')}
 assert retained.item_capture_ix==4;assert retained.name_capture_ix==0
 assert second.diagnostics.len==1;assert second.diagnostics[0].message.ends_with(': name')
}

fn test_bracket_properties_and_indent_start_suffixes() {
 arg_0:='b'
 arg_1:='Lang'
 arg_2:='i'
 arg_3:='Lang'
 bracket_query:=QueryDefinition{capture_names:['close','open'],properties:[[Property{key:'newline.only'}],[Property{key:'rainbow.exclude',value:'false'},Property{key:'unrelated'}],[Property{key:'newline.only'},Property{key:'rainbow.exclude'}],[]]}
 grammar:=grammar_for({'b':bracket_query.clone(),'i':definition(['end','start.','indent','start.line','outdent','start','_private'])}).with_brackets_query(&arg_0,&arg_1) or {panic(err)}
 brackets:=(&grammar).brackets_config or {panic('missing brackets')}
 assert brackets.open_capture_ix==1;assert brackets.close_capture_ix==0
 assert brackets.patterns.len==4;assert brackets.patterns[0].newline_only;assert !brackets.patterns[0].rainbow_exclude
 assert !brackets.patterns[1].newline_only;assert brackets.patterns[1].rainbow_exclude
 assert brackets.patterns[2].newline_only && brackets.patterns[2].rainbow_exclude
 assert !brackets.patterns[3].newline_only && !brackets.patterns[3].rainbow_exclude
 next:=grammar.with_indents_query(&arg_2,&arg_3) or {panic(err)}
 indents:=(&next).indents_config or {panic('missing indents')}
 assert indents.indent_capture_ix==2;assert indents.start_capture_ix==?u32(5)
 assert indents.end_capture_ix==?u32(0);assert indents.outdent_capture_ix==?u32(4)
 assert indents.suffixed_start_captures[u32(1)]=='';assert indents.suffixed_start_captures[u32(3)]=='line'
 assert next.diagnostics.len==0
}

fn test_text_objects_debug_objects_and_borrowed_access() {
 arg_0:='function.inside'
 arg_1:='unknown'
 arg_2:='t'
 arg_3:='Lang'
 arg_4:='d'
 arg_5:='Lang'
 assert text_object_from_capture_name(&arg_0)==?TextObject(.inside_function)
 assert TextObject.inside_function.around()==?TextObject(.around_function)
 assert TextObject.inside_class.around()==?TextObject(.around_class)
 assert TextObject.inside_comment.around()==?TextObject(.around_comment)
 assert TextObject.around_comment.around()==none
 assert text_object_from_capture_name(&arg_1)==none
 first:=grammar_for({'t':definition(['function.inside','function.around','class.inside','class.around','comment.inside','comment.around','_unknown']),'d':definition(['debug-scope','_unknown','debug-variable'])}).with_text_object_query(&arg_2,&arg_3) or {panic(err)}
 objects:=(&first).text_object_config or {panic('missing objects')};assert objects.text_objects_by_capture_ix.len==6
 assert objects.text_objects_by_capture_ix[5].object==.around_comment
 grammar:=first.with_debug_variables_query(&arg_4,&arg_5) or {panic(err)}
 debug:=grammar.debug_variables_config() or {panic('missing debug config')}
 assert debug.objects_by_capture_ix.len==2;assert debug.objects_by_capture_ix[0].object==.scope;assert debug.objects_by_capture_ix[1].index==2
 assert debug.objects_by_capture_ix[1].object==.variable
 again:=grammar.debug_variables_config() or {panic('borrow consumed configuration')};assert again.objects_by_capture_ix.len==2
 assert grammar.diagnostics.len==2;assert grammar.diagnostics[0].message.contains('textobjects');assert grammar.diagnostics[1].message.contains('debugger')
}

fn test_runnables_capture_positions_and_grouped_detection() {
 arg_0:='r'
 arg_1:='r'
 grammar:=grammar_for({'r':definition(['kind','run_item','run','tag'])}).with_runnable_query(&arg_0) or {panic(err)}
 config:=(&grammar).runnable_config or {panic('missing runnables')};assert config.supports_grouped_runnables
 assert config.extra_captures[0].kind==.named;assert config.extra_captures[0].name=='kind'
 assert config.extra_captures[1].kind==.run_item;assert config.extra_captures[2].kind==.run
 assert config.extra_captures[3].name=='tag'
 single:=grammar_for({'r':definition(['run','run-item'])}).with_runnable_query(&arg_1) or {panic(err)}
 single_config:=(&single).runnable_config or {panic('missing runnables')};assert !single_config.supports_grouped_runnables
 assert single_config.extra_captures[1].kind==.named
}

fn test_injection_aliases_pattern_precedence_and_missing_content() {
 arg_0:='good'
 arg_1:='Lang'
 arg_2:='bad'
 arg_3:='Lang'
 arg_4:='legacy'
 arg_5:='Lang'
 definition_with_settings:=QueryDefinition{capture_names:['injection.host','injection.content','injection.language'],properties:[[Property{key:'language',value:'first'},Property{key:'injection.language',value:'last'},Property{key:'combined',value:'false'}],[Property{key:'language',value:'gone'},Property{key:'injection.language'}],[Property{key:'injection.combined'}],[]]}
 first:=grammar_for({'good':definition_with_settings.clone(),'bad':definition(['language'])}).with_injection_query(&arg_0,&arg_1) or {panic(err)}
 config:=(&first).injection_config or {panic('missing injection')}
 assert config.content_capture_ix==1;assert config.language_capture_ix==?u32(2);assert config.host_capture_ix==?u32(0)
 assert config.patterns.len==4;assert config.patterns[0].language==?string('last');assert config.patterns[0].combined
 assert config.patterns[1].language==none;assert !config.patterns[1].combined
 assert config.patterns[2].combined;assert config.patterns[3].language==none
 second:=first.with_injection_query(&arg_2,&arg_3) or {panic(err)}
 preserved:=(&second).injection_config or {panic('missing content erased valid config')};assert preserved.content_capture_ix==1
 assert second.diagnostics.len==1;assert second.diagnostics[0].severity==.error
 legacy:=grammar_for({'legacy':definition(['language','content'])}).with_injection_query(&arg_4,&arg_5) or {panic(err)}
 old:=(&legacy).injection_config or {panic('missing legacy')};assert old.language_capture_ix==?u32(0);assert old.content_capture_ix==1
}

fn test_injection_ambiguity_is_an_error() {
 arg_0:='bad'
 arg_1:='Lang'
 arg_2:='bad'
 arg_3:='Lang'
 mut language_conflict:=false
 grammar_for({'bad':definition(['language','injection.language','content'])}).with_injection_query(&arg_0,&arg_1) or {assert err.msg()=='both language and injection.language captures are present';language_conflict=true}
 assert language_conflict
 mut content_conflict:=false
 grammar_for({'bad':definition(['content','injection.content'])}).with_injection_query(&arg_2,&arg_3) or {assert err.msg()=='both content and injection.content captures are present';content_conflict=true}
 assert content_conflict
}

fn test_overrides_inclusive_defaults_clones_and_bracket_commit() {
 arg_0:='o'
 arg_1:='Lang'
 overrides:={'scope':LanguageConfigOverride{opt_into_language_servers:['server'],settings:{'tab_size':'4'},disabled_bracket_ixs:[u16(99)]}}
 mut brackets:=BracketPairConfig{disabled_scopes_by_bracket_ix:[['scope'],['other','scope'],[]]}
 servers:=['server']
 grammar:=grammar_for({'o':definition(['_helper','scope.inclusive','other','scope'])}).with_override_query(&arg_0,&arg_1,&overrides,mut brackets,&servers) or {panic(err)}
 config:=(&grammar).override_config or {panic('missing overrides')}
 assert config.values.len==3;assert u32(0) !in config.values
 assert config.values[u32(1)].name=='scope';assert config.values[u32(1)].range_is_inclusive
 assert config.values[u32(1)].value.disabled_bracket_ixs==[u16(0),1]
 assert config.values[u32(1)].value.settings['tab_size']=='4'
 assert !config.values[u32(3)].range_is_inclusive
 assert config.values[u32(2)].value.disabled_bracket_ixs==[u16(1)]
 assert brackets.disabled_scopes_by_bracket_ix.len==0
 assert overrides['scope'].disabled_bracket_ixs==[u16(99)]
}

fn test_missing_override_reference_preserves_bracket_inputs() {
 arg_0:='o'
 arg_1:='Lang'
 arg_2:='o'
 arg_3:='Lang'
 overrides:={'missing':LanguageConfigOverride{}};servers:=[]string{}
 mut brackets:=BracketPairConfig{disabled_scopes_by_bracket_ix:[['present']]}
 mut failed:=false
 grammar_for({'o':definition(['present'])}).with_override_query(&arg_0,&arg_1,&overrides,mut brackets,&servers) or {assert err.msg()=='language "Lang" has overrides in config not in query: "missing"';failed=true}
 assert failed;assert brackets.disabled_scopes_by_bracket_ix==[['present']]
 empty:=map[string]LanguageConfigOverride{}
 mut disabled:=BracketPairConfig{disabled_scopes_by_bracket_ix:[['unmatched']]}
 mut failed_disabled:=false
 grammar_for({'o':definition(['present'])}).with_override_query(&arg_2,&arg_3,&empty,mut disabled,&servers) or {assert err.msg().ends_with('"unmatched"');failed_disabled=true}
 assert failed_disabled;assert disabled.disabled_scopes_by_bracket_ix==[['unmatched']]
}

fn test_all_queries_pipeline_order_errors_and_redaction() {

 fixtures:={'h':definition(['variable']),'b':definition(['open','close']),'i':definition(['indent']),'o':definition(['item','name']),'j':definition(['content']),'s':definition(['scope']),'x':definition(['redact']),'r':definition(['run']),'t':definition(['class.around']),'d':definition(['debug-variable'])}
 queries:=LanguageQueries{highlights:'h',brackets:'b',indents:'i',outline:'o',injections:'j',overrides:'s',redactions:'x',runnables:'r',text_objects:'t',debugger:'d'}
 mut config:=LanguageConfig{name:'Lang',brackets:BracketPairConfig{disabled_scopes_by_bracket_ix:[['scope']]}}
 grammar:=grammar_for(fixtures).with_queries(queries,mut config) or {panic(err)}
 assert grammar.highlights_config!=none;assert grammar.brackets_config!=none;assert grammar.indents_config!=none;assert grammar.outline_config!=none
 assert grammar.injection_config!=none;assert grammar.override_config!=none;assert grammar.redactions_config!=none
 assert grammar.runnable_config!=none;assert grammar.text_object_config!=none;assert grammar.debug_variables_config()!=none
 assert config.brackets.disabled_scopes_by_bracket_ix.len==0
 mut later:=LanguageConfig{name:'Lang',brackets:BracketPairConfig{disabled_scopes_by_bracket_ix:[['scope']]}}
 mut failed:=false
 grammar_for({'s':definition(['scope'])}).with_queries(LanguageQueries{overrides:'s',redactions:'missing'},mut later) or {assert err.msg().starts_with('Error loading redaction query: ');failed=true}
 assert failed;assert later.brackets.disabled_scopes_by_bracket_ix.len==0
 mut earlier:=LanguageConfig{name:'Lang',brackets:BracketPairConfig{disabled_scopes_by_bracket_ix:[['scope']]}}
 mut failed_first:=false
 grammar_for({'s':definition(['scope'])}).with_queries(LanguageQueries{highlights:'missing',overrides:'s'},mut earlier) or {assert err.msg().starts_with('Error loading highlights query: ');failed_first=true}
 assert failed_first;assert earlier.brackets.disabled_scopes_by_bracket_ix==[['scope']]
}
