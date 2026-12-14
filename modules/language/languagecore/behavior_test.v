// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

__global native_created [16]int
__global native_released [16]int
__global parser_resets int
__global parser_ranges int
__global parser_calls int
__global parser_cancelled bool
__global parser_fail bool
__global parser_no_tree bool
__global query_calls []string
__global query_captures []CaptureRange

fn release_native_handle(pointer voidptr) {
	kind := unsafe { *(&int(pointer)) }
	native_released[kind]++
	unsafe { free(pointer) }
}

fn native_handle(kind int) NativeResource {
	pointer := unsafe { malloc(8) }
	unsafe { *(&int(pointer)) = kind }
	native_created[kind]++
	return native_resource(pointer, release_native_handle)
}

fn reset_native() {
	native_created = [16]int{}
	native_released = [16]int{}
	parser_resets = 0
	parser_ranges = 0
	parser_calls = 0
	parser_cancelled = false
	parser_fail = false
	parser_no_tree = false
	query_calls = []string{}
	query_captures = []CaptureRange{}
}

struct TestNativeError implements IError, Owned, Drop {
mut:
	native  NativeResource
	message string
}

fn (value &TestNativeError) msg() string { return value.message.clone() }

fn (_ &TestNativeError) code() int { return 91 }

@[markused]
fn (mut value TestNativeError) drop() {
	value.native.drop()
	value.message = ''
}

fn native_error(message string) IError {
	return TestNativeError{ native: native_handle(10), message: message }
}

struct TestBindings {}

fn (_ &TestBindings) new_grammar(language NativeLanguage) Grammar { return grammar(language) }

fn (_ &TestBindings) with_queries(value Grammar, _ LanguageQueries, mut config LanguageConfig) !Grammar {
	query_calls << 'queries'
	config.collapsed_placeholder = '...'
	return value
}

fn (_ &TestBindings) with_override_query(value Grammar, source &string, _ &LanguageName, _ &map[string]LanguageConfigOverride, mut brackets BracketsConfig, _ &[]string) !Grammar {
	query_calls << 'override'
	brackets.pairs << BracketPair{ start: '<', end: '>', close: true }
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_highlights_query(value Grammar, source &string) !Grammar {
	query_calls << 'highlights'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_runnable_query(value Grammar, source &string) !Grammar {
	query_calls << 'runnable'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_outline_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'outline'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_text_object_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'text_object'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_debug_variables_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'debug_variables'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_brackets_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'brackets'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_indents_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'indents'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_injection_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'injection'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) with_redaction_query(value Grammar, source &string, name &LanguageName) !Grammar {
	query_calls << 'redaction'
	assert name.text == 'Rust'
	if *source == 'error' {
		release_owned(value)
		return native_error('query failed')
	}
	return value
}

fn (_ &TestBindings) new_wasm_engine() !WasmEngine { return WasmEngine{ native: native_handle(3) } }

fn (_ &TestBindings) new_wasm_store(_ &WasmEngine) !NativeResource { return native_handle(4) }

fn (_ &TestBindings) new_parser() Parser { return Parser{ native: native_handle(5) } }

fn (_ &TestBindings) set_wasm_store(mut parser Parser, store NativeResource) ! {
	parser.wasm_stores << store
}

fn (_ &TestBindings) reset(mut _ Parser) {
	parser_resets++
	parser_cancelled = false
}

fn (_ &TestBindings) set_included_ranges(mut _ Parser, ranges &[]ByteRange) ! {
	assert ranges.len == 0
	parser_ranges++
}

fn (_ &TestBindings) set_language(mut _ Parser, language &NativeLanguage) ! {
	assert !isnil(language.native.address())
}

fn (_ &TestBindings) parse(mut _ Parser, text &TextProvider, _ ?&Tree) !OptionalValue[Tree] {
	assert !parser_cancelled
	parser_calls++
	if parser_fail {
		parser_cancelled = true
		return native_error('cancelled parse')
	}
	if parser_no_tree { return OptionalValue[Tree]{} }
	bytes := text.bytes_at(0)
	assert bytes.len >= 0
	release_owned(bytes)
	return some_value(Tree{ native: native_handle(8) })
}

fn (_ &TestBindings) new_query_cursor() QueryCursor {
	return QueryCursor{ native: native_handle(9) }
}

fn (_ &TestBindings) set_byte_range(mut _ QueryCursor, range ByteRange) {
	assert range.start == 0
}

fn (_ &TestBindings) captures(mut _ QueryCursor, _ &Query, tree &Tree, _ &TextProvider) []CaptureRange {
	assert !isnil(tree.native.address())
	return query_captures.clone()
}

struct TestSyntax {}

fn (_ &TestSyntax) flatten_capture_regions(range ByteRange, captures &[]CaptureRange) []HighlightRegion {
	mut bounds := [range.start, range.end]
	for capture in captures {
		bounds << capture.range.start
		bounds << capture.range.end
	}
	bounds.sort()
	mut result := []HighlightRegion{}
	for i in 0 .. bounds.len - 1 {
		if bounds[i] == bounds[i + 1] { continue }
		mut stack := []HighlightCaptureRef{}
		for capture in captures {
			if capture.range.start <= bounds[i] && capture.range.end >= bounds[i + 1] {
				stack << capture.reference
			}
		}
		result << HighlightRegion{ range: ByteRange{ start: bounds[i], end: bounds[i + 1] }, stack: stack }
	}
	release_owned(bounds)
	return result
}

fn sample_language() Language {
	return new_language(LanguageConfig{ name: LanguageName{ text: 'Rust' }, matcher: LanguageMatcher{ path_suffixes: ['rs'] }, autoclose_before: ')' }, NativeLanguage{ native: native_handle(6) }, &TestBindings{})
}

fn highlighted_language() Shared[Language] {
	mut value := sample_language()
	mut original := value.grammars.pop().take() or { panic(err) }
	original.highlights = [highlight_config(Query{ native: native_handle(7), capture_names: [
		'type',
		'function',
		'unknown',
		'property',
	] })]
	value.grammars << share_grammar(original)
	value.set_theme(&SyntaxTheme{ highlights: {
		'type':     u32(7)
		'function': u32(9)
	} })
	return shared(value)
}

fn test_plain_text_settings_names_kernel_aliases_and_all_symbol_kinds() {
	mut plain := plain_text()
	defer { plain.drop() }
	assert plain.get().name().text == 'Plain Text'
	assert plain.get().lsp_id() == 'plaintext'
	assert plain.get().configuration.soft_wrap == ?SoftWrap(.editor_width)
	assert plain.get().configuration.brackets.pairs.len == 5
	for pair in plain.get().configuration.brackets.pairs {
		assert pair.close && pair.surround && !pair.newline
	}
	mut value := text_language(LanguageConfig{ name: LanguageName{ text: 'PL/X' }, code_fence_block_name: 'plx', kernel_language_names: ['Legacy'] })
	defer { value.drop() }
	kernel_names := ['PLX', 'pl/x', 'LEGACY', 'python']
	assert value.matches_kernel_language(&kernel_names[0])
	assert value.matches_kernel_language(&kernel_names[1])
	assert value.matches_kernel_language(&kernel_names[2])
	assert !value.matches_kernel_language(&kernel_names[3])
	assert value.snippet_scope_id() == 'plx'
	assert LanguageName{ text: 'Shell Script' }.lsp_id() == 'shell script'
	for index in 1 .. 27 {
		assert symbol_kind_to_lsp(lsp_to_symbol_kind(u32(index))) == u32(index)
	}
	assert lsp_to_symbol_kind(0) == .null_kind
	assert lsp_to_symbol_kind(100) == .null_kind
	assert to_settings_soft_wrap(.bounded) == .bounded
	assert to_settings_soft_wrap(.none) == .none
	assert to_settings_soft_wrap(.prefer_line) == .prefer_line
	assert to_settings_soft_wrap(.editor_width) == .editor_width
}

fn test_consuming_grammar_builders_cover_every_native_operation() {
	reset_native()
	api := TestBindings{}
	source := 'query'
	value := sample_language()
	v1 := value.with_highlights_query(&source, &api) or { panic(err) }
	v2 := v1.with_runnable_query(&source, &api) or { panic(err) }
	v3 := v2.with_outline_query(&source, &api) or { panic(err) }
	v4 := v3.with_text_object_query(&source, &api) or { panic(err) }
	v5 := v4.with_debug_variables_query(&source, &api) or { panic(err) }
	v6 := v5.with_brackets_query(&source, &api) or { panic(err) }
	v7 := v6.with_indents_query(&source, &api) or { panic(err) }
	v8 := v7.with_injection_query(&source, &api) or { panic(err) }
	v9 := v8.with_redaction_query(&source, &api) or { panic(err) }
	v10 := v9.with_override_query(&source, &api) or { panic(err) }
	mut final := v10.with_queries(LanguageQueries{}, &api) or { panic(err) }
	assert query_calls == ['highlights', 'runnable', 'outline', 'text_object', 'debug_variables',
		'brackets', 'indents', 'injection', 'redaction', 'override', 'queries']
	assert final.configuration.brackets.pairs.last().start == '<'
	assert final.configuration.collapsed_placeholder == '...'
	final.drop()
	assert native_released[6] == 1
}

fn test_shared_grammar_rejects_mutation_and_releases_consumed_language_on_error() {
	reset_native()
	value := sample_language().with_context_provider(shared(ContextProvider{ native: native_handle(12) }))
	query := 'query'
	mut retained := value.grammar() or { panic('missing grammar') }.clone()
	value.with_highlights_query(&query, &TestBindings{}) or {
		assert err.msg() == 'cannot mutate grammar'
		release_owned[IError](err)
		assert native_released[12] == 1
		assert native_released[6] == 0
		retained.drop()
		assert native_released[6] == 1
		return
	}
	assert false
}

fn test_native_builder_error_drops_native_grammar_and_error_payload_once() {
	reset_native()
	invalid_query := 'error'
	sample_language().with_highlights_query(&invalid_query, &TestBindings{}) or {
		assert err.msg() == 'query failed'
		assert native_released[6] == 1
		release_owned[IError](err)
		assert native_released[10] == 1
		return
	}
	assert false
}

fn test_scope_overrides_inheritance_disable_markers_and_bracket_order() {
	reset_native()
	mut value := sample_language()
	value.configuration.line_comments = ['// ']
	value.configuration.block_comment = some_value(BlockCommentConfig{ start: '/*', end: '*/' })
	value.configuration.word_characters = [`$`]
	value.configuration.linked_edit_characters = [`-`]
	value.configuration.completion_query_characters = [`@`]
	value.configuration.scope_opt_in_language_servers = ['slow', 'special']
	value.configuration.brackets.pairs = [BracketPair{ start: '(', end: ')' },
		BracketPair{ start: '[', end: ']' }, BracketPair{ start: '{', end: '}' }]
	mut grammar := value.grammars.pop().take() or { panic(err) }
	grammar.overrides = [OverrideConfig{
		values: {
			u32(4): OverrideEntry{
				name:  'string'
				value: LanguageConfigOverride{
					line_comments:             ConfigOverride[[]string]{ mode: .disabled }
					block_comment:             ConfigOverride[BlockCommentConfig]{ mode: .value, value: BlockCommentConfig{ start: '<!--', end: '-->' } }
					word_characters:           ConfigOverride[[]rune]{ mode: .disabled }
					prefer_label_for_snippet:  true
					disabled_bracket_ixs:      [u32(1)]
					opt_into_language_servers: ['special']
				}
			}
		}
	}]
	value.grammars << share_grammar(grammar)
	mut owner := shared(value)
	mut base := default_scope(&owner)
	mut scope := LanguageScope{ language: owner.clone(), override_id: 4 }
	assert *base.line_comment_prefixes() == ['// ']
	assert scope.line_comment_prefixes().len == 0
	assert (scope.block_comment() or { panic('missing') }).start == '<!--'
	assert scope.word_characters() == none
	assert *(scope.linked_edit_characters() or { panic('missing') }) == [`-`]
	assert *(scope.completion_query_characters() or { panic('missing') }) == [`@`]
	assert scope.prefers_label_for_snippet_in_completion()
	assert !base.prefers_label_for_snippet_in_completion()
	assert *(scope.override_name() or { panic('missing') }) == 'string'
	brackets := scope.brackets()
	assert brackets.len == 3 && brackets[0].enabled && !brackets[1].enabled && brackets[2].enabled
	assert brackets[1].bracket.start == '['
	assert scope.language_allowed(&LanguageServerName{ text: 'special' })
	assert !base.language_allowed(&LanguageServerName{ text: 'special' })
	assert !scope.language_allowed(&LanguageServerName{ text: 'slow' })
	assert scope.language_allowed(&LanguageServerName{ text: 'normal' })
	assert scope.should_autoclose_before(rune(0x2003))
	assert scope.should_autoclose_before(`)`)
	assert !scope.should_autoclose_before(`x`)
	release_owned(brackets)
	scope.drop()
	base.drop()
	owner.drop()
	assert native_released[6] == 1
}

fn test_parser_pool_resets_after_native_cancel_and_releases_last_pool_owner() {
	reset_native()
	mut language := sample_language()
	mut pool := parser_pool(TestBindings{})
	mut retained := pool.clone()
	text := 'one two'
	source := StringSource{ value: &text }
	parser_fail = true
	source.parse(language.grammars[0].get(), &pool) or {
		assert err.msg() == 'cancelled parse'
		release_owned[IError](err)
	}
	assert parser_cancelled
	parser_fail = false
	mut tree := source.parse(language.grammars[0].get(), &pool) or { panic(err) }
	assert parser_calls == 2 && parser_resets == 2 && parser_ranges == 2
	assert native_created[5] == 1 && native_created[4] == 1
	release_owned(tree)
	pool.drop()
	assert native_released[5] == 0
	retained.drop()
	assert native_released[3] == 1 && native_released[4] == 1 && native_released[5] == 1
	assert native_released[10] == 1 && native_released[8] == 1
	language.drop()
}

fn test_rope_provider_seeks_chunks_and_owned_old_tree_is_released_on_parse_error() {
	reset_native()
	rope := Rope{ chunks: ['ab', 'cde', 'f'] }
	source := RopeSource{ value: &rope }
	assert source.source_len() == 6
	assert source.text_provider().bytes_at(2) == 'cde'.bytes()
	assert source.text_provider().bytes_at(4) == 'e'.bytes()
	assert source.text_provider().bytes_at(6).len == 0
	assert highlight_source_len(&source) == 6
	assert highlight_source_chunks(&source) == ['ab', 'cde', 'f']
	assert highlight_source_text_provider(&source).bytes_at(5) == 'f'.bytes()
	mut language := sample_language()
	mut pool := parser_pool(TestBindings{})
	parser_no_tree = true
	parse_text(language.grammars[0].get(), &rope, some_value(Tree{ native: native_handle(8) }), &pool) or {
		assert err.msg() == 'tree-sitter returned no tree'
		release_owned[IError](err)
	}
	assert native_released[8] == 1
	pool.drop()
	language.drop()
}

fn test_highlight_cache_chunk_equivalence_theme_invalidation_clipping_and_native_lifetimes() {
	reset_native()
	mut language := highlighted_language()
	mut pool := parser_pool(TestBindings{})
	query_captures = [
		CaptureRange{ range: ByteRange{ end: 8 }, reference: HighlightCaptureRef{ capture_id: 0 } },
		CaptureRange{ range: ByteRange{ start: 2, end: 4 }, reference: HighlightCaptureRef{ capture_id: 1 } },
		CaptureRange{ range: ByteRange{ start: 4, end: 6 }, reference: HighlightCaptureRef{ capture_id: 2 } },
	]
	text := 'abcdefgh'
	source := StringSource{ value: &text }
	mut first := highlight_text_resolved(&language, &source, ByteRange{ end: 8 }, &pool, &TestSyntax{})
	assert first.runs == [HighlightRun{ range: ByteRange{ end: 2 }, id: 7 },
		HighlightRun{ range: ByteRange{ start: 2, end: 4 }, id: 9 },
		HighlightRun{ range: ByteRange{ start: 4, end: 8 }, id: 7 }]
	assert native_released[8] == 1 && native_released[9] == 1
	rope := Rope{ chunks: ['abc', 'defgh'] }
	other := RopeSource{ value: &rope }
	mut cropped := highlight_text_resolved(&language, &other, ByteRange{ start: 1, end: 5 }, &pool, &TestSyntax{})
	assert parser_calls == 1
	assert cropped.runs == [HighlightRun{ range: ByteRange{ end: 1 }, id: 7 },
		HighlightRun{ range: ByteRange{ start: 1, end: 3 }, id: 9 },
		HighlightRun{ range: ByteRange{ start: 3, end: 4 }, id: 7 }]
	language.get().set_theme(&SyntaxTheme{ highlights: {
		'type':     u32(7)
		'function': u32(9)
	} })
	mut changed := highlight_text_resolved(&language, &source, ByteRange{ end: 8 }, &pool, &TestSyntax{})
	assert parser_calls == 2
	changed.drop()
	cropped.drop()
	first.drop()
	language.drop()
	assert native_released[6] == 1 && native_released[7] == 1
	pool.drop()
	assert native_released[3] == 1 && native_released[4] == 1 && native_released[5] == 1
}

fn test_highlighting_oversized_input_bypasses_cache_and_empty_grammar_is_empty() {
	reset_native()
	mut language := highlighted_language()
	mut pool := parser_pool(TestBindings{})
	text := 'x'.repeat(max_text_highlight_entry_bytes + 1)
	source := StringSource{ value: &text }
	mut first := highlight_text_resolved(&language, &source, ByteRange{ end: text.len }, &pool, &TestSyntax{})
	mut second := highlight_text_resolved(&language, &source, ByteRange{ end: text.len }, &pool, &TestSyntax{})
	assert parser_calls == 2
	first.drop()
	second.drop()
	language.drop()
	pool.drop()
	mut plain := shared(text_language(LanguageConfig{}))
	mut unused_pool := parser_pool(TestBindings{})
	mut empty := highlight_text_resolved(&plain, &source, ByteRange{ end: text.len }, &unused_pool, &TestSyntax{})
	assert empty.runs.len == 0 && empty.sources.len == 0
	empty.drop()
	plain.drop()
	unused_pool.drop()
}

fn test_completion_fallback_priority_highlights_and_filter_range() {
	reset_native()
	mut language := highlighted_language()
	labels := DefaultCodeLabel{}
	first := labels.fallback_for_completion(&CompletionItem{ label: 'abc', kind: 13, detail: 'abc', label_details: CompletionLabelDetails{ description: 'desc' }, filter_text: 'desc' }, language.get())
	assert first.text == 'abc desc' && first.filter_range == ByteRange{ start: 4, end: 8 }
	assert first.runs == [HighlightRun{ range: ByteRange{ end: 3 }, id: 7 }]
	second := code_label_fallback(&labels, &CompletionItem{ label: 'call', kind: 2, detail: 'detail', label_details: CompletionLabelDetails{ description: 'ignored' }, filter_text: 'missing' }, language.get())
	assert second.text == 'call detail' && second.filter_range == ByteRange{ end: 4 }
	assert second.runs[0].id == 9
	third := labels.fallback_for_completion(&CompletionItem{ label: 'keyword', kind: 14 }, none)
	assert third.runs.len == 0
	release_owned(first)
	release_owned(second)
	release_owned(third)
	language.drop()
}

fn test_utf16_point_ranges_preserve_unclipped_values_and_repair_inversion() {
	point := PointUtf16{ row: 7, column: 900 }
	assert point_from_lsp(point_to_lsp(point)).point == point
	valid := range_to_lsp(PointRange{ start: point, end: PointUtf16{ row: 8, column: 0 } }) or { panic(err) }
	assert valid.start.character == 900
	back := range_from_lsp(LspRange{ start: LspPosition{ line: 9, character: 6 }, end: LspPosition{ line: 1, character: 500 } })
	assert back.start.point.row == 1 && back.start.point.column == 500 && back.end.point.row == 9
	range_to_lsp(PointRange{ start: PointUtf16{ row: 2 }, end: PointUtf16{ row: 1 } }) or {
		assert err.msg().starts_with('Inverted range provided to an LSP request:')
		release_owned[IError](err)
		return
	}
	assert false
}

struct AdapterState implements Owned, IClone {
mut:
	calls         []string
	user_path     ?string
	installed     bool
	fail_version  bool
	fail_download bool
	cached_paths  []string
	cached_calls  int
}

struct TestAdapter implements Owned, Drop {
	AdapterDefaults
mut:
	state  SharedCell[AdapterState]
	native NativeResource
}

@[markused]
fn (mut adapter TestAdapter) drop() {
	adapter.state.drop()
	adapter.native.drop()
}

fn adapter_for(state &SharedCell[AdapterState]) SharedAdapter {
	return share_adapter(TestAdapter{ state: state.clone(), native: native_handle(0) })
}

fn (adapter &TestAdapter) record(call string) {
	mut guard := adapter.state.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.calls << call
}

fn (adapter &TestAdapter) name() LanguageServerName {
	adapter.record('name')
	return LanguageServerName{ text: 'server' }
}

fn (adapter &TestAdapter) disk_based_diagnostic_sources() []string {
	adapter.record('sources')
	return ['compiler']
}

fn (adapter &TestAdapter) disk_based_diagnostics_progress_token() ?string {
	adapter.record('progress')
	return 'build'
}

fn (adapter &TestAdapter) language_ids() map[string]string {
	adapter.record('ids')
	return {
		'Rust': 'rust-id'
	}
}

fn (adapter &TestAdapter) is_opt_in_for(language &LanguageName) bool {
	adapter.record('opt_in')
	return language.text == 'Rust'
}

fn (adapter &TestAdapter) code_action_kinds() ?[]string {
	adapter.record('actions')
	return ['quickfix']
}

fn (adapter &TestAdapter) process_diagnostics(mut params PublishDiagnosticsParams, server_id u64) {
	adapter.record('diagnostics')
	params.diagnostics << Diagnostic{ message: 'server ${server_id}' }
}

fn (adapter &TestAdapter) retain_old_diagnostic(value &Diagnostic) bool {
	adapter.record('retain')
	return value.message == 'keep'
}

fn (adapter &TestAdapter) underline_diagnostic(value &Diagnostic) bool {
	adapter.record('underline')
	return value.message != 'unused'
}

fn (adapter &TestAdapter) diagnostic_message_to_markdown(value &string) ?string {
	adapter.record('markdown')
	return '**${*value}**'
}

fn (adapter &TestAdapter) process_completions(items &[]CompletionItem) Future[[]CompletionItem] {
	adapter.record('completions')
	mut result := []CompletionItem{}
	for item in items { result << CompletionItem{ label: 'processed:${item.label}' } }
	return ready_future(result)
}

fn (adapter &TestAdapter) label_for_completion(item &CompletionItem, _ &Shared[Language]) Future[OptionalValue[CodeLabel]] {
	adapter.record('label_completion')
	if item.label.starts_with('label') {
		return ready_future(some_value(CodeLabel{ text: item.label.clone() }))
	}
	return ready_future(OptionalValue[CodeLabel]{})
}

fn (adapter &TestAdapter) label_for_symbol(item &Symbol, _ &Shared[Language]) Future[OptionalValue[CodeLabel]] {
	adapter.record('label_symbol')
	if item.name.starts_with('label') {
		return ready_future(some_value(CodeLabel{ text: item.name.clone() }))
	}
	return ready_future(OptionalValue[CodeLabel]{})
}

fn (adapter &TestAdapter) process_prompt_response(value &PromptResponseContext, mut _ AsyncApp) {
	adapter.record('prompt:${value.message}:${value.selected_action.title}')
}

fn (adapter &TestAdapter) check_if_user_installed(_ &SharedDelegate, toolchain ?Toolchain, _ &AsyncApp) Future[OptionalValue[LanguageServerBinary]] {
	adapter.record('user')
	release_owned(toolchain)
	mut guard := adapter.state.lock()
	defer { guard.drop() }
	if path := guard.get().user_path {
		return ready_future(some_value(LanguageServerBinary{ path: path.clone(), arguments: ['--user'] }))
	}
	return ready_future(OptionalValue[LanguageServerBinary]{})
}

fn (adapter &TestAdapter) fetch_latest_server_version(_ &SharedDelegate, pre_release bool, mut _ AsyncApp) Future[ServerVersion] {
	adapter.record('version:${pre_release}')
	mut guard := adapter.state.lock()
	defer { guard.drop() }
	if guard.get().fail_version {
		return failed_future[ServerVersion](native_error('version error'))
	}
	return ready_future(ServerVersion{ native: native_handle(11), payload: 'v1' })
}

fn (adapter &TestAdapter) check_if_version_installed(version &ServerVersion, _ &string, _ &SharedDelegate) Future[OptionalValue[LanguageServerBinary]] {
	assert version.payload == 'v1'
	adapter.record('installed')
	mut guard := adapter.state.lock()
	defer { guard.drop() }
	if guard.get().installed {
		return ready_future(some_value(LanguageServerBinary{ path: '/global/installed' }))
	}
	return ready_future(OptionalValue[LanguageServerBinary]{})
}

struct TestDownloadTask implements Owned, Drop {
mut:
	version ServerVersion
	fail    bool
}

fn (mut task TestDownloadTask) run(mut _ AsyncApp) !LanguageServerBinary {
	assert task.version.payload == 'v1'
	if task.fail { return native_error('download error') }
	return LanguageServerBinary{ path: '/global/downloaded', arguments: ['--stdio'], env: some_value({
		'PATH': '/bin'
	}) }
}

@[markused]
fn (mut task TestDownloadTask) drop() { task.version.drop() }

fn (adapter &TestAdapter) fetch_server_binary(version ServerVersion, container string, _ &SharedDelegate) Future[LanguageServerBinary] {
	adapter.record('download:${container}')
	release_owned(container)
	mut guard := adapter.state.lock()
	defer { guard.drop() }
	return future[TestDownloadTask, LanguageServerBinary](TestDownloadTask{ version: version, fail: guard.get().fail_download })
}

fn (adapter &TestAdapter) cached_server_binary(container string, _ &SharedDelegate) Future[OptionalValue[LanguageServerBinary]] {
	adapter.record('cached:${container}')
	release_owned(container)
	mut guard := adapter.state.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	index := state.cached_calls
	state.cached_calls++
	if index < state.cached_paths.len && state.cached_paths[index] != '' {
		return ready_future(some_value(LanguageServerBinary{ path: state.cached_paths[index].clone() }))
	}
	return ready_future(OptionalValue[LanguageServerBinary]{})
}

struct DelegateState implements Owned, IClone {
mut:
	statuses        []BinaryStatus
	notifications   []string
	directory       ?string
	directory_calls int
}

struct TestDelegate implements Owned, Drop {
mut:
	state    SharedCell[DelegateState]
	native   NativeResource
	executor BackgroundExecutor
	root     string = '/worktree'
}

@[markused]
fn (mut value TestDelegate) drop() {
	value.state.drop()
	value.native.drop()
	value.executor.drop()
	value.root = ''
}

fn delegate_for(state &SharedCell[DelegateState]) SharedDelegate {
	return share_delegate(TestDelegate{ state: state.clone(), native: native_handle(1) })
}

fn (value &TestDelegate) show_notification(message &string, mut _ App) {
	mut guard := value.state.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.notifications << message.clone()
}

fn (_ &TestDelegate) http_client() Shared[HttpClient] { return shared(HttpClient{}) }

fn (value &'a TestDelegate) background_executor['a]() &'a BackgroundExecutor {
	return &value.executor
}

fn (_ &TestDelegate) worktree_id() u64 { return 8 }

fn (value &'a TestDelegate) worktree_root_path['a]() &'a string { return &value.root }

fn (value &TestDelegate) resolve_relative_path(path string) string {
	result := '${value.root}/${path}'
	release_owned(path)
	return result
}

fn (_ &TestDelegate) status_source_id() u64 { return 19 }

fn (value &TestDelegate) update_status(language LanguageServerName, status BinaryStatus) {
	assert language.text == 'server'
	release_owned(language)
	mut guard := value.state.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.statuses << status
}

fn (_ &TestDelegate) registered_lsp_adapters() []SharedAdapter { return []SharedAdapter{} }

fn (value &TestDelegate) language_server_download_dir(_ &LanguageServerName) Future[OptionalValue[string]] {
	mut guard := value.state.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.directory_calls++
	if path := state.directory { return ready_future(some_value(path.clone())) }
	return ready_future(OptionalValue[string]{})
}

fn (_ &TestDelegate) npm_package_installed_version(_ &string) Future[OptionalValue[InstalledPackage]] {
	return ready_future(some_value(InstalledPackage{ path: '/pkg', version: '1.2.3' }))
}

fn (_ &TestDelegate) which(command &string) Future[OptionalValue[string]] {
	return ready_future(some_value('/bin/${*command}'))
}

fn (_ &TestDelegate) shell_env() Future[map[string]string] {
	return ready_future({
		'HOME': '/user'
	})
}

fn (_ &TestDelegate) read_text_file(path &string) Future[string] {
	return ready_future('file:${*path}')
}

fn (_ &TestDelegate) try_exec(binary LanguageServerBinary) Future[Unit] {
	release_owned(binary)
	return ready_future(Unit{})
}

fn mutex_available(cache &SharedCell[BinaryCache]) bool {
	mut state := unsafe { cache.core.get() }
	ok := state.mutex.value.try_lock()
	if ok { state.mutex.value.unlock() }
	return ok
}

fn call_count(state &SharedCell[AdapterState], name string) int {
	mut guard := state.lock()
	defer {
		guard.drop()
		release_owned(name)
	}
	mut count := 0
	for call in guard.get().calls { if call == name { count++ } }
	return count
}

fn test_cached_adapter_static_properties_forwarding_and_sparse_label_defaults() {
	reset_native()
	mut state := shared_cell(AdapterState{})
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut language := shared(text_language(LanguageConfig{ name: LanguageName{ text: 'Rust' } }))
	mut cx := async_app(native_handle(2))
	assert cached.get().cached_name.text == 'server'
	assert cached.get().disk_based_diagnostic_sources == ['compiler']
	assert cached.get().disk_based_diagnostics_progress_token == ?string('build')
	assert cached.get().name().text == 'server'
	assert call_count(&state, 'name') == 2 && call_count(&state, 'sources') == 1 && call_count(&state, 'ids') == 1
	assert cached.get().language_id(&LanguageName{ text: 'Rust' }) == 'rust-id'
	assert cached.get().language_id(&LanguageName{ text: 'Plain Text' }) == 'plaintext'
	assert cached.get().is_opt_in_for(&LanguageName{ text: 'Rust' })
	assert (cached.get().code_action_kinds() or { panic('missing') }) == ['quickfix']
	mut diagnostics := PublishDiagnosticsParams{}
	cached.get().process_diagnostics(mut diagnostics, 5)
	assert diagnostics.diagnostics[0].message == 'server 5'
	assert cached.get().retain_old_diagnostic(&Diagnostic{ message: 'keep' })
	assert !cached.get().underline_diagnostic(&Diagnostic{ message: 'unused' })
	message := 'text'
	assert (cached.get().diagnostic_message_to_markdown(&message) or { panic('missing') }) == '**text**'
	items := [CompletionItem{ label: 'none' }, CompletionItem{ label: 'label A' },
		CompletionItem{ label: 'none' }, CompletionItem{ label: 'label B' },
		CompletionItem{ label: 'none' }]
	labels := cached.get().labels_for_completions(&items, &language).wait(mut cx) or { panic(err) }
	assert labels.len == 4 && !labels[0].present() && !labels[2].present()
	assert (labels[3].get() or { panic('missing') }).text == 'label B'
	changed := cached.get().process_completions(&items).wait(mut cx) or { panic(err) }
	assert changed[0].label == 'processed:none'
	symbols := [Symbol{ name: 'none' }, Symbol{ name: 'label symbol' }, Symbol{ name: 'none' }]
	symbol_labels := cached.get().labels_for_symbols(&symbols, &language).wait(mut cx) or { panic(err) }
	assert symbol_labels.len == 2
	cached.get().process_prompt_response(&PromptResponseContext{ message: 'Choose', selected_action: MessageActionItem{ title: 'Always' } }, mut cx)
	assert call_count(&state, 'prompt:Choose:Always') == 1
	release_owned(labels)
	release_owned(changed)
	release_owned(symbol_labels)
	cached.drop()
	language.drop()
	cx.drop()
	state.drop()
	assert native_released[0] == 1 && native_released[2] == 1
}

fn test_schema_future_cancellation_releases_real_mutex_guard_and_captured_adapter() {
	reset_native()
	mut state := shared_cell(AdapterState{})
	mut ds := shared_cell(DelegateState{})
	mut adapter := adapter_for(&state)
	mut delegate := delegate_for(&ds)
	mut cache := shared_cell(BinaryCache{})
	mut cx := async_app(native_handle(2))
	guard := cache.lock()
	mut pending := adapter.get().settings_schema(adapter.clone(), &delegate, guard, mut cx)
	assert !mutex_available(&cache)
	adapter.drop()
	assert native_released[0] == 0
	pending.drop()
	assert mutex_available(&cache)
	assert native_released[0] == 1
	delegate.drop()
	cache.drop()
	cx.drop()
	state.drop()
	ds.drop()
	assert native_released[1] == 1 && native_released[2] == 1
}

fn test_cancelling_cached_command_future_is_lazy_and_keeps_native_captures_until_drop() {
	reset_native()
	mut state := shared_cell(AdapterState{})
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut cached := cached_lsp_adapter(adapter_for(&state))
	delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	mut pending := cached_get_language_server_command(cached.clone(), delegate, none, LanguageServerBinaryOptions{ allow_binary_download: true }, &cx)
	cached.drop()
	cx.drop()
	assert call_count(&state, 'user') == 0 && call_count(&state, 'version:false') == 0
	assert native_released[0] == 0 && native_released[1] == 0 && native_released[2] == 0
	pending.drop()
	assert native_released[0] == 1 && native_released[1] == 1 && native_released[2] == 1
	state.drop()
	ds.drop()
}

fn test_user_binary_bypasses_global_cache_and_disabled_download_is_precise() {
	reset_native()
	mut state := shared_cell(AdapterState{ user_path: '/worktree/.bin/server' })
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	outer := cached_get_language_server_command(cached.clone(), delegate.clone(), Toolchain{ name: 'go' }, LanguageServerBinaryOptions{ allow_path_lookup: true, allow_binary_download: false }, &cx)
	inner := outer.wait(mut cx) or { panic(err) }
	mut result := inner.wait(mut cx) or { panic(err) }
	assert (result.binary.get() or { panic('missing') }).path == '/worktree/.bin/server'
	assert !result.download.present()
	assert mutex_available(&cached.get().cached_binary)
	mut guard := cached.get().cached_binary.lock()
	assert !guard.get().value.present()
	guard.drop()
	assert call_count(&state, 'user') == 1 && call_count(&state, 'version:false') == 0
	result.drop()
	blocked_outer := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{}, &cx)
	blocked_inner := blocked_outer.wait(mut cx) or { panic(err) }
	mut blocked := blocked_inner.wait(mut cx) or { panic(err) }
	assert (blocked.binary.error_message() or { panic('missing') }) == 'downloading language servers disabled'
	blocked.drop()
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
	assert native_released[0] == 1 && native_released[1] == 1 && native_released[2] == 1
}

fn test_global_cached_binary_requires_matching_prerelease_and_missing_directory_errors() {
	reset_native()
	mut state := shared_cell(AdapterState{})
	mut ds := shared_cell(DelegateState{})
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	mut guard := cached.get().cached_binary.lock()
	guard.replace(BinaryCache{ value: some_value(CachedBinary{ pre_release: true, binary: LanguageServerBinary{ path: '/cached' } }) })
	guard.drop()
	request := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{ pre_release: true }, &cx)
	command := request.wait(mut cx) or { panic(err) }
	mut found := command.wait(mut cx) or { panic(err) }
	assert (found.binary.get() or { panic('missing') }).path == '/cached'
	found.drop()
	request2 := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{ allow_binary_download: true }, &cx)
	command2 := request2.wait(mut cx) or { panic(err) }
	mut missing := command2.wait(mut cx) or { panic(err) }
	assert (missing.binary.error_message() or { panic('missing') }) == 'no language server download dir defined'
	assert !missing.download.present()
	missing.drop()
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
}

fn test_download_future_retains_guard_until_cancellation_and_does_not_fetch_eagerly() {
	reset_native()
	mut state := shared_cell(AdapterState{ cached_paths: ['/previous'] })
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	request := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{ allow_binary_download: true }, &cx)
	mut commands := [request.wait(mut cx) or { panic(err) }]
	mut locations := commands.pop().wait(mut cx) or { panic(err) }
	commands = []Future[LanguageServerBinaryLocations]{}
	assert (locations.binary.get() or { panic('missing') }).path == '/previous'
	assert locations.download.present()
	assert !mutex_available(&cached.get().cached_binary)
	assert call_count(&state, 'version:false') == 0
	mut cancelled := locations.download.values.pop()
	locations.download.values = []Future[LanguageServerBinary]{}
	cancelled.drop()
	assert mutex_available(&cached.get().cached_binary)
	locations.drop()
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
	assert native_released[0] == 1 && native_released[1] == 1 && native_released[2] == 1
}

fn test_download_success_updates_cache_and_releases_native_version_after_worker_completion() {
	reset_native()
	mut state := shared_cell(AdapterState{})
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	request := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{ allow_binary_download: true, pre_release: true }, &cx)
	mut commands := [request.wait(mut cx) or { panic(err) }]
	mut locations := commands.pop().wait(mut cx) or { panic(err) }
	commands = []Future[LanguageServerBinaryLocations]{}
	assert !locations.binary.is_ok()
	download := locations.download.values.pop()
	locations.download.values = []Future[LanguageServerBinary]{}
	binary := download.wait(mut cx) or { panic(err) }
	assert binary.path == '/global/downloaded' && binary.arguments == ['--stdio'] && (*(binary.env.get() or { panic('missing env') }))['PATH'] == '/bin'
	assert native_created[11] == 1 && native_released[11] == 1
	assert mutex_available(&cached.get().cached_binary)
	mut guard := cached.get().cached_binary.lock()
	entry := guard.get().value.get() or { panic('not cached') }
	assert entry.pre_release && entry.binary.path == '/global/downloaded'
	guard.drop()
	mut status := ds.lock()
	assert status.get().statuses.map(it.kind) == [
		BinaryStatusKind.checking_for_update,
		.downloading,
		.none,
	]
	status.drop()
	release_owned(binary)
	locations.drop()
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
}

fn test_already_installed_version_clears_status_without_download_and_releases_version() {
	reset_native()
	mut state := shared_cell(AdapterState{ installed: true })
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut adapter := adapter_for(&state)
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	binary := try_fetch_server_binary(adapter.clone(), delegate.clone(), '/global', false).wait(mut cx) or { panic(err) }
	assert binary.path == '/global/installed'
	assert call_count(&state, 'download:/global') == 0
	assert native_released[11] == 1
	mut guard := ds.lock()
	assert guard.get().statuses.map(it.kind) == [BinaryStatusKind.checking_for_update, .none]
	guard.drop()
	release_owned(binary)
	adapter.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
}

fn test_failed_download_falls_back_to_previous_binary_and_drops_native_error() {
	reset_native()
	mut state := shared_cell(AdapterState{ fail_download: true, cached_paths: ['', '/fallback'] })
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	request := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{ allow_binary_download: true }, &cx)
	mut commands := [request.wait(mut cx) or { panic(err) }]
	mut locations := commands.pop().wait(mut cx) or { panic(err) }
	commands = []Future[LanguageServerBinaryLocations]{}
	download := locations.download.values.pop()
	locations.download.values = []Future[LanguageServerBinary]{}
	binary := download.wait(mut cx) or { panic(err) }
	assert binary.path == '/fallback'
	assert native_released[10] == 1 && native_released[11] == 1
	mut guard := cached.get().cached_binary.lock()
	assert (guard.get().value.get() or { panic('missing') }).binary.path == '/fallback'
	guard.drop()
	release_owned(binary)
	locations.drop()
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
}

fn test_failed_latest_version_sets_failed_status_and_releases_guard_and_returned_error() {
	reset_native()
	mut state := shared_cell(AdapterState{ fail_version: true })
	mut ds := shared_cell(DelegateState{ directory: '/global' })
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	request := cached_get_language_server_command(cached.clone(), delegate.clone(), none, LanguageServerBinaryOptions{ allow_binary_download: true }, &cx)
	mut commands := [request.wait(mut cx) or { panic(err) }]
	mut locations := commands.pop().wait(mut cx) or { panic(err) }
	commands = []Future[LanguageServerBinaryLocations]{}
	download := locations.download.values.pop()
	locations.download.values = []Future[LanguageServerBinary]{}
	download.wait(mut cx) or {
		assert err.msg() == 'version error'
		release_owned[IError](err)
	}
	assert native_released[10] == 1
	assert mutex_available(&cached.get().cached_binary)
	mut guard := ds.lock()
	assert guard.get().statuses.len == 2 && guard.get().statuses[0].kind == .checking_for_update
	assert guard.get().statuses[1].kind == .failed && guard.get().statuses[1].error_message == 'version error'
	guard.drop()
	locations.drop()
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
}

struct TestLanguageHasher {
mut:
	words []u64
}

fn (mut state TestLanguageHasher) write_u64(value u64) { state.words << value }

fn test_language_identity_and_borrowed_metadata_shared_provider_lifetimes() {
	reset_native()
	value := sample_language().with_context_provider(shared(ContextProvider{ native: native_handle(12) })).with_toolchain_lister(shared(ToolchainLister{ native: native_handle(13) })).with_manifest(ManifestName{ text: 'Cargo.toml' })
	mut owner := shared(value)
	mut weak := owner.downgrade()
	mut scope := default_scope(&owner)
	mut context := owner.get().context_provider() or { panic('missing context') }
	mut toolchain := owner.get().toolchain_lister() or { panic('missing toolchain') }
	assert (owner.get().manifest() or { panic('missing manifest') }).text == 'Cargo.toml'
	assert owner.get().config().name.text == 'Rust'
	assert *owner.get().path_suffixes() == ['rs']
	assert scope.language_name().text == 'Rust'
	mut hasher := TestLanguageHasher{}
	owner.get().hash(mut hasher)
	assert hasher.words == [owner.get().id().value]
	assert owner.get().equals(scope.language.get())
	assert owner.get().str().contains('Rust')
	owner.drop()
	assert native_released[6] == 0
	if mut alive := weak.upgrade() {
		alive.drop()
	} else {
		assert false
	}
	scope.drop()
	assert weak.upgrade() == none
	assert native_released[6] == 1 && native_released[12] == 0 && native_released[13] == 0
	context.drop()
	toolchain.drop()
	weak.drop()
	assert native_released[12] == 1 && native_released[13] == 1
}

fn test_cached_schema_completion_and_trait_defaults_hold_and_release_owned_inputs() {
	reset_native()
	mut state := shared_cell(AdapterState{})
	mut ds := shared_cell(DelegateState{})
	mut cached := cached_lsp_adapter(adapter_for(&state))
	mut delegate := delegate_for(&ds)
	mut cx := async_app(native_handle(2))
	mut first := cached.get().initialization_options_schema(&delegate, &cx).wait(mut cx) or { panic(err) }
	assert !first.present() && mutex_available(&cached.get().cached_binary)
	first.drop()
	mut second := cached.get().settings_schema(&delegate, &cx).wait(mut cx) or { panic(err) }
	assert !second.present() && mutex_available(&cached.get().cached_binary)
	second.drop()
	defaults := AdapterDefaults{}
	assert !defaults.retain_old_diagnostic(&Diagnostic{})
	assert defaults.underline_diagnostic(&Diagnostic{})
	assert !defaults.is_opt_in_for(&LanguageName{ text: 'Rust' })
	assert !defaults.is_primary_zed_json_schema_adapter() && !defaults.is_extension()
	assert defaults.code_action_kinds() == none && defaults.disk_based_diagnostics_progress_token() == none
	assert defaults.disk_based_diagnostic_sources().len == 0 && defaults.language_ids().len == 0
	message := 'plain'
	assert defaults.diagnostic_message_to_markdown(&message) == none
	mut params := PublishDiagnosticsParams{ diagnostics: [Diagnostic{ message: 'same' }] }
	defaults.process_diagnostics(mut params, 1)
	assert params.diagnostics[0].message == 'same'
	items := [CompletionItem{ label: 'same' }]
	unchanged := defaults.process_completions(&items).wait(mut cx) or { panic(err) }
	assert unchanged[0].label == 'same'
	init := defaults.prepare_initialize_params(InitializeParams{ payload: 'original' }, &App{}) or { panic(err) }
	assert init.payload == 'original'
	mut initialization := defaults.initialization_options(cached.get().adapter.clone(), &delegate, mut cx).wait(mut cx) or { panic(err) }
	assert !initialization.present()
	initialization.drop()
	workspace := defaults.workspace_configuration(cached.get().adapter.clone(), &delegate, Toolchain{ name: 'tool' }, 'file:///root', mut cx).wait(mut cx) or { panic(err) }
	assert workspace.json == '{}'
	mut additional := defaults.additional_initialization_options(cached.get().adapter.clone(), LanguageServerName{ text: 'other' }, &delegate).wait(mut cx) or { panic(err) }
	assert !additional.present()
	additional.drop()
	mut extra := defaults.additional_workspace_configuration(cached.get().adapter.clone(), LanguageServerName{ text: 'other' }, &delegate, mut cx).wait(mut cx) or { panic(err) }
	assert !extra.present()
	extra.drop()
	assert defaults.client_command(&message, &[]JsonValue{}, .posix) == none
	release_owned(unchanged)
	release_owned(init)
	release_owned(workspace)
	cached.drop()
	delegate.drop()
	cx.drop()
	state.drop()
	ds.drop()
	assert native_released[0] == 1 && native_released[1] == 1 && native_released[2] == 1
}

fn test_required_delegate_contracts_preserve_typed_results_and_borrowed_paths() {
	reset_native()
	mut state := shared_cell(DelegateState{ directory: '/global' })
	mut delegate := delegate_for(&state)
	mut cx := async_app(native_handle(2))
	mut app := App{}
	text := 'message'
	delegate_show_notification(delegate.get(), &text, mut app)
	assert delegate_worktree_id(delegate.get()) == 8 && delegate_status_source_id(delegate.get()) == 19
	assert *delegate_worktree_root_path(delegate.get()) == '/worktree'
	assert delegate_resolve_relative_path(delegate.get(), 'file') == '/worktree/file'
	assert isnil(delegate_background_executor(delegate.get()).native.address())
	mut http := delegate_http_client(delegate.get())
	http.drop()
	assert delegate_registered_lsp_adapters(delegate.get()).len == 0
	mut directory := delegate_language_server_download_dir(delegate.get(), &LanguageServerName{ text: 'server' }).wait(mut cx) or { panic(err) }
	assert *(directory.get() or { panic('missing') }) == '/global'
	directory.drop()
	mut pkg := delegate_npm_package_installed_version(delegate.get(), &text).wait(mut cx) or { panic(err) }
	assert (pkg.get() or { panic('missing') }).version == '1.2.3'
	pkg.drop()
	mut path := delegate_which(delegate.get(), &text).wait(mut cx) or { panic(err) }
	assert *(path.get() or { panic('missing') }) == '/bin/message'
	path.drop()
	env := delegate_shell_env(delegate.get()).wait(mut cx) or { panic(err) }
	assert env['HOME'] == '/user'
	file := delegate_read_text_file(delegate.get(), &text).wait(mut cx) or { panic(err) }
	assert file == 'file:message'
	delegate_try_exec(delegate.get(), LanguageServerBinary{ path: '/bin/server' }).wait(mut cx) or { panic(err) }
	release_owned(env)
	release_owned(file)
	delegate.drop()
	cx.drop()
	state.drop()
	assert native_released[1] == 1 && native_released[2] == 1
}
