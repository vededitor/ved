// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct PointUtf16 implements Copy {
pub:
	row    u32
	column u32
}

pub struct LspPosition implements Copy {
pub:
	line      u32
	character u32
}

pub struct PointRange implements Copy {
pub:
	start PointUtf16
	end   PointUtf16
}

pub struct LspRange implements Copy {
pub:
	start LspPosition
	end   LspPosition
}

pub struct UnclippedPoint implements Copy {
pub:
	point PointUtf16
}

pub struct UnclippedRange implements Copy {
pub:
	start UnclippedPoint
	end   UnclippedPoint
}

pub enum SoftWrap {
	none
	prefer_line
	editor_width
	bounded
}

pub enum SettingsSoftWrap {
	none
	prefer_line
	editor_width
	bounded
}

pub enum SymbolKind {
	file
	module_kind
	namespace
	package
	class
	method
	property
	field
	constructor
	enum_kind
	interface_kind
	function
	variable
	constant
	string_kind
	number
	boolean
	array
	object
	key
	null_kind
	enum_member
	struct_kind
	event
	operator
	type_parameter
}

pub struct LanguageName implements Owned, IClone {
pub:
	text string
}

pub fn (value &LanguageName) lsp_id() string {
	return if value.text == 'Plain Text' { 'plaintext' } else { value.text.to_lower() }
}

pub fn (value &LanguageName) snippet_scope_id() string {
	return value.lsp_id().replace('/', '').replace('\\', '')
}

pub struct LanguageServerName implements Owned, IClone {
pub:
	text string
}

pub struct ManifestName implements Owned, IClone {
pub:
	text string
}

pub struct LanguageId implements Copy {
pub:
	value u64
}

pub struct ContextProvider implements Owned {
pub:
	native NativeResource
}

pub struct ToolchainLister implements Owned {
pub:
	native NativeResource
}

pub struct NativeLanguage implements Owned {
pub:
	native NativeResource
}

pub struct BlockCommentConfig implements Owned, IClone {
pub:
	start  string
	end    string
	prefix string
}

pub struct OrderedListConfig implements Owned, IClone {
pub:
	pattern string
	start   u32
}

pub struct TaskListConfig implements Owned, IClone {
pub:
	pattern   string
	unchecked string
}

pub struct RegexPattern implements Owned, IClone {
pub:
	source string
}

pub struct BracketPair implements Owned, IClone {
pub:
	start    string
	end      string
	close    bool
	surround bool
	newline  bool
}

pub struct BracketsConfig implements Owned, IClone {
pub mut:
	pairs                         []BracketPair
	disabled_scopes_by_bracket_ix map[int][]string
}

pub struct LanguageMatcher implements Owned, IClone {
pub:
	path_suffixes    []string
	modeline_aliases []string
}

pub enum OverrideMode {
	inherit
	disabled
	value
}

pub struct ConfigOverride[T] implements Owned, IClone {
pub:
	mode  OverrideMode
	value T
}

pub fn (value &'a ConfigOverride[T]) as_option['a, T](fallback ?&'a T) ?&'a T {
	return match value.mode {
		.inherit { fallback }
		.disabled { none }
		.value { &value.value }
	}
}

pub struct LanguageConfigOverride implements Owned, IClone {
pub:
	line_comments               ConfigOverride[[]string]
	block_comment               ConfigOverride[BlockCommentConfig]
	word_characters             ConfigOverride[[]rune]
	completion_query_characters ConfigOverride[[]rune]
	linked_edit_characters      ConfigOverride[[]rune]
	prefer_label_for_snippet    ?bool
	disabled_bracket_ixs        []u32
	opt_into_language_servers   []string
}

pub struct OverrideEntry implements Owned, IClone {
pub:
	name  string
	value LanguageConfigOverride
}

pub struct OverrideConfig implements Owned, IClone {
pub:
	values map[u32]OverrideEntry
}

pub struct LanguageConfig implements Owned, IClone {
pub mut:
	name                          LanguageName
	native_payload                string
	soft_wrap                     ?SoftWrap
	autoclose_before              string
	matcher                       LanguageMatcher
	brackets                      BracketsConfig
	code_fence_block_name         ?string
	kernel_language_names         []string
	prettier_parser_name          OptionalValue[string]
	collapsed_placeholder         string
	line_comments                 []string
	block_comment                 OptionalValue[BlockCommentConfig]
	documentation_comment         OptionalValue[BlockCommentConfig]
	unordered_list                []string
	ordered_list                  []OrderedListConfig
	task_list                     OptionalValue[TaskListConfig]
	rewrap_prefixes               []RegexPattern
	word_characters               []rune
	completion_query_characters   []rune
	linked_edit_characters        []rune
	scope_opt_in_language_servers []string
	overrides                     map[string]LanguageConfigOverride
}

pub struct LanguageQueries implements Owned, IClone {
pub:
	files map[string]string
}

pub struct Query implements Owned {
pub:
	native        NativeResource
	capture_names []string
}

pub struct Tree implements Owned {
pub:
	native NativeResource
}

pub struct HighlightMap implements Owned, IClone {
pub:
	ids        map[u32]u32
	generation u64
}

pub struct HighlightRun implements Copy {
pub:
	range ByteRange
	id    u32
}

pub struct HighlightSourceEntry implements Owned, IClone {
pub:
	grammar SharedGrammar
	map     HighlightMap
}

pub struct ResolvedHighlights implements Owned, IClone, Drop {
pub mut:
	sources []HighlightSourceEntry
	runs    []HighlightRun
}

@[markused]
pub fn (mut highlights ResolvedHighlights) drop() {
	highlights.sources = []HighlightSourceEntry{}
	highlights.runs = []HighlightRun{}
}

// This source computes one grammar per entry. The cache stores no strong
// grammar owner; lookup reattaches the caller's existing owner after checking
// the highlight-map generation. This is the single-grammar equivalent of the
// upstream cache's Weak sources and prevents a grammar/cache ownership cycle.
pub struct HighlightCacheEntry implements Owned, IClone {
pub:
	text       string
	map        HighlightMap
	runs       []HighlightRun
	has_source bool
	cost       int
mut:
	stamp u64
}

pub struct TextHighlightCache implements Owned {
mut:
	entries []HighlightCacheEntry
	cost    int
	stamp   u64
}

pub struct HighlightConfig implements Owned, Drop {
pub:
	query Shared[Query]
	cache SharedCell[TextHighlightCache]
}

@[markused]
pub fn (mut value HighlightConfig) drop() {
	value.query.drop()
	value.cache.drop()
}

pub fn highlight_config(query Query) HighlightConfig {
	return HighlightConfig{ query: shared(query), cache: shared_cell(TextHighlightCache{}) }
}

pub struct Grammar implements Owned, Drop {
pub mut:
	ts_language       Shared[NativeLanguage]
	additional_native []NativeResource
	native_payload    string
	highlights        []HighlightConfig
	overrides         []OverrideConfig
	highlight_map     SharedCell[HighlightMap]
}

@[markused]
pub fn (mut value Grammar) drop() {
	value.ts_language.drop()
	value.additional_native = []NativeResource{}
	value.native_payload = ''
	value.highlights = []HighlightConfig{}
	value.overrides = []OverrideConfig{}
	value.highlight_map.drop()
}

pub fn grammar(language NativeLanguage) Grammar {
	return Grammar{ ts_language: shared(language), highlight_map: shared_cell(HighlightMap{}) }
}

// Grammar mutation consumes its only strong owner. This wrapper deliberately
// exposes no Weak handle: after strong_count==1, no concurrent owner can clone
// or upgrade the allocation while its one value is extracted.
pub struct SharedGrammar implements Owned, IClone, Drop {
	value Shared[Grammar]
}

pub fn share_grammar(value Grammar) SharedGrammar { return SharedGrammar{ value: shared(value) } }

pub fn (value &SharedGrammar) clone() SharedGrammar {
	return SharedGrammar{ value: value.value.clone() }
}

pub fn (value &'a SharedGrammar) get['a]() &'a Grammar { return value.value.get() }

pub fn (value &SharedGrammar) strong_count() u64 { return value.value.strong_count() }

@[markused]
pub fn (mut value SharedGrammar) drop() { value.value.drop() }

fn (value SharedGrammar) take() !Grammar {
	mut owner := value
	defer { owner.drop() }
	if owner.value.strong_count() != 1 { return error('cannot mutate grammar') }
	mut inner := unsafe { owner.value.core.get() }
	return inner.values.pop()
}

pub struct SyntaxTheme implements Owned, IClone {
pub:
	highlights map[string]u32
}

pub fn (theme &SyntaxTheme) highlight_id(name &string) ?u32 {
	if *name !in theme.highlights { return none }
	return theme.highlights[*name]
}

pub struct CodeLabel implements Owned, IClone {
pub:
	text         string
	runs         []HighlightRun
	filter_range ByteRange
}

pub struct CompletionLabelDetails implements Owned, IClone {
pub:
	description ?string
	payload     string
}

pub struct CompletionItem implements Owned, IClone {
pub:
	label         string
	kind          ?u32
	detail        ?string
	label_details ?CompletionLabelDetails
	filter_text   ?string
	payload       string
}

pub struct Symbol implements Owned, IClone {
pub:
	name    string
	kind    SymbolKind
	payload string
}

pub struct Language implements Owned, Drop {
pub:
	identity LanguageId
mut:
	configuration     LanguageConfig
	grammars          []SharedGrammar
	context_providers []Shared[ContextProvider]
	toolchains        []Shared[ToolchainLister]
	manifest_name     OptionalValue[ManifestName]
}

@[markused]
pub fn (mut value Language) drop() {
	value.grammars = []SharedGrammar{}
	value.context_providers = []Shared[ContextProvider]{}
	value.toolchains = []Shared[ToolchainLister]{}
	value.manifest_name.drop()
	value.configuration = LanguageConfig{}
}

pub struct LanguageScope implements Owned, IClone, Drop {
pub:
	language    Shared[Language]
	override_id ?u32
}

@[markused]
pub fn (mut scope LanguageScope) drop() { scope.language.drop() }

pub struct ScopedBracket['a] {
pub:
	bracket &'a BracketPair
	enabled bool
}
