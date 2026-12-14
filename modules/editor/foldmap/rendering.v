// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

import sync.arc
import modules.text.textrope

pub enum ElementKind {
	empty
	native
}

pub struct Element implements Owned, Drop {
pub:
	kind   ElementKind
	owners []Resource
}

@[markused]
pub fn (mut element Element) drop() {
	element.owners.clear()
	unsafe { element.owners.free() }
}

pub struct FoldRenderData implements Owned, Drop {
pub:
	resource Resource
	call     fn (&NativeResource, FoldId, AnchorRange, &NativeResource) !Element = render_empty
}

fn render_empty(_ &NativeResource, _ FoldId, _ AnchorRange, _ &NativeResource) !Element {
	return Element{ kind: .empty }
}

@[markused]
pub fn (mut data FoldRenderData) drop() { data.resource.drop() }

pub struct FoldRenderFunction implements Owned, IClone, Drop {
mut:
	owner arc.Arc[FoldRenderData] = arc.new(FoldRenderData{})
}

pub fn new_fold_renderer(data FoldRenderData) FoldRenderFunction {
	return FoldRenderFunction{ owner: arc.new(data) }
}

pub fn (render &FoldRenderFunction) clone() FoldRenderFunction {
	return FoldRenderFunction{ owner: render.owner.clone() }
}

@[markused]
pub fn (mut render FoldRenderFunction) drop() { render.owner.drop() }

pub fn (render &FoldRenderFunction) strong_count() u64 { return render.owner.strong_count() }

pub fn (render &FoldRenderFunction) same_callback(other &FoldRenderFunction) bool {
	return arc.ptr_eq(&render.owner, &other.owner)
}

pub struct PlaceholderOptions implements Owned {
pub:
	constrain_width bool = true
	merge_adjacent  bool = true
	type_tag        ?u64
	// Zero means None; one value preserves Some("") as distinct from None.
	collapsed_texts []string
}

pub struct FoldPlaceholder implements Owned, IClone, Drop {
pub:
	constrain_width bool = true
	merge_adjacent  bool = true
	type_tag        ?u64
mut:
	render          FoldRenderFunction
	collapsed_texts []string
}

pub fn default_placeholder() FoldPlaceholder { return FoldPlaceholder{} }

pub fn new_placeholder(renderer FoldRenderFunction, options PlaceholderOptions) FoldPlaceholder {
	assert options.collapsed_texts.len <= 1
	return FoldPlaceholder{ render: renderer, constrain_width: options.constrain_width, merge_adjacent: options.merge_adjacent, type_tag: options.type_tag, collapsed_texts: options.collapsed_texts.clone() }
}

pub fn (placeholder &FoldPlaceholder) clone() FoldPlaceholder {
	return FoldPlaceholder{ render: placeholder.render.clone(), constrain_width: placeholder.constrain_width, merge_adjacent: placeholder.merge_adjacent, type_tag: placeholder.type_tag, collapsed_texts: placeholder.collapsed_texts.clone() }
}

@[markused]
pub fn (mut placeholder FoldPlaceholder) drop() {
	placeholder.render.drop()
	placeholder.collapsed_texts.clear()
	unsafe { placeholder.collapsed_texts.free() }
}

pub fn (placeholder &FoldPlaceholder) eq(other &FoldPlaceholder) bool {
	return placeholder.render.same_callback(&other.render) && placeholder.constrain_width == other.constrain_width && placeholder.collapsed_texts == other.collapsed_texts
}

pub fn (placeholder &FoldPlaceholder) collapsed_text_clone() ?string {
	if placeholder.collapsed_texts.len == 0 { return none }
	return placeholder.collapsed_texts[0].clone()
}

pub fn (placeholder &FoldPlaceholder) debug_string() string {
	mut collapsed := 'None'.to_owned()
	if placeholder.collapsed_texts.len != 0 {
		mut rope := textrope.rope_from_str(&placeholder.collapsed_texts[0])
		collapsed = 'Some(${rope.debug_string()})'
		rope.drop()
	}
	return 'FoldPlaceholder { constrain_width: ${placeholder.constrain_width}, collapsed_text: ${collapsed} }'
}

pub struct Font implements Owned, IClone {
pub:
	family    string
	features  []string
	fallbacks []string
	weight    int
	italic    bool
	// Optional native font descriptors retain all host-specific font attributes.
	owners []Resource
}

pub struct Theme implements Owned, IClone {
pub:
	buffer_font       Font
	text_placeholder  u64
	background        u64
	hover_background  u64
	active_background u64
}

pub struct FoldElement implements Owned, IClone {
pub:
	id                u64
	font              Font
	text_color        u64
	background        u64
	hover_background  u64
	active_background u64
	rounded_xs        bool
	size_full         bool
}

pub struct ThemeService implements Owned, Drop {
pub:
	resource Resource
	read     fn (&NativeResource, &NativeResource) !Theme = missing_theme
}

@[markused]
pub fn (mut service ThemeService) drop() { service.resource.drop() }

fn missing_theme(_ &NativeResource, _ &NativeResource) !Theme {
	return error('foldmap: ThemeSettings and GPUI active theme are unavailable')
}

pub fn fold_element(id FoldId, app &Resource, service &ThemeService) !FoldElement {
	theme := service.read(service.resource.get(), app.get())!
	return FoldElement{ id: id.element_id(), font: theme.buffer_font.clone(), text_color: theme.text_placeholder, background: theme.background, hover_background: theme.hover_background, active_background: theme.active_background, rounded_xs: true, size_full: true }
}

pub struct ChunkRendererContext implements Owned, IClone, Drop {
mut:
	window  Resource
	context Resource
pub:
	max_width f32
}

pub fn new_chunk_renderer_context(window &Resource, app &Resource, max_width f32) ChunkRendererContext {
	return ChunkRendererContext{ window: window.clone(), context: app.clone(), max_width: max_width }
}

pub fn (cx &ChunkRendererContext) clone() ChunkRendererContext {
	return new_chunk_renderer_context(&cx.window, &cx.context, cx.max_width)
}

@[markused]
pub fn (mut cx ChunkRendererContext) drop() {
	cx.window.drop()
	cx.context.drop()
}

pub fn (cx &'a ChunkRendererContext) deref['a]() &'a Resource { return &cx.context }

pub fn (mut cx ChunkRendererContext) deref_mut() &Resource { return &cx.context }

pub struct RendererCapture implements Owned, Drop {
	fold_callbacks []FoldRenderFunction
	native_owners  []Resource
	fold_id        FoldId
	range          AnchorRange
	native_call    fn (&NativeResource, &NativeResource, &NativeResource, f32) !Element = missing_render
}

fn missing_render(_ &NativeResource, _ &NativeResource, _ &NativeResource, _ f32) !Element {
	return error('foldmap: inlay element renderer is unavailable')
}

@[markused]
fn (mut capture RendererCapture) drop() {
	capture.fold_callbacks.clear()
	capture.native_owners.clear()
	unsafe {
		capture.fold_callbacks.free()
		capture.native_owners.free()
	}
}

pub struct ChunkRenderer implements Owned, IClone, Drop {
pub:
	id              ChunkRendererId
	constrain_width bool
	measured_width  ?f32
mut:
	capture arc.Arc[RendererCapture] = arc.new(RendererCapture{})
}

fn fold_chunk_renderer(fold &Fold, width ?f32) ChunkRenderer {
	return ChunkRenderer{ id: ChunkRendererId{ kind: .fold, value: fold.id.value }, constrain_width: fold.placeholder.constrain_width, measured_width: width, capture: arc.new(RendererCapture{ fold_callbacks: [fold.placeholder.render.clone()], fold_id: fold.id, range: fold.range.range }) }
}

pub fn native_chunk_renderer(id ChunkRendererId, owner Resource, callback fn (&NativeResource, &NativeResource, &NativeResource, f32) !Element, constrain_width bool, width ?f32) ChunkRenderer {
	return ChunkRenderer{ id: id, constrain_width: constrain_width, measured_width: width, capture: arc.new(RendererCapture{ native_owners: [owner], native_call: callback }) }
}

pub fn (renderer &ChunkRenderer) clone() ChunkRenderer {
	return ChunkRenderer{ id: renderer.id, constrain_width: renderer.constrain_width, measured_width: renderer.measured_width, capture: renderer.capture.clone() }
}

@[markused]
pub fn (mut renderer ChunkRenderer) drop() { renderer.capture.drop() }

pub fn (renderer &ChunkRenderer) debug_string() string {
	return 'ChunkRenderer { constrain_width: ${renderer.constrain_width} }'
}

pub fn (renderer &ChunkRenderer) render(cx &ChunkRendererContext) !Element {
	data := renderer.capture.get()
	if data.fold_callbacks.len != 0 {
		callback := data.fold_callbacks[0].owner.get()
		return callback.call(callback.resource.get(), data.fold_id, data.range, cx.context.get())
	}
	if data.native_owners.len == 0 { return error('foldmap: unconnected chunk renderer') }
	return data.native_call(data.native_owners[0].get(), cx.window.get(), cx.context.get(), cx.max_width)
}
