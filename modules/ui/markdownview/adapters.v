// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

// Native coordinates are supplied by the real text shaper. Glyph positions include
// the terminal caret position; wrap boundaries use byte indices in the unwrapped line.
pub struct GlyphPosition {
pub:
	index int
	x     f64
}

pub struct WrapBoundary {
pub:
	index int
	x     f64
}

pub struct WrappedLineLayout implements IClone {
pub:
	native_id       u64
	index_x         fn (u64, int) f64 = missing_index_x
	len             int
	width           f64
	height          f64
	glyphs          []GlyphPosition
	wrap_boundaries []WrapBoundary
}

pub fn (l &WrappedLineLayout) x_for_index(index int) f64 { return l.index_x(l.native_id, index) }

fn missing_index_x(_ u64, _ int) f64 {
	panic('native unwrapped x_for_index adapter is not installed')
}

fn missing_hit_test(_ u64, _ Point) IndexHit {
	panic('native index_for_position adapter is not installed')
}

fn missing_caret_position(_ u64, _ int) ?Point {
	panic('native position_for_index adapter is not installed')
}

pub struct NativeTextLayout implements IClone {
pub:
	native_id      u64
	hit_test       fn (u64, Point) IndexHit = missing_hit_test
	caret_position fn (u64, int) ?Point     = missing_caret_position
	text           string
	bounds         Bounds
	line_height    f64
	line_layouts   []WrappedLineLayout
}

pub struct LineRequest implements IClone {
pub:
	text             string
	runs             []TextRun
	invisible_anchor bool
}

pub struct LayoutOutput implements IClone {
pub:
	layout_id    u64
	lines        []NativeTextLayout
	image_bounds map[u64]Bounds
	node_bounds  map[string]Bounds
}

pub struct CallbackInvocation implements IClone {
pub:
	id              u64
	kind            string
	text            string
	optional_text   ?string
	source_range    SourceRange
	source_index    int
	click_count     int
	checked         bool
	html_block      ?ParsedHtmlBlock
	node            ?Node
	code_kind       ?CodeBlockKind
	code_metadata   ?CodeBlockMetadata
	markdown        Markdown
	markdown_style  ?MarkdownStyle
	mermaid_diagram ?MermaidDiagram
	mermaid_raster  ?MermaidRaster
	showing_code    bool
	zoom            f64
	copy_visibility CopyButtonVisibility
}

pub struct CallbackResult implements IClone {
pub:
	blocked          bool
	text             ?string
	style            ?TextStyleRefinement
	image            ?ImageSource
	node             ?Node
	rendered_content ?ExternalRenderedContent
}

pub struct SelectionRequest implements IClone {
pub:
	source    string
	events    []MarkdownEvent
	roots     []int
	selection SourceRange
}

pub struct PrepaintRequest implements IClone {
pub:
	layout_id    u64
	frame_id     u64
	bounds       Bounds
	content_mask Bounds
	focus_handle u64
	view_id      u64
	hovered      bool
	lines        []NativeTextLayout
}

pub struct PrepaintLine implements IClone {
pub:
	layout       NativeTextLayout
	bounds       Bounds
	content_mask Bounds
}

pub struct PrepaintOutput implements IClone {
pub:
	hitbox       Hitbox
	lines        []PrepaintLine
	image_bounds map[u64]Bounds
}

pub struct NativeAdapters implements IClone {
pub:
	prepaint  fn (PrepaintRequest) !PrepaintOutput      = unavailable_prepaint
	layout    fn (Node, []LineRequest) !LayoutOutput    = unavailable_layout
	highlight fn (Language, string) !ResolvedHighlights = unavailable_highlight
	callback  fn (CallbackInvocation) !CallbackResult   = unavailable_callback
	rebalance fn (SelectionRequest) !string             = unavailable_rebalance
	// Scope classification is an external language::CharClassifier operation.
	classify fn (Language, rune) !int = unavailable_classify
	em_width fn (TextStyle, f64) !f64 = unavailable_em_width
}

fn unavailable_prepaint(_ PrepaintRequest) !PrepaintOutput {
	return error('native prepaint adapter is not installed')
}

fn unavailable_em_width(_ TextStyle, _ f64) !f64 {
	return error('native font em-width adapter is not installed')
}

fn unavailable_layout(_ Node, _ []LineRequest) !LayoutOutput {
	return error('GPUI layout adapter is not installed')
}

fn unavailable_highlight(_ Language, _ string) !ResolvedHighlights {
	return error('language highlight adapter is not installed')
}

fn unavailable_callback(_ CallbackInvocation) !CallbackResult {
	return error('callback adapter is not installed')
}

fn unavailable_rebalance(_ SelectionRequest) !string {
	return error('selection::rebalanced_markdown_for_selection adapter is not installed')
}

fn unavailable_classify(_ Language, _ rune) !int {
	return error('language::CharClassifier adapter is not installed')
}

pub enum EffectKind {
	notify
	refresh_windows
	clipboard
	primary_clipboard
	open_url
	focus
	prevent_default
	set_cursor
	request_autoscroll
	set_focus_handle
	set_view_id
	insert_hitbox
	set_key_context
	handle_input
	register_action
	register_mouse
	native_prepaint
	native_paint
	text_background
	text_foreground
	paint_quad
	log
	release_layout
}

pub struct Effect implements IClone {
pub:
	kind     EffectKind
	markdown Markdown
	id       u64
	text     string
	bounds   Bounds
	color    Color
	radius   f64
}

pub enum RequestKind {
	parse_links
	parse_markdown
	language_name
	language_path
	language_fallback
	mermaid_update
	mermaid_raster
}

pub struct AdapterRequest implements IClone {
pub:
	id         u64
	task_id    u64
	markdown   Markdown
	kind       RequestKind
	source     string
	name       string
	options    MarkdownOptions
	zoom       f64 = 1
	generation u64
	registry   ?u64
}

pub enum ParseStage {
	parser
	language_name
	language_path
	fallback
	finished
	failed
}

pub struct ParseTask implements IClone {
pub mut:
	id               u64
	markdown         Markdown
	source           string
	options          MarkdownOptions
	registry         ?u64
	fallback         ?string
	stage            ParseStage
	output           ParserOutput
	parsed           ParsedMarkdown
	images           map[int]ImageSource
	name_index       int
	path_index       int
	retry_first_word bool
	waiting_request  ?u64
	cancelled        bool
}

pub enum TimerKind {
	mermaid_raster
	clear_copied
}

pub struct TimerRecord implements IClone {
pub:
	id            u64
	markdown      Markdown
	due_ms        i64
	kind          TimerKind
	source_offset int
	copied_id     string
pub mut:
	cancelled bool
}

pub struct MarkdownRuntime implements Owned {
pub:
	adapters NativeAdapters
pub mut:
	theme                      ThemeSnapshot
	states                     map[u64]MarkdownState
	scrolls                    map[u64]ScrollState
	scroll_refs                map[u64]int
	image_bounds               map[u64]Bounds
	visible_bounds             map[u64]Bounds
	tasks                      map[u64]ParseTask
	cancelled_tasks            map[u64]bool
	timers                     []TimerRecord
	requests                   []AdapterRequest
	effects                    []Effect
	next_id                    u64 = 1
	now_ms                     i64
	focused_handle             ?u64
	primary_selection_platform bool
	// Strong action/input/element handles and weak mouse/timer handles are distinguished.
	action_handles  []Markdown
	input_handles   []Markdown
	mouse_handlers  []MouseListener
	action_bindings []ActionBinding
	input_bindings  []InputBinding
	keyed_labels    map[string]Markdown
}

pub fn new_runtime(adapters NativeAdapters, theme ThemeSnapshot) MarkdownRuntime {
	return MarkdownRuntime{ adapters: adapters, theme: theme }
}

fn (mut rt MarkdownRuntime) allocate_id() u64 {
	id := rt.next_id
	rt.next_id++
	return id
}

pub fn (rt &MarkdownRuntime) state(md Markdown) !MarkdownState {
	if s := rt.states[md.id] {
		if s.alive && s.handle.generation == md.generation { return s.clone() }
	}
	return error('markdown entity has been released')
}

pub fn (rt &MarkdownRuntime) scroll_state(id u64) ?ScrollState {
	if s := rt.scrolls[id] { return s }
	return none
}

pub fn (mut rt MarkdownRuntime) retain(md Markdown) !Markdown {
	mut s := rt.state(md)!
	s.strong_count++
	rt.states[md.id] = s
	return md
}

pub fn (mut rt MarkdownRuntime) release(md Markdown) {
	mut s := rt.state(md) or { return }
	s.strong_count--
	if s.strong_count > 0 {
		rt.states[md.id] = s
		return
	}
	if task := s.pending_parse { rt.cancel_parse(task) }
	for _, view in s.mermaid_views {
		if task := view.debounce_task { rt.cancel_timer(task) }
		rt.release_scroll(view.scroll_handle)
	}
	for _, handle in s.code_block_scroll_handles { rt.release_scroll(handle) }
	rt.timers = rt.timers.filter(it.markdown != md)
	rt.requests = rt.requests.filter(it.markdown != md)
	rt.states.delete(md.id)
}

pub fn (mut rt MarkdownRuntime) new_scroll_handle() u64 {
	id := rt.allocate_id()
	rt.scrolls[id] = ScrollState{}
	rt.scroll_refs[id] = 1
	return id
}

pub fn (mut rt MarkdownRuntime) retain_scroll(id u64) !u64 {
	count := rt.scroll_refs[id] or { return error('scroll handle released') }
	rt.scroll_refs[id] = count + 1
	return id
}

pub fn (mut rt MarkdownRuntime) release_scroll(id u64) {
	count := rt.scroll_refs[id] or { return }
	if count > 1 {
		rt.scroll_refs[id] = count - 1
	} else {
		rt.scroll_refs.delete(id)
		rt.scrolls.delete(id)
	}
}

pub fn (mut rt MarkdownRuntime) update_scroll(id u64, state ScrollState) ! {
	if id !in rt.scrolls { return error('unknown scroll handle') }
	rt.scrolls[id] = state
}

pub fn (mut rt MarkdownRuntime) set_image_bounds(id u64, bounds Bounds) {
	rt.image_bounds[id] = bounds
}

pub fn (rt &MarkdownRuntime) image_link_bounds(id u64) ?Bounds {
	if b := rt.image_bounds[id] { return b }
	return none
}

fn (mut rt MarkdownRuntime) effect(kind EffectKind, md Markdown) {
	rt.effects << Effect{ kind: kind, markdown: md }
}

fn (mut rt MarkdownRuntime) notify(md Markdown) { rt.effect(.notify, md) }

pub fn (mut rt MarkdownRuntime) take_effects() []Effect {
	result := rt.effects.clone()
	rt.effects.clear()
	return result
}

pub fn (mut rt MarkdownRuntime) take_requests() []AdapterRequest {
	result := rt.requests.clone()
	rt.requests.clear()
	return result
}

pub fn (mut rt MarkdownRuntime) cancel_parse(id u64) {
	if id in rt.tasks {
		rt.tasks.delete(id + u64(0))
		rt.cancelled_tasks[id] = true
	}
	rt.requests = rt.requests.filter(it.task_id != id)
}

fn (mut rt MarkdownRuntime) cancel_timer(id u64) { rt.timers = rt.timers.filter(it.id != id) }

fn (mut rt MarkdownRuntime) call(invocation CallbackInvocation) !CallbackResult {
	return rt.adapters.callback(invocation)
}

fn (mut rt MarkdownRuntime) clipboard(text string, primary bool) {
	rt.effects << Effect{ kind: if primary { .primary_clipboard } else { .clipboard }, text: text }
}

// The host invokes this when the global theme observation fires. The subscription
// exists only while its canonical Markdown entity is alive.
pub fn (mut rt MarkdownRuntime) theme_changed(theme ThemeSnapshot) ! {
	rt.theme = theme
	mut observed := []Markdown{}
	for _, state in rt.states { if state.mermaid_theme_subscription { observed << state.handle } }
	for md in observed { md.invalidate_mermaid_cache(mut rt)! }
}
