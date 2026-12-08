module languagegrammar

pub fn populate_capture_indices(query &Query,language_name &string,query_type &string,prefixes &[]string,mut captures []Capture,mut diagnostics []Diagnostic) bool {
 mut found:=[]int{}
 for index,name in query.capture_names() {
  mut matched:=false
  for capture_index,mut capture in captures {if capture.name==*name {capture.index=u32(index);if capture.required {found<<capture_index};matched=true;break}}
  if matched {continue}
  mut allowed:=name.starts_with('_')
  for prefix in prefixes {if name.starts_with(prefix) {allowed=true;break}}
  if !allowed {diagnostics<<Diagnostic{severity:.warning,message:"unrecognized capture name '${name}' in ${*language_name} ${*query_type} TreeSitter query (suppress this warning by prefixing with '_')"}}
 }
 mut missing:=[]string{}
 for index,capture in captures {if capture.required && index !in found {missing<<capture.name.clone()}}
 success:=missing.len==0
 if !success {diagnostics<<Diagnostic{severity:.error,message:'missing required capture(s) in ${*language_name} ${*query_type} TreeSitter query: '+missing.join(', ')}}
 return success
}
fn validate_indices(query &Query,language_name &string,query_type string,prefixes []string,mut captures []Capture,mut diagnostics []Diagnostic) bool {return populate_capture_indices(query,language_name,&query_type,&prefixes,mut captures,mut diagnostics)}
fn required(captures &[]Capture,index int) u32 {return captures[index].index or {panic('missing required capture after successful validation')}}
fn (mut out Grammar) configure_highlights_query(source &string) ! {
 query:=out.compile(source)!
 mut identifiers:=[]u32{}
 for name in ['variable','constant','constructor','function','function.method','function.method.call','function.special','property','type','type.interface'] {if index:=query.capture_index_for_name(&name) {identifiers<<index}}
 out.highlights_config=HighlightsConfig{query:query,identifier_capture_indices:identifiers}
 return
}
fn (mut out Grammar) configure_runnable_query(source &string) ! {
 query:=out.compile(source)!;mut captures:=[]RunnableCapture{};mut grouped:=false
 for name in query.capture_names() {if *name=='run' {captures<<RunnableCapture{kind:.run}} else if *name=='run_item' {captures<<RunnableCapture{kind:.run_item};grouped=true} else {captures<<RunnableCapture{kind:.named,name:name.clone()}}}
 out.runnable_config=RunnableConfig{query:query,extra_captures:captures,supports_grouped_runnables:grouped};return
}
fn (mut out Grammar) configure_outline_query(source &string,language_name &string) ! {
 query:=out.compile(source)!
 mut captures:=[Capture{name:'item',required:true},Capture{name:'name',required:true},Capture{name:'context'},Capture{name:'context.extra'},Capture{name:'open'},Capture{name:'close'},Capture{name:'annotation'}]
 if validate_indices(&query,language_name,'outline',[],mut captures,mut out.diagnostics) {out.outline_config=OutlineConfig{query:query,item_capture_ix:required(&captures,0),name_capture_ix:required(&captures,1),context_capture_ix:captures[2].index,extra_context_capture_ix:captures[3].index,open_capture_ix:captures[4].index,close_capture_ix:captures[5].index,annotation_capture_ix:captures[6].index}}
 return
}
fn (mut out Grammar) configure_text_object_query(source &string,language_name &string) ! {
 query:=out.compile(source)!;mut objects:=[]CapturedTextObject{}
 for i,name in query.capture_names() {if object:=text_object_from_capture_name(name) {objects<<CapturedTextObject{index:u32(i),object:object}} else {out.diagnostics<<Diagnostic{severity:.warning,message:"unrecognized capture name '${name}' in ${*language_name} textobjects TreeSitter query"}}}
 out.text_object_config=TextObjectConfig{query:query,text_objects_by_capture_ix:objects};return
}
fn (mut out Grammar) configure_debug_variables_query(source &string,language_name &string) ! {
 query:=out.compile(source)!;mut objects:=[]CapturedDebuggerObject{}
 for i,name in query.capture_names() {if object:=debugger_text_object_from_capture_name(name) {objects<<CapturedDebuggerObject{index:u32(i),object:object}} else {out.diagnostics<<Diagnostic{severity:.warning,message:"unrecognized capture name '${name}' in ${*language_name} debugger TreeSitter query"}}}
 out.debug_configs=[DebugVariablesConfig{query:query,objects_by_capture_ix:objects}];return
}
fn (mut out Grammar) configure_brackets_query(source &string,language_name &string) ! {
 query:=out.compile(source)!;mut captures:=[Capture{name:'open',required:true},Capture{name:'close',required:true}]
 if validate_indices(&query,language_name,'brackets',[],mut captures,mut out.diagnostics) {
  mut patterns:=[]BracketsPatternConfig{}
  for index in 0..query.pattern_count() {mut newline:=false;mut rainbow:=false;for setting in query.property_settings(index) {if setting.key=='newline.only' {newline=true};if setting.key=='rainbow.exclude' {rainbow=true}};patterns<<BracketsPatternConfig{newline_only:newline,rainbow_exclude:rainbow}}
  out.brackets_config=BracketsConfig{query:query,open_capture_ix:required(&captures,0),close_capture_ix:required(&captures,1),patterns:patterns}
 }
 return
}
fn (mut out Grammar) configure_indents_query(source &string,language_name &string) ! {
 query:=out.compile(source)!;mut captures:=[Capture{name:'indent',required:true},Capture{name:'start'},Capture{name:'end'},Capture{name:'outdent'}]
 if validate_indices(&query,language_name,'indents',['start.'],mut captures,mut out.diagnostics) {
  mut suffixes:=map[u32]string{}
  for i,name in query.capture_names() {if name.starts_with('start.') {suffixes[u32(i)]=name['start.'.len..]}}
  out.indents_config=IndentConfig{query:query,indent_capture_ix:required(&captures,0),start_capture_ix:captures[1].index,end_capture_ix:captures[2].index,outdent_capture_ix:captures[3].index,suffixed_start_captures:suffixes}
 }
 return
}
fn first_index(first ?u32,second ?u32) ?u32 {if value:=first {return value};return second}
fn (mut out Grammar) configure_injection_query(source &string,language_name &string) ! {
 query:=out.compile(source)!;mut captures:=[Capture{name:'language'},Capture{name:'injection.language'},Capture{name:'content'},Capture{name:'injection.content'},Capture{name:'injection.host'}]
 if validate_indices(&query,language_name,'injections',[],mut captures,mut out.diagnostics) {
  if captures[0].index!=none && captures[1].index!=none {return error('both language and injection.language captures are present')}
  if captures[2].index!=none && captures[3].index!=none {return error('both content and injection.content captures are present')}
  language_index:=first_index(captures[0].index,captures[1].index)
  content_index:=first_index(captures[2].index,captures[3].index)
  mut patterns:=[]InjectionPatternConfig{}
  for index in 0..query.pattern_count() {mut language:=?string(none);mut combined:=false;for setting in query.property_settings(index) {match setting.key {'language','injection.language' {language=if value:=setting.value {?string(value.clone())} else {none}} 'combined','injection.combined' {combined=true} else {}}};patterns<<InjectionPatternConfig{language:language,combined:combined}}
  if content:=content_index {out.injection_config=InjectionConfig{query:query,content_capture_ix:content,language_capture_ix:language_index,host_capture_ix:captures[4].index,patterns:patterns}}
  else {out.diagnostics<<Diagnostic{severity:.error,message:'missing required capture in injections ${*language_name} TreeSitter query: content or injection.content'}}
 }
 return
}
fn has_override(values &map[u32]OverrideEntry,name &string) bool {for _,entry in values {if entry.name==*name {return true}};return false}
fn (mut out Grammar) configure_override_query(source &string,language_name &string,overrides &map[string]LanguageConfigOverride,mut brackets BracketPairConfig,servers &[]string) ! {
 query:=out.compile(source)!;mut entries:=map[u32]OverrideEntry{}
 for index,capture in query.capture_names() {
  if capture.starts_with('_') {continue}
  inclusive:=capture.ends_with('.inclusive');name:=if inclusive {capture[..capture.len-'.inclusive'.len]} else {capture.clone()}
  mut value:=if configured:=(*overrides)[name] {configured.clone()} else {LanguageConfigOverride{}}
  for server in value.opt_into_language_servers {
   if server !in *servers {
    message:='Server "${server}" has been opted-in by scope "${name}" but has not been marked as an opt-in server'
    out.diagnostics<<Diagnostic{severity:.debug_panic,message:message.clone()}
    $if !prod {panic(message)}
   }
  }
  mut disabled:=[]u16{}
  for bracket_index,scopes in brackets.disabled_scopes_by_bracket_ix {if name in scopes {disabled<<u16(bracket_index)}}
  value.disabled_bracket_ixs=disabled
  entries[u32(index)]=OverrideEntry{name:name,range_is_inclusive:inclusive,value:value}
 }
 for name,_ in overrides {if !has_override(&entries,&name) {return error('language "${*language_name}" has overrides in config not in query: "${name}"')}}
 for names in brackets.disabled_scopes_by_bracket_ix {for name in names {if !has_override(&entries,&name) {return error('language "${*language_name}" has overrides in config not in query: "${name}"')}}}
 brackets.disabled_scopes_by_bracket_ix.clear()
 out.override_config=OverrideConfig{query:query,values:entries};return
}
fn (mut out Grammar) configure_redaction_query(source &string,language_name &string) ! {
 query:=out.compile(source)!;mut captures:=[Capture{name:'redact',required:true}]
 if validate_indices(&query,language_name,'redactions',[],mut captures,mut out.diagnostics) {out.redactions_config=RedactionConfig{query:query,redaction_capture_ix:required(&captures,0)}}
 return
}
pub fn (grammar Grammar) with_highlights_query(source &string) !Grammar {
 mut result:=grammar
 result.configure_highlights_query(source)!
 return result
}

pub fn (grammar Grammar) with_runnable_query(source &string) !Grammar {
 mut result:=grammar
 result.configure_runnable_query(source)!
 return result
}

pub fn (grammar Grammar) with_outline_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_outline_query(source,language_name)!
 return result
}

pub fn (grammar Grammar) with_text_object_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_text_object_query(source,language_name)!
 return result
}

pub fn (grammar Grammar) with_debug_variables_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_debug_variables_query(source,language_name)!
 return result
}

pub fn (grammar Grammar) with_brackets_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_brackets_query(source,language_name)!
 return result
}

pub fn (grammar Grammar) with_indents_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_indents_query(source,language_name)!
 return result
}

pub fn (grammar Grammar) with_injection_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_injection_query(source,language_name)!
 return result
}

pub fn (grammar Grammar) with_override_query(source &string,language_name &string,overrides &map[string]LanguageConfigOverride,mut brackets BracketPairConfig,servers &[]string) !Grammar {
 mut result:=grammar
 result.configure_override_query(source,language_name,overrides,mut brackets,servers)!
 return result
}

pub fn (grammar Grammar) with_redaction_query(source &string,language_name &string) !Grammar {
 mut result:=grammar
 result.configure_redaction_query(source,language_name)!
 return result
}
pub fn (grammar Grammar) with_queries(queries LanguageQueries,mut config LanguageConfig) !Grammar {
 mut out:=grammar
 name:=config.name.clone()
 if source:=queries.highlights {out.configure_highlights_query(&source) or {return error('Error loading highlights query: '+err.msg())}}
 if source:=queries.brackets {out.configure_brackets_query(&source,&name) or {return error('Error loading brackets query: '+err.msg())}}
 if source:=queries.indents {out.configure_indents_query(&source,&name) or {return error('Error loading indents query: '+err.msg())}}
 if source:=queries.outline {out.configure_outline_query(&source,&name) or {return error('Error loading outline query: '+err.msg())}}
 if source:=queries.injections {out.configure_injection_query(&source,&name) or {return error('Error loading injection query: '+err.msg())}}
 if source:=queries.overrides {out.configure_override_query(&source,&name,&config.overrides,mut config.brackets,&config.scope_opt_in_language_servers) or {return error('Error loading override query: '+err.msg())}}
 if source:=queries.redactions {out.configure_redaction_query(&source,&name) or {return error('Error loading redaction query: '+err.msg())}}
 if source:=queries.runnables {out.configure_runnable_query(&source) or {return error('Error loading runnables query: '+err.msg())}}
 if source:=queries.text_objects {out.configure_text_object_query(&source,&name) or {return error('Error loading textobject query: '+err.msg())}}
 if source:=queries.debugger {out.configure_debug_variables_query(&source,&name) or {return error('Error loading debug variables query: '+err.msg())}}
 return out
}
