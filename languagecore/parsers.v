// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

pub struct WasmEngine implements Owned {
pub:
	native NativeResource
}

pub struct Parser implements Owned, Drop {
pub mut:
	native      NativeResource
	wasm_stores []NativeResource
}

@[markused]
pub fn (mut parser Parser) drop() {
	parser.native.drop()
	parser.wasm_stores = []NativeResource{}
}

pub struct QueryCursor implements Owned, Drop {
pub mut:
	native NativeResource
}

@[markused]
pub fn (mut cursor QueryCursor) drop() { cursor.native.drop() }

pub struct Rope implements Owned, IClone {
pub:
	chunks []string
}

pub fn (rope &Rope) len() int {
	mut total := 0
	for chunk in rope.chunks { total += chunk.len }
	return total
}

pub struct TextProvider['a] {
pub:
	text ?&'a string
	rope ?&'a Rope
}

pub fn (provider &TextProvider['a]) bytes_at['a](offset int) []u8 {
	if offset < 0 { return []u8{} }
	if text := provider.text {
		if offset >= text.len { return []u8{} }
		return text[offset..].bytes()
	}
	if rope := provider.rope {
		mut start := 0
		for chunk in rope.chunks {
			if offset < start + chunk.len { return chunk[offset - start..].bytes() }
			start += chunk.len
		}
	}
	return []u8{}
}

pub struct HighlightCaptureRef implements Copy {
pub:
	grammar_index u32
	capture_id    u32
}

pub struct CaptureRange implements Copy {
pub:
	range     ByteRange
	reference HighlightCaptureRef
}

pub struct HighlightRegion implements Owned, IClone {
pub:
	range ByteRange
	stack []HighlightCaptureRef
}

// These contracts are the real tree-sitter / Wasmtime operations used by this
// Rust file. No parse, query, or grammar operation silently succeeds unbound.
pub interface TreeSitterBindings {
	new_wasm_engine() !WasmEngine
	new_wasm_store(engine &WasmEngine) !NativeResource
	new_parser() Parser
	set_wasm_store(mut parser Parser, store NativeResource) !
	reset(mut parser Parser)
	set_included_ranges(mut parser Parser, ranges &[]ByteRange) !
	set_language(mut parser Parser, language &NativeLanguage) !
	parse(mut parser Parser, text &TextProvider, old_tree ?&Tree) !OptionalValue[Tree]
	new_query_cursor() QueryCursor
	set_byte_range(mut cursor QueryCursor, range ByteRange)
	captures(mut cursor QueryCursor, query &Query, tree &Tree, text &TextProvider) []CaptureRange
}

pub interface SyntaxBindings {
	flatten_capture_regions(range ByteRange, captures &[]CaptureRange) []HighlightRegion
}

struct TreeSitterHolder implements Owned {
	values []TreeSitterBindings
}

struct ParserState implements Owned {
mut:
	parsers []Parser
}

pub struct ParserPool implements Owned, IClone, Drop {
	api    Shared[TreeSitterHolder]
	engine Shared[WasmEngine]
	state  SharedCell[ParserState]
}

pub fn parser_pool[B](bindings B) ParserPool {
	owner := shared(TreeSitterHolder{ values: [TreeSitterBindings(bindings)] })
	engine := owner.get().values[0].new_wasm_engine() or { panic('Failed to create Wasmtime engine: ${err.msg()}') }
	return ParserPool{ api: owner, engine: shared(engine), state: shared_cell(ParserState{}) }
}

pub fn (pool &ParserPool) clone() ParserPool {
	return ParserPool{ api: pool.api.clone(), engine: pool.engine.clone(), state: pool.state.clone() }
}

@[markused]
pub fn (mut pool ParserPool) drop() {
	pool.state.drop()
	pool.engine.drop()
	pool.api.drop()
}

fn (pool &'a ParserPool) bindings['a]() &'a TreeSitterBindings { return &pool.api.get().values[0] }

fn (pool &ParserPool) take_parser() Parser {
	mut guard := pool.state.lock()
	mut state := unsafe { &guard.core.get().value }
	if state.parsers.len > 0 {
		result := state.parsers.pop()
		guard.drop()
		return result
	}
	guard.drop()
	mut parser := pool.bindings().new_parser()
	store := pool.bindings().new_wasm_store(pool.engine.get()) or {
		parser.drop()
		panic(err)
	}
	pool.bindings().set_wasm_store(mut parser, store) or {
		parser.drop()
		panic(err)
	}
	return parser
}

fn (pool &ParserPool) return_parser(parser Parser) {
	mut guard := pool.state.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.parsers << parser
}

pub fn with_parser[F, R](pool &ParserPool, func F) !R {
	mut parser := pool.take_parser()
	defer {
		pool.return_parser(parser)
		release_owned[F](func)
	}
	pool.bindings().reset(mut parser)
	pool.bindings().set_included_ranges(mut parser, &[]ByteRange{}) or { panic(err) }
	return func.run(mut parser, pool.bindings())
}

pub fn with_query_cursor[F, R](pool &ParserPool, func F) !R {
	mut cursor := pool.bindings().new_query_cursor()
	defer {
		cursor.drop()
		release_owned[F](func)
	}
	return func.run(mut cursor, pool.bindings())
}

// Rust's impl Trait operations become structural generic operations. Returning
// TextProvider['a] preserves the caller's source lifetime through native calls.
pub fn highlight_source_len[T](source &T) int { return source.source_len() }

pub fn highlight_source_chunks[T](source &T) []string { return source.source_chunks() }

pub fn highlight_source_parse[T](source &T, grammar &Grammar, pool &ParserPool) !Tree {
	return source.parse(grammar, pool)
}

pub fn highlight_source_text_provider['a, T](source &'a T) TextProvider['a] {
	return source.text_provider()
}

pub struct StringSource['a] {
pub:
	value &'a string
}

pub fn (source &StringSource['a]) source_len['a]() int { return source.value.len }

pub fn (source &StringSource['a]) source_chunks['a]() []string { return [source.value.clone()] }

pub fn (source &StringSource['a]) text_provider['a]() TextProvider['a] {
	return TextProvider['a]{ text: source.value }
}

pub fn (source &StringSource['a]) parse['a](grammar &Grammar, pool &ParserPool) !Tree {
	return with_parser[ParseTextJob, Tree](pool, ParseTextJob{ language: grammar.ts_language.clone(), text: Rope{ chunks: source.source_chunks() } })
}

pub struct RopeSource['a] {
pub:
	value &'a Rope
}

pub fn (source &RopeSource['a]) source_len['a]() int { return source.value.len() }

pub fn (source &RopeSource['a]) source_chunks['a]() []string { return source.value.chunks.clone() }

pub fn (source &RopeSource['a]) text_provider['a]() TextProvider['a] {
	return TextProvider['a]{ rope: source.value }
}

pub fn (source &RopeSource['a]) parse['a, 'b](grammar &'b Grammar, pool &ParserPool) !Tree {
	return parse_text(grammar, source.value, OptionalValue[Tree]{}, pool)
}

// Native callback captures are owned snapshots. Their shared language and old
// tree remain alive through the callback, including native errors/cancellation.
struct ParseTextJob implements Owned {
	language Shared[NativeLanguage]
	text     Rope
	old_tree OptionalValue[Tree]
}

fn (job &'a ParseTextJob) run['a](mut parser Parser, bindings &TreeSitterBindings) !Tree {
	bindings.set_language(mut parser, job.language.get())!
	provider := TextProvider['a]{ rope: &job.text }
	mut value := bindings.parse(mut parser, &provider, job.old_tree.get())!
	defer { value.drop() }
	if value.values.len == 0 { return error('tree-sitter returned no tree') }
	return value.values.pop()
}

pub fn parse_text(grammar &Grammar, text &Rope, old_tree OptionalValue[Tree], pool &ParserPool) !Tree {
	return with_parser[ParseTextJob, Tree](pool, ParseTextJob{ language: grammar.ts_language.clone(), text: text.clone(), old_tree: old_tree })
}
