module mermaid

import math
import os
import strconv
import encoding.utf8
import sync.arc

// Per scroll tick, zoom changes by 10 percentage points, regardless of how
// large a delta the platform reports for the tick.
pub const mermaid_zoom_step = f32(0.1)
// How many pixels of precise (trackpad) scroll make up one zoom tick.
pub const pixels_per_zoom_tick = f32(20)

pub struct Range {
pub:
	start int
	end   int
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct DiagramContents implements IClone {
pub:
	contents string
	scale    u32 = 100
}

pub fn (contents &DiagramContents) key() string { return '${contents.scale}:${contents.contents}' }

pub struct ParsedDiagram implements IClone {
pub:
	source_offset int
	content_range Range
	contents      DiagramContents
}

pub enum CodeBlockKind {
	other
	fenced_lang
	fenced_src
}

pub struct MarkdownEvent implements IClone {
pub:
	source_range        Range
	is_code_block_start bool
	fenced_closed       bool
	kind                CodeBlockKind
	info                string
	source_path         string
	content_range       Range
}

pub struct RenderImage {
pub:
	id                      u64
	width                   u32
	height                  u32
	smooth_svg_scale_factor f32 = 2
}

pub struct ParsedSvg {
pub:
	id u64
}

pub struct MarkdownHandle {
pub:
	id u64
}

pub struct FallbackImage implements IClone {
pub:
	image            arc.Arc[RenderImage]
	rasterized_scale f32
}

pub fn (image &FallbackImage) clone() FallbackImage {
	return FallbackImage{ image: image.image.clone(), rasterized_scale: image.rasterized_scale }
}

fn (cached &CachedMermaidDiagram) clone_fallback() ?FallbackImage {
	if image := cached.fallback_image { return image.clone() }
	return none
}

pub enum RenderStatus {
	pending
	success
	failure
}

struct CellData {
mut:
	status        RenderStatus
	image         ?arc.Arc[RenderImage]
	parsed        ?arc.Arc[ParsedSvg]
	error_message string
}

struct RenderCell {
mut:
	data  CellData
	mutex NativeMutex
}

struct RenderSnapshot {
	status        RenderStatus
	image         ?arc.Arc[RenderImage]
	parsed        ?arc.Arc[ParsedSvg]
	error_message string
}

fn new_render_cell(parsed ?arc.Arc[ParsedSvg]) arc.Arc[RenderCell] {
	owner := arc.new(RenderCell{ data: CellData{ parsed: parsed } })
	// Initialize only after Arc gives the mutex its final, stable address.
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

fn (cell &RenderCell) snapshot() RenderSnapshot {
	mut snapshot := RenderSnapshot{}
	{
		guard := cell.borrow_mut()
		snapshot = RenderSnapshot{
			status:        guard.data.status
			image:         if image := guard.data.image { image.clone() } else { none }
			parsed:        if parsed := guard.data.parsed { parsed.clone() } else { none }
			error_message: guard.data.error_message.clone()
		}
		drop_owned(guard)
	}
	return snapshot
}

fn (cell &RenderCell) complete(image ?arc.Arc[RenderImage], parsed ?arc.Arc[ParsedSvg], error_message string) {
	{
		mut guard := cell.borrow_mut()
		if guard.data.status == .pending {
			guard.data.status = if image != none { .success } else { .failure }
			guard.data.image = image
			if tree := parsed { guard.data.parsed = tree }
			guard.data.error_message = error_message
		}
		drop_owned(guard)
	}
}

// Dropping the cached owner's task cancels its queued work, like gpui::Task.
struct RenderTask implements Drop {
	cancelled arc.Atomic[bool]
}

fn (mut task RenderTask) drop() {
	task.cancelled.store(true)
	task.cancelled.drop()
}

pub struct CachedMermaidDiagram {
	result arc.Arc[RenderCell]
	// The previous raster shown while render_image is pending, along with the
	// scale it was rasterized at, so it retains its logical size until replacement.
	fallback_image ?FallbackImage
	// Scale relative to natural size at which the raster was/is being rendered.
	rasterized_scale f32
	task             RenderTask
}

pub struct MermaidState {
mut:
	cache map[string]arc.Arc[CachedMermaidDiagram]
	order []DiagramContents
}

pub fn (state &MermaidState) clone() MermaidState {
	mut cache := map[string]arc.Arc[CachedMermaidDiagram]{}
	for key in state.cache.keys() {
		mut value := state.cache[key] or { continue }
		defer { value.drop() }
		cache[key] = value.clone()
	}
	return MermaidState{ cache: cache, order: state.order.clone() }
}

pub fn (mut state MermaidState) clear(mut host Host) {
	for key in state.cache.keys() {
		mut cached := state.cache[key] or { continue }
		defer { cached.drop() }
		cached.get().drop_images(mut host)
	}
	state.cache.clear()
	state.order.clear()
}

pub fn (state &MermaidState) get_fallback_image(index int, new_order_len int) ?FallbackImage {
	if state.order.len != new_order_len || index < 0 || index >= state.order.len { return none }
	key := state.order[index].key()
	mut cached := state.cache[key] or { return none }
	defer { cached.drop() }
	snapshot := cached.get().result.get().snapshot()
	if image := snapshot.image {
		return FallbackImage{ image: image, rasterized_scale: cached.get().rasterized_scale }
	}
	return cached.get().clone_fallback()
}

pub type ZoomForOffset = fn (int) f32

pub fn (mut state MermaidState) update(parsed &[]ParsedDiagram, zoom_for_offset ZoomForOffset, entity &arc.Arc[MarkdownHandle], theme &MermaidTheme, mut host Host) ! {
	mut diagrams := parsed.clone()
	diagrams.sort(a.source_offset < b.source_offset)
	mut new_order := []DiagramContents{cap: diagrams.len}
	for diagram in diagrams { new_order << diagram.contents.clone() }
	for index, diagram in diagrams {
		key := diagram.contents.key()
		if key !in state.cache {
			fallback := state.get_fallback_image(index, new_order.len)
			// Duplicate contents share one entry; the first occurrence's zoom wins.
			zoom := zoom_for_offset(diagram.source_offset)
			cached := new_cached_diagram(diagram.contents.clone(), zoom, fallback, entity, theme, mut host)!
			state.cache[key] = cached
		}
	}
	mut remove := []string{}
	for key in state.cache.keys() {
		mut cached := state.cache[key] or { continue }
		defer { cached.drop() }
		mut keep := false
		for contents in new_order {
			if contents.key() == key {
				keep = true
				break
			}
		}
		if !keep {
			cached.get().drop_images(mut host)
			remove << key.clone()
		}
	}
	for key in remove { state.cache.delete(key) }
	state.order = new_order
}

pub fn (state &MermaidState) has_pending_render() bool {
	for key in state.cache.keys() {
		mut cached := state.cache[key] or { continue }
		defer { cached.drop() }
		if cached.get().result.get().snapshot().status == .pending { return true }
	}
	return false
}

// Natural (zoom 1.0) logical size recovered from any available raster.
pub fn (state &MermaidState) natural_size(contents &DiagramContents) ?Size {
	mut cached := state.cache[contents.key()] or { return none }
	defer { cached.drop() }
	snapshot := cached.get().result.get().snapshot()
	if image := snapshot.image {
		return mermaid_base_size(image.get(), cached.get().rasterized_scale)
	}
	if fallback := cached.get().fallback_image {
		return mermaid_base_size(fallback.image.get(), fallback.rasterized_scale)
	}
	return none
}

// Re-rasterize at exactly the displayed scale, reusing parsed SVG so neither
// Mermaid layout nor SVG parsing reruns. No-op at the target scale or without a parsed SVG.
pub fn (mut state MermaidState) rerasterize_diagram(contents &DiagramContents, zoom f32, entity &arc.Arc[MarkdownHandle], mut host Host) ! {
	key := contents.key()
	mut cached := state.cache[key] or { return }
	defer { cached.drop() }
	snapshot := cached.get().result.get().snapshot()
	parsed := snapshot.parsed or { return }
	if math.abs(cached.get().rasterized_scale - zoom) < 0.001 { return }
	// The old raster becomes the new fallback and must not be dropped here.
	// Drop the superseded fallback; if pending, keep its preceding fallback.
	mut fallback := cached.get().clone_fallback()
	if image := snapshot.image {
		if old := fallback { host.drop_image(old.image.clone()) }
		fallback = FallbackImage{ image: image, rasterized_scale: cached.get().rasterized_scale }
	}
	scale := f32(contents.scale) / 100 * zoom
	replacement := new_cached_from_parsed(parsed, scale, zoom, fallback, entity, mut host)!
	state.cache[key] = replacement
}

pub struct RenderJob {
	output       arc.Arc[RenderCell]
	cancelled    arc.Atomic[bool]
	entity       arc.Weak[MarkdownHandle]
	contents     ?DiagramContents
	parsed       ?arc.Arc[ParsedSvg]
	theme        MermaidTheme
	scale_factor f32
	fallback     ?FallbackImage
}

pub fn new_cached_diagram(contents DiagramContents, zoom f32, fallback ?FallbackImage, entity &arc.Arc[MarkdownHandle], theme &MermaidTheme, mut host Host) !arc.Arc[CachedMermaidDiagram] {
	result := new_render_cell(none)
	cancelled := arc.new_atomic(false)
	mut job_fallback := ?FallbackImage(none)
	mut cached_fallback := ?FallbackImage(none)
	if image := fallback {
		job_fallback = image.clone()
		cached_fallback = image
	}
	scale := f32(contents.scale) / 100 * zoom
	job := RenderJob{ output: result.clone(), cancelled: cancelled.clone(), entity: entity.downgrade(), contents: contents, theme: theme.clone(), scale_factor: scale, fallback: job_fallback }
	host.enqueue_render(job)!
	return arc.new(CachedMermaidDiagram{ result: result, fallback_image: cached_fallback, rasterized_scale: zoom, task: RenderTask{ cancelled: cancelled } })
}

pub fn new_cached_from_parsed(parsed arc.Arc[ParsedSvg], scale_factor f32, rasterized_scale f32, fallback ?FallbackImage, entity &arc.Arc[MarkdownHandle], mut host Host) !arc.Arc[CachedMermaidDiagram] {
	result := new_render_cell(parsed.clone())
	cancelled := arc.new_atomic(false)
	mut job_fallback := ?FallbackImage(none)
	mut cached_fallback := ?FallbackImage(none)
	if image := fallback {
		job_fallback = image.clone()
		cached_fallback = image
	}
	job := RenderJob{ output: result.clone(), cancelled: cancelled.clone(), entity: entity.downgrade(), parsed: parsed, scale_factor: scale_factor, fallback: job_fallback }
	host.enqueue_render(job)!
	return arc.new(CachedMermaidDiagram{ result: result, fallback_image: cached_fallback, rasterized_scale: rasterized_scale, task: RenderTask{ cancelled: cancelled } })
}

// Called by the host executor. The job owns its captured inputs and weak entity.
pub fn (job RenderJob) execute(mut host Host) {
	if job.cancelled.load() { return }
	tree := if existing := job.parsed {
		existing
	} else {
		contents := job.contents or {
			job.output.get().complete(none, none, 'missing diagram contents')
			return
		}
		svg := host.render_to_svg(&contents.contents, &job.theme) or {
			job.output.get().complete(none, none, err.msg())
			on_render_complete(&job, mut host)
			return
		}
		parsed := host.parse_svg(&svg) or {
			job.output.get().complete(none, none, err.msg())
			on_render_complete(&job, mut host)
			return
		}
		arc.new(parsed)
	}
	image := host.render_parsed(tree.get(), job.scale_factor) or {
		job.output.get().complete(none, none, err.msg())
		on_render_complete(&job, mut host)
		return
	}
	if job.cancelled.load() { return }
	job.output.get().complete(arc.new(image), tree, '')
	on_render_complete(&job, mut host)
}

pub fn on_render_complete(job &RenderJob, mut host Host) {
	if live := job.entity.upgrade() {
		// The fallback is no longer painted; release its GPU texture.
		if image := job.fallback { host.drop_image(image.image.clone()) }
		host.notify(live.get().id)
	}
}

pub fn (cached &CachedMermaidDiagram) drop_images(mut host Host) {
	snapshot := cached.result.get().snapshot()
	if image := snapshot.image { host.drop_image(image) }
	if fallback := cached.fallback_image { host.drop_image(fallback.image.clone()) }
}

pub struct PlayerColor {
pub:
	cursor     u32
	background u32
}

pub struct ThemeInputs implements IClone {
pub:
	light            bool
	font_family      string
	colors           map[string]u32
	players          []PlayerColor
	error_color      u32
	warning_color    u32
	git_branch_count int = 8
}

pub struct MermaidTheme implements IClone {
pub:
	dark_mode               bool
	font_family             string
	colors                  map[string]u32
	git_branch_colors       []u32
	git_branch_label_colors []u32
	accent_colors           []PlayerColor
}

pub fn build_mermaid_theme(input &ThemeInputs, mut host Host) MermaidTheme {
	mut branches := []u32{cap: input.git_branch_count}
	mut labels := []u32{cap: input.git_branch_count}
	for i in 0 .. input.git_branch_count {
		color := input.players[i % input.players.len].cursor
		branches << color
		labels << host.text_color_for_background(color)
	}
	mut colors := map[string]u32{}
	for target, source in {
		'background':            'editor_background'
		'primary_color':         'surface_background'
		'primary_text_color':    'text'
		'primary_border_color':  'border'
		'secondary_color':       'element_background'
		'tertiary_color':        'ghost_element_hover'
		'line_color':            'border'
		'text_color':            'text'
		'edge_label_background': 'editor_background'
		'cluster_background':    'panel_background'
		'cluster_border':        'border_variant'
		'note_background':       'surface_background'
		'note_border':           'border_variant'
		'actor_background':      'element_background'
		'actor_border':          'border'
		'activation_background': 'ghost_element_hover'
		'activation_border':     'border'
		'er_attr_bg_odd':        'surface_background'
		'er_attr_bg_even':       'element_background'
	} {
		colors[target] = input.colors[source]
	}
	colors['error_color'] = input.error_color
	colors['warning_color'] = input.warning_color
	return MermaidTheme{ dark_mode: !input.light, font_family: host.font_name_with_fallbacks(&input.font_family, 'system-ui'), colors: colors, git_branch_colors: branches, git_branch_label_colors: labels, accent_colors: input.players.clone() }
}

fn unicode_fields(text &string) []string {
	mut fields := []string{}
	mut field := ''
	for c in text.runes() {
		if utf8.is_space(c) {
			if field.len > 0 {
				fields << field.clone()
				field = ''
			}
		} else {
			field += c.str()
		}
	}
	if field.len > 0 { fields << field.clone() }
	return fields
}

pub fn parse_mermaid_info(info &string) ?u32 {
	parts := unicode_fields(info)
	if parts.len == 0 || parts[0] != 'mermaid' { return none }
	mut scale := u64(100)
	if parts.len > 1 { scale = strconv.parse_uint(parts[1], 10, 32) or { u64(100) } }
	return u32(math.min(math.max(scale, 10), 500))
}

// Deliberately block types for which custom CSS has not yet made text readable.
pub fn is_supported_diagram_type(source &string) bool {
	// If updating this list, also update the system prompt!
	prefixes := ['flowchart', 'graph', 'sequenceDiagram', 'classDiagram', 'stateDiagram',
		'stateDiagram-v2', 'erDiagram', 'gantt', 'pie', 'gitGraph', 'mindmap', 'timeline',
		'quadrantChart', 'xychart-beta', 'journey']
	parts := unicode_fields(source)
	if parts.len == 0 { return false }
	token := parts[0].to_lower()
	for prefix in prefixes { if prefix.to_lower() == token { return true } }
	return false
}

pub fn extract_mermaid_diagrams(source &string, events &[]MarkdownEvent) []ParsedDiagram {
	mut diagrams := map[int]ParsedDiagram{}
	for event in events {
		if !event.is_code_block_start || !event.fenced_closed { continue }
		scale := match event.kind {
			.fenced_lang { parse_mermaid_info(&event.info) or { continue } }
			.fenced_src {
				if os.file_ext(event.source_path) !in ['.mermaid', '.mmd'] { continue }
				u32(100)
			}
			else { continue }
		}
		raw := (*source)[event.content_range.start..event.content_range.end]
		contents := if raw.ends_with('\n') { raw[..raw.len - 1].clone() } else { raw.clone() }
		if !is_supported_diagram_type(&contents) { continue }
		diagrams[event.source_range.start] = ParsedDiagram{ source_offset: event.source_range.start, content_range: event.content_range, contents: DiagramContents{ contents: contents, scale: scale } }
	}
	mut offsets := diagrams.keys()
	offsets.sort()
	mut result := []ParsedDiagram{cap: offsets.len}
	for offset in offsets { result << diagrams[offset].clone() }
	return result
}

// Recover unfitted logical size from device pixels and raster scale. Mermaid SVG
// rasters use SMOOTH_SVG_SCALE_FACTOR, supplied by the renderer image adapter.
pub fn mermaid_base_size(image &RenderImage, rasterized_scale f32) Size {
	device_scale := image.smooth_svg_scale_factor * rasterized_scale
	return Size{f32(image.width) / device_scale, f32(image.height) / device_scale}
}

pub fn mermaid_display_size(base Size, scale f32) Size {
	return Size{base.width * scale, base.height * scale}
}

pub struct ScrollEvent {
pub:
	precise_pixels bool
	x              f32
	y              f32
	control        bool
	platform       bool
}

// Discrete notch magnitudes vary by device and clamp to one tick; precise pixel
// deltas contribute fractional ticks so trackpad gestures zoom smoothly.
pub fn mermaid_zoom_ticks(event ScrollEvent) f32 {
	delta := if event.precise_pixels { event.y / pixels_per_zoom_tick } else { event.y }
	return f32(math.min(math.max(delta, -1), 1))
}

pub struct ZoomCallback {
pub:
	id u64
}

pub enum ActionKind {
	zoom_scroll
	preview_tab
	code_tab
	reset_zoom
	copy_code
}

pub struct Action {
	entity        arc.Arc[MarkdownHandle]
	source_offset int
	kind          ActionKind
	on_zoom       ?ZoomCallback
	code          string
	element_id    string
}

pub fn on_mermaid_zoom_scroll(entity arc.Arc[MarkdownHandle], source_offset int, on_zoom ?ZoomCallback) Action {
	return Action{ entity: entity, source_offset: source_offset, on_zoom: on_zoom, kind: .zoom_scroll }
}

pub fn (action &Action) scroll(event ScrollEvent, mut host Host) {
	if !(event.control || event.platform) { return }
	ticks := mermaid_zoom_ticks(event)
	if ticks != 0 {
		id := action.entity.get().id
		old := host.zoom_level(id, action.source_offset)
		host.set_zoom_level(id, action.source_offset, old + ticks * mermaid_zoom_step)
		// A clamped no-op must not pause tail-following while at the bottom.
		if host.zoom_level(id, action.source_offset) != old {
			if callback := action.on_zoom { host.on_zoom(callback.id) }
		}
	}
	host.stop_propagation()
}

pub fn (action &Action) click(mut host Host) ! {
	id := action.entity.get().id
	match action.kind {
		.preview_tab, .code_tab {
			show_code := host.showing_code(id, action.source_offset)
			if show_code != (action.kind == .code_tab) {
				host.toggle_tab(id, action.source_offset)
				host.notify(id)
			}
		}
		.reset_zoom {
			old := host.zoom_level(id, action.source_offset)
			host.set_zoom_level(id, action.source_offset, 1)
			if host.zoom_level(id, action.source_offset) != old {
				if callback := action.on_zoom { host.on_zoom(callback.id) }
			}
		}
		.copy_code {
			host.insert_copied(id, &action.element_id)
			host.write_clipboard(action.code.clone())
			host.schedule_copy_reset(CopyReset{ entity: action.entity.downgrade(), element_id: action.element_id.clone() }, 2000)!
		}
		.zoom_scroll {}
	}
}

pub struct CopyReset {
	entity     arc.Weak[MarkdownHandle]
	element_id string
}

pub fn (reset CopyReset) run(mut host Host) {
	if entity := reset.entity.upgrade() {
		host.remove_copied(entity.get().id, &reset.element_id)
		host.notify(entity.get().id)
	}
}

pub enum CopyButtonVisibility {
	hidden
	visible
	on_hover
}

pub struct MarkdownStyle implements IClone {
pub:
	code_block        []string
	editor_background u32
}

// Typed GPUI element description. A native presenter consumes this owned tree;
// all source-local branching, event captures, dimensions and styles live here.
pub struct Element {
pub:
	kind       string
	id         string
	text       string
	styles     []string
	properties map[string]string
	image      ?arc.Arc[RenderImage]
	action     ?Action
	children   []Element
}

pub fn render_mermaid_code_view(contents &string) Element {
	return Element{ kind: 'div', styles: ['w_full'], children: [Element{ kind: 'styled_text', text: contents.clone() }] }
}

// Stable source-offset and scroll-handle identities retain horizontal position
// across raster swaps. Images keep their natural zoomed size rather than max_w_full.
pub fn mermaid_scroll_container(entity arc.Arc[MarkdownHandle], source_offset int, scroll_handle u64, on_zoom ?ZoomCallback, child Element) Element {
	// Restrict scrolling to its actual axis: plain vertical scrolling must pass
	// through to the parent; ctrl+vertical zoom must not move this container.
	return Element{
		kind:       'div'
		id:         'mermaid-diagram-body:${source_offset}'
		styles:     [
			'w_full',
			'overflow_x_scroll',
		]
		properties: {
			'track_scroll':            '${scroll_handle}'
			'restrict_scroll_to_axis': 'true'
		}
		action:     on_mermaid_zoom_scroll(entity, source_offset, on_zoom)
		children:   [child]
	}
}

pub fn with_mermaid_horizontal_scrollbar(source_offset int, scroll_handle u64, body Element, background u32) Element {
	// Always-visible scrollbar is drawn only when content actually overflows.
	return Element{
		kind:       'div'
		styles:     ['w_full']
		properties: {
			'scrollbar_id':     'mermaid-diagram-scrollbar:${source_offset}'
			'scrollbars':       'always_visible_horizontal'
			'track_scroll':     '${scroll_handle}'
			'track_background': '${background}'
			'notify_content':   'true'
		}
		children:   [body]
	}
}

pub fn render_mermaid_tab_header(source_offset int, showing_code bool, entity arc.Arc[MarkdownHandle]) Element {
	id := entity.get().id
	return Element{
		kind:     'h_flex'
		styles:   ['gap_0p5', 'mb_2p5']
		children: [
			Element{
				kind:       'button'
				id:         'mermaid-tab-preview:${id}:${source_offset}'
				text:       'Preview'
				styles:     [
					'label_small',
					'selected_tinted_accent',
				]
				properties: {
					'selected': '${!showing_code}'
				}
				action:     Action{ entity: entity.clone(), source_offset: source_offset, kind: .preview_tab }
			},
			Element{
				kind:       'button'
				id:         'mermaid-tab-code:${id}:${source_offset}'
				text:       'Code'
				styles:     [
					'label_small',
					'selected_tinted_accent',
				]
				properties: {
					'selected': '${showing_code}'
				}
				action:     Action{ entity: entity, source_offset: source_offset, kind: .code_tab }
			},
		]
	}
}

// Optional Zoom NNN% and reset at the top-right, followed by hover-revealed copy.
pub fn render_mermaid_overlay_controls(source_offset int, code string, zoom ?f32, entity arc.Arc[MarkdownHandle], on_zoom ?ZoomCallback) Element {
	mut children := []Element{}
	if level := zoom {
		children << render_mermaid_zoom_indicator(source_offset, level, entity.clone(), on_zoom)
	}
	children << render_mermaid_copy_button(source_offset, code, entity)
	return Element{ kind: 'h_flex', styles: ['absolute', 'top_1', 'right_1', 'gap_0p5'], children: children }
}

// The readout doubles as an affordance that zoom can be reset to natural size.
pub fn render_mermaid_zoom_indicator(source_offset int, zoom f32, entity arc.Arc[MarkdownHandle], on_zoom ?ZoomCallback) Element {
	percentage := int(math.round(zoom * 100))
	return Element{
		kind:     'h_flex'
		styles:   ['gap_0p5']
		children: [
			Element{ kind: 'label', text: 'Zoom ${percentage}%', styles: ['small', 'muted'] },
			Element{
				kind:       'icon_button'
				id:         'mermaid-zoom-reset:${source_offset}'
				styles:     ['icon_small', 'icon_muted']
				properties: {
					'icon':    'RotateCcw'
					'tooltip': 'Reset Zoom'
				}
				action:     Action{ entity: entity, source_offset: source_offset, kind: .reset_zoom, on_zoom: on_zoom }
			},
		]
	}
}

pub fn render_mermaid_copy_button(source_offset int, code string, entity arc.Arc[MarkdownHandle]) Element {
	id := 'copy-mermaid-code:${entity.get().id}:${source_offset}'
	return Element{
		kind:       'copy_button'
		id:         id.clone()
		text:       code.clone()
		properties: {
			'visible_on_hover': 'code_block'
		}
		action:     Action{ entity: entity, source_offset: source_offset, kind: .copy_code, code: code, element_id: id }
	}
}

fn image_body(image arc.Arc[RenderImage], rasterized_scale f32, zoom f32, entity &arc.Arc[MarkdownHandle], source_offset int, on_zoom ?ZoomCallback, style &MarkdownStyle, fallback bool, mut host Host) Element {
	base := mermaid_base_size(image.get(), rasterized_scale)
	display := mermaid_display_size(base, zoom)
	child := Element{
		kind:       'image'
		image:      image
		properties: {
			'width':        '${display.width}'
			'height':       '${display.height}'
			'load_failure': if fallback {
				'Failed to load mermaid diagram'
			} else {
				'Failed to Load Mermaid Diagram'
			}
		}
	}
	scroll := host.scroll_handle(entity.get().id, source_offset)
	body := mermaid_scroll_container(entity.clone(), source_offset, scroll, on_zoom, child)
	return with_mermaid_horizontal_scrollbar(source_offset, scroll, body, style.editor_background)
}

pub fn render_mermaid_diagram(parsed &ParsedDiagram, state &MermaidState, style &MarkdownStyle, entity arc.Arc[MarkdownHandle], source_offset int, showing_code bool, zoom f32, copy_visibility CopyButtonVisibility, on_zoom ?ZoomCallback, mut host Host) Element {
	interactive := copy_visibility != .hidden
	mut children := []Element{}
	mut status := RenderStatus.pending
	mut image := ?arc.Arc[RenderImage](none)
	mut fallback := ?FallbackImage(none)
	mut rasterized_scale := f32(1)
	if parsed.contents.key() in state.cache {
		mut cached := state.cache[parsed.contents.key()] or { panic('missing cache entry') }
		defer { cached.drop() }
		snapshot := cached.get().result.get().snapshot()
		status = snapshot.status
		image = snapshot.image
		fallback = cached.get().clone_fallback()
		rasterized_scale = cached.get().rasterized_scale
	}
	mut overlay_zoom := ?f32(none)
	match status {
		.success {
			if interactive {
				children << render_mermaid_tab_header(source_offset, showing_code, entity.clone())
			}
			if showing_code {
				children << render_mermaid_code_view(&parsed.contents.contents)
			} else if rendered := image {
				children << image_body(rendered, rasterized_scale, zoom, &entity, source_offset, on_zoom, style, false, mut host)
			}
			if !showing_code && zoom != 1 { overlay_zoom = zoom }
		}
		.failure {
			// Render failed: show source without tabs.
			children << render_mermaid_code_view(&parsed.contents.contents)
		}
		.pending {
			// Still rendering.
			if previous := fallback {
				if interactive {
					children << render_mermaid_tab_header(source_offset, showing_code, entity.clone())
				}
				// Keep the prior raster static at its new size: no flashing during swaps.
				children << image_body(previous.image.clone(), previous.rasterized_scale, zoom, &entity, source_offset, on_zoom, style, true, mut host)
				if zoom != 1 { overlay_zoom = zoom }
			} else {
				// No fallback: show source so the user has something to look at.
				children << render_mermaid_code_view(&parsed.contents.contents)
				children << Element{
					kind:     'div'
					styles:   ['absolute', 'top_1', 'right_2']
					children: [Element{
						kind:       'label'
						text:       'Rendering...'
						styles:     [
							'x_small',
							'muted',
						]
						properties: {
							'animation_id': 'mermaid-loading-pulse'
							'duration_ms':  '2000'
							'repeat':       'true'
							'easing':       'pulsating_between'
							'alpha_min':    '0.4'
							'alpha_max':    '0.8'
						}
					}]
				}
			}
		}
	}
	if interactive {
		children << render_mermaid_overlay_controls(source_offset, parsed.contents.contents.clone(), overlay_zoom, entity, on_zoom)
	}
	mut styles := ['relative', 'w_full', 'rounded_lg']
	styles << style.code_block
	return Element{
		kind:       'div'
		styles:     styles
		properties: {
			'group': 'code_block'
		}
		children:   children
	}
}

// Missing other-module/native APIs are explicit adapters, not substituted logic.
pub interface Host {
mut:
	enqueue_render(job RenderJob) !
	render_to_svg(contents &string, theme &MermaidTheme) !string
	parse_svg(svg &string) !ParsedSvg
	render_parsed(svg &ParsedSvg, scale f32) !RenderImage
	drop_image(image arc.Arc[RenderImage])
	notify(entity u64)
	text_color_for_background(color u32) u32
	font_name_with_fallbacks(family &string, fallback string) string
	zoom_level(entity u64, source_offset int) f32
	set_zoom_level(entity u64, source_offset int, zoom f32)
	on_zoom(callback u64)
	stop_propagation()
	showing_code(entity u64, source_offset int) bool
	toggle_tab(entity u64, source_offset int)
	insert_copied(entity u64, id &string)
	remove_copied(entity u64, id &string)
	write_clipboard(code string)
	schedule_copy_reset(reset CopyReset, delay_ms u64) !
	scroll_handle(entity u64, source_offset int) u64
}

pub struct MissingHost {}

fn (mut h MissingHost) enqueue_render(_ RenderJob) ! {
	return error('dependency unavailable: gpui executor')
}

fn (mut h MissingHost) render_to_svg(_ &string, _ &MermaidTheme) !string {
	return error('dependency unavailable: mermaid_render.render_to_svg')
}

fn (mut h MissingHost) parse_svg(_ &string) !ParsedSvg {
	return error('dependency unavailable: SvgRenderer.parse_svg')
}

fn (mut h MissingHost) render_parsed(_ &ParsedSvg, _ f32) !RenderImage {
	return error('dependency unavailable: SvgRenderer.render_parsed')
}

fn (mut h MissingHost) drop_image(_ arc.Arc[RenderImage]) {
	panic('dependency unavailable: App.drop_image')
}

fn (mut h MissingHost) notify(_ u64) { panic('dependency unavailable: Context.notify') }

fn (mut h MissingHost) text_color_for_background(_ u32) u32 {
	panic('dependency unavailable: mermaid_render.text_color_for_background')
}

fn (mut h MissingHost) font_name_with_fallbacks(_ &string, _ string) string {
	panic('dependency unavailable: gpui.font_name_with_fallbacks')
}

fn (mut h MissingHost) zoom_level(_ u64, _ int) f32 {
	panic('dependency unavailable: Markdown.mermaid_zoom_level')
}

fn (mut h MissingHost) set_zoom_level(_ u64, _ int, _ f32) {
	panic('dependency unavailable: Markdown.set_mermaid_zoom_level')
}

fn (mut h MissingHost) on_zoom(_ u64) { panic('dependency unavailable: MermaidZoomCallback') }

fn (mut h MissingHost) stop_propagation() { panic('dependency unavailable: App.stop_propagation') }

fn (mut h MissingHost) showing_code(_ u64, _ int) bool {
	panic('dependency unavailable: Markdown.is_mermaid_showing_code')
}

fn (mut h MissingHost) toggle_tab(_ u64, _ int) {
	panic('dependency unavailable: Markdown.toggle_mermaid_tab')
}

fn (mut h MissingHost) insert_copied(_ u64, _ &string) {
	panic('dependency unavailable: Markdown.copied_code_blocks.insert')
}

fn (mut h MissingHost) remove_copied(_ u64, _ &string) {
	panic('dependency unavailable: Markdown.copied_code_blocks.remove')
}

fn (mut h MissingHost) write_clipboard(_ string) {
	panic('dependency unavailable: App.write_to_clipboard')
}

fn (mut h MissingHost) schedule_copy_reset(_ CopyReset, _ u64) ! {
	return error('dependency unavailable: gpui timer')
}

fn (mut h MissingHost) scroll_handle(_ u64, _ int) u64 {
	panic('dependency unavailable: Markdown.mermaid_scroll_handle')
}
