// Translation of crates/language_core/src/grammar.rs.
module languagegrammar

import sync.arc

#include "@VMODROOT/modules/language/languagegrammar/grammar_ids.h"
fn C.languagegrammar_next_id() u64
pub struct GrammarId {pub:value u64}
pub fn new_grammar_id() GrammarId {return GrammarId{value:C.languagegrammar_next_id()}}
pub fn default_grammar_id() GrammarId {return new_grammar_id()}
fn no_release(_ u64) {}
pub struct NativeLanguage implements Drop {pub:id u64 release fn (u64)=no_release}
fn (mut native NativeLanguage) drop() {native.release(native.id)}
pub struct Language implements Owned {owner arc.Arc[NativeLanguage]}
pub fn new_language(id u64,release fn (u64)) Language {return Language{owner:arc.new(NativeLanguage{id:id,release:release})}}
pub fn placeholder_language(id u64) Language {return new_language(id,no_release)}
pub fn (value &Language) clone() Language {return Language{owner:value.owner.clone()}}
pub fn (value &Language) id() u64 {return value.owner.get().id}
pub fn missing_language_resolver(_ &ResolverContext) !Language {return error('parseable language resolver adapter is not attached')}
pub struct ResolverContext {pub:id u64}
pub type ResolveFn = fn (context &ResolverContext) !Language
pub struct Resolver {context arc.Arc[ResolverContext] callback ResolveFn=missing_language_resolver}
pub fn (resolver &Resolver) clone() Resolver {return Resolver{context:resolver.context.clone(),callback:resolver.callback}}
pub struct ParseableLanguage {native ?Language resolver ?Resolver}
pub fn from_language(value Language) ParseableLanguage {return ParseableLanguage{native:value}}
pub fn from_resolver(context ResolverContext,resolve ResolveFn) ParseableLanguage {return ParseableLanguage{resolver:Resolver{context:arc.new(context),callback:resolve}}}
pub fn (value &ParseableLanguage) clone() ParseableLanguage {
 if native:=value.native {return ParseableLanguage{native:native.clone()}}
 if resolver:=value.resolver {return ParseableLanguage{resolver:resolver.clone()}}
 return ParseableLanguage{}
}
pub fn (value &ParseableLanguage) resolve() !Language {
 if native:=value.native {return native.clone()}
 if resolver:=value.resolver {return resolver.callback(resolver.context.get())}
 return error('parseable language has no native handle or resolver')
}
pub fn (value &ParseableLanguage) str() string {return 'ParseableLanguage { .. }'}
pub struct Property implements IClone {pub:key string value ?string}
pub struct QueryDefinition implements IClone {pub:capture_names []string properties [][]Property}
pub struct QueryResource implements Drop {pub:id u64 release fn (u64)=no_release}
fn (mut resource QueryResource) drop() {resource.release(resource.id)}
pub struct NativeQuery {resource QueryResource pub:definition QueryDefinition}
pub struct Query implements Owned {owner arc.Arc[NativeQuery]}
pub fn new_query(id u64,definition QueryDefinition,release fn (u64)) Query {return Query{owner:arc.new(NativeQuery{resource:QueryResource{id:id,release:release},definition:definition})}}
pub fn (query &Query) clone() Query {return Query{owner:query.owner.clone()}}
pub fn (query &'a Query) capture_names['a]() &'a []string {return &query.owner.get().definition.capture_names}
pub fn (query &Query) capture_index_for_name(name &string) ?u32 {for i,capture in query.capture_names() {if *capture==*name {return u32(i)}};return none}
pub fn (query &Query) pattern_count() int {return query.owner.get().definition.properties.len}
pub fn (query &'a Query) property_settings['a](index int) &'a []Property {return &query.owner.get().definition.properties[index]}
pub struct CompilerContext {pub:id u64 fixtures map[string]QueryDefinition}
pub type CompileFn = fn (context &CompilerContext, language &Language, source &string) !Query
pub struct Compiler {context arc.Arc[CompilerContext] compile_fn CompileFn=missing_query_compiler}
pub fn new_compiler(context CompilerContext,callback CompileFn) Compiler {return Compiler{context:arc.new(context),compile_fn:callback}}
pub fn (compiler &Compiler) clone() Compiler {return Compiler{context:compiler.context.clone(),compile_fn:compiler.compile_fn}}
pub fn (compiler &Compiler) compile(language &Language,source &string) !Query {return compiler.compile_fn(compiler.context.get(),language,source)}
pub fn missing_query_compiler(_ &CompilerContext,_ &Language,_ &string) !Query {return error('tree-sitter Query compiler adapter is not attached')}
pub fn fixture_query_compiler(context &CompilerContext,_ &Language,source &string) !Query {
 if definition:=context.fixtures[*source] {return new_query(0,definition.clone(),no_release)}
 return error('no compiled query fixture for source ${*source}')
}
pub fn missing_compiler() Compiler {return new_compiler(CompilerContext{},missing_query_compiler)}
pub enum DebuggerTextObject {variable scope}
pub fn debugger_text_object_from_capture_name(name &string) ?DebuggerTextObject {return match *name {'debug-variable' {.variable} 'debug-scope' {.scope} else {return none}}}
pub enum TextObject {inside_function around_function inside_class around_class inside_comment around_comment}
pub fn text_object_from_capture_name(name &string) ?TextObject {return match *name {'function.inside' {.inside_function} 'function.around' {.around_function} 'class.inside' {.inside_class} 'class.around' {.around_class} 'comment.inside' {.inside_comment} 'comment.around' {.around_comment} else {return none}}}
pub fn (object TextObject) around() ?TextObject {return match object {.inside_function {.around_function} .inside_class {.around_class} .inside_comment {.around_comment} else {return none}}}
pub struct HighlightsConfig {pub:query Query identifier_capture_indices []u32 text_highlight_cache map[string]u32}
pub struct IndentConfig {pub:query Query indent_capture_ix u32 start_capture_ix ?u32 end_capture_ix ?u32 outdent_capture_ix ?u32 suffixed_start_captures map[u32]string}
pub struct OutlineConfig {pub:query Query item_capture_ix u32 name_capture_ix u32 context_capture_ix ?u32 extra_context_capture_ix ?u32 open_capture_ix ?u32 close_capture_ix ?u32 annotation_capture_ix ?u32}
pub struct CapturedTextObject {pub:index u32 object TextObject}
pub struct TextObjectConfig {pub:query Query text_objects_by_capture_ix []CapturedTextObject}
pub struct InjectionPatternConfig implements IClone {pub:language ?string combined bool}
pub struct InjectionConfig {pub:query Query content_capture_ix u32 language_capture_ix ?u32 host_capture_ix ?u32 patterns []InjectionPatternConfig}
pub struct RedactionConfig {pub:query Query redaction_capture_ix u32}
pub enum RunnableKind {run run_item named}
pub struct RunnableCapture {pub:kind RunnableKind name string}
pub struct RunnableConfig {pub:query Query extra_captures []RunnableCapture supports_grouped_runnables bool}
pub struct LanguageConfigOverride implements IClone {pub:opt_into_language_servers []string settings map[string]string pub mut:disabled_bracket_ixs []u16}
pub struct OverrideEntry {pub:name string range_is_inclusive bool value LanguageConfigOverride}
pub struct OverrideConfig {pub:query Query values map[u32]OverrideEntry}
pub struct BracketsPatternConfig {pub:newline_only bool rainbow_exclude bool}
pub struct BracketsConfig {pub:query Query open_capture_ix u32 close_capture_ix u32 patterns []BracketsPatternConfig}
pub struct CapturedDebuggerObject {pub:index u32 object DebuggerTextObject}
pub struct DebugVariablesConfig {pub:query Query objects_by_capture_ix []CapturedDebuggerObject}
pub struct BracketPairConfig {pub mut:disabled_scopes_by_bracket_ix [][]string}
pub struct LanguageConfig {pub:name string overrides map[string]LanguageConfigOverride scope_opt_in_language_servers []string pub mut:brackets BracketPairConfig}
pub struct LanguageQueries {pub:highlights ?string brackets ?string indents ?string outline ?string injections ?string overrides ?string redactions ?string runnables ?string text_objects ?string debugger ?string}
pub struct HighlightMap implements IClone {pub:identity u64 entries map[u32]u32}
pub fn (values &HighlightMap) same(other &HighlightMap) bool {return values.identity==other.identity && values.entries==other.entries}
struct HighlightCell {mut:value shared HighlightMap}
pub enum Severity {warning error debug_panic}
pub struct Diagnostic {pub:severity Severity message string}
pub struct Capture {pub:name string required bool pub mut:index ?u32}
pub struct Grammar {
 identifier GrammarId
 language ParseableLanguage
 compiler Compiler
 highlights arc.Arc[HighlightCell]
mut:
 debug_configs []DebugVariablesConfig
pub mut:
 error_query ?Query
 highlights_config ?HighlightsConfig
 brackets_config ?BracketsConfig
 redactions_config ?RedactionConfig
 runnable_config ?RunnableConfig
 indents_config ?IndentConfig
 outline_config ?OutlineConfig
 text_object_config ?TextObjectConfig
 injection_config ?InjectionConfig
 override_config ?OverrideConfig
 diagnostics []Diagnostic
}
pub fn new(language ParseableLanguage,compiler Compiler) Grammar {
 mut error_query:=?Query(none)
 if resolved:=language.resolve() {source:='(ERROR) @error';if compiled:=compiler.compile(&resolved,&source) {error_query=compiled}}
 return Grammar{identifier:new_grammar_id(),language:language,compiler:compiler,highlights:arc.new(HighlightCell{}),error_query:error_query}
}
pub fn (grammar &Grammar) parseable_language() !Language {return grammar.language.resolve()}
pub fn (grammar &Grammar) id() GrammarId {return grammar.identifier}
pub fn (grammar &Grammar) highlight_map() HighlightMap {cell:=grammar.highlights.get();rlock cell.value {return cell.value.clone()}}
pub fn (grammar &Grammar) set_highlight_map(value HighlightMap) {cell:=grammar.highlights.get();lock cell.value {cell.value=value}}
pub fn (grammar &Grammar) highlight_map_matches(value &HighlightMap) bool {cell:=grammar.highlights.get();rlock cell.value {return cell.value.same(value)}}
pub fn (grammar &Grammar) highlight_id_for_name(name &string) ?u32 {
 if config:=grammar.highlights_config {index:=config.query.capture_index_for_name(name) or {return none};cell:=grammar.highlights.get();rlock cell.value {if id:=cell.value.entries[index] {return id}}}
 return none
}
pub fn (grammar &'a Grammar) debug_variables_config['a]() ?&'a DebugVariablesConfig {if grammar.debug_configs.len==0 {return none};return &grammar.debug_configs[0]}
fn (grammar &Grammar) compile(source &string) !Query {language:=grammar.parseable_language()!;return grammar.compiler.compile(&language,source)}
