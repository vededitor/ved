// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed crates/editor/src/display_map/block_map.rs.
module blockmap

import modules.text.multibuffer
import sync.arc

pub enum PlacementKind {
	above
	below
	near
	replace
}

pub struct BlockPlacement[T] implements IClone {
pub:
	kind  PlacementKind
	first T
	last  T
}

pub struct BlockPlacementRef[T, 'a] {
pub:
	kind  PlacementKind
	first &'a T
	last  &'a T
}

pub fn (placement &'a BlockPlacement[T]) start['a]() &'a T { return &placement.first }

pub fn (placement &'a BlockPlacement[T]) end['a]() &'a T {
	if placement.kind == .replace { return &placement.last }
	return &placement.first
}

pub fn (placement &'a BlockPlacement[T]) as_ref['a]() BlockPlacementRef[T, 'a] {
	return BlockPlacementRef[T, 'a]{ kind: placement.kind, first: placement.start(), last: placement.end() }
}

pub fn (placement BlockPlacement[T]) map[R](f fn (T) R) BlockPlacement[R] {
	if placement.kind == .replace {
		return BlockPlacement[R]{ kind: placement.kind, first: f(placement.first), last: f(placement.last) }
	}
	return BlockPlacement[R]{ kind: placement.kind, first: f(placement.first) }
}

pub fn (placement &BlockPlacement[T]) tie_break() int {
	return match placement.kind {
		.replace { 0 }
		.above { 1 }
		.near { 2 }
		.below { 3 }
	}
}

pub struct WrapPoint {
pub mut:
	row    int
	column int
}

pub struct BlockPoint {
pub mut:
	row    int
	column int
}

pub struct BlockRow {
pub mut:
	value int
}

pub struct WrapRow {
pub mut:
	value int
}

pub struct CustomBlockId {
pub:
	value u64
}

pub struct SpacerId {
pub:
	value u64
}

pub struct RowRange {
pub mut:
	start int
	end   int
}

pub struct RowEdit {
pub mut:
	old RowRange
	new RowRange
}

pub struct PointEdit {
pub:
	old multibuffer.PointRange
	new multibuffer.PointRange
}

pub fn block_point(row BlockRow, column int) BlockPoint {
	return BlockPoint{ row: row.value, column: column }
}

pub fn (point BlockPoint) block_row() BlockRow { return BlockRow{point.row} }

pub fn (point BlockPoint) point() multibuffer.Point {
	return multibuffer.Point{ row: point.row, column: point.column }
}

pub fn (row BlockRow) add(delta int) BlockRow { return BlockRow{row.value + delta} }

pub fn (row BlockRow) sub(other BlockRow) int { return row.value - other.value }

pub fn (row BlockRow) saturating_sub(delta int) BlockRow {
	return BlockRow{max(0, row.value - delta)}
}

pub fn (row WrapRow) add(delta int) WrapRow { return WrapRow{row.value + delta} }

pub fn (row WrapRow) sub(other WrapRow) int { return row.value - other.value }

pub fn (mut row WrapRow) add_summary(summary &TransformSummary) { row.value += summary.input_rows }

pub fn (mut row BlockRow) add_summary(summary &TransformSummary) {
	row.value += summary.output_rows
}

pub fn zero_wrap_row() WrapRow { return WrapRow{} }

pub fn zero_block_row() BlockRow { return BlockRow{} }

pub enum BlockStyle {
	fixed
	flex
	spacer
	sticky
}

pub enum BlockKind {
	custom
	folded_buffer
	excerpt_boundary
	buffer_header
	spacer
}

pub enum BlockIdKind {
	custom
	excerpt_boundary
	folded_buffer
	spacer
}

pub struct BlockId {
pub:
	kind   BlockIdKind
	value  u64
	anchor multibuffer.Anchor
}

pub fn (id CustomBlockId) element_id() string { return id.value.str() }

pub fn (id BlockId) element_id() string {
	return match id.kind {
		.custom { 'Block:${id.value}' }
		.folded_buffer { 'FoldedBuffer:${id.value}' }
		.spacer { 'Spacer:${id.value}' }
		.excerpt_boundary {
			'Anchor:${id.anchor.path}:${id.anchor.text_anchor.buffer_id}:${id.anchor.text_anchor.offset}:${id.anchor.text_anchor.version}'
		}
	}
}

pub fn (id BlockId) str() string {
	return match id.kind {
		.custom { 'Block(${id.value})' }
		.folded_buffer { 'FoldedBuffer(${id.value})' }
		.spacer { 'Spacer(${id.value})' }
		.excerpt_boundary { 'ExcerptBoundary(${id.anchor})' }
	}
}

pub struct GutterDimensions {
pub:
	width  f32
	margin f32
}

pub struct EditorMargins {
pub:
	gutter         GutterDimensions
	right          f32
	extended_right f32
}

pub struct EditorStyle implements IClone {
pub:
	theme_id string
}

// Native App/Window are explicit host handles. A renderer receives a scoped borrow,
// and the host callback must not retain it beyond the call.
pub struct App {
pub:
	spacer_adapter RenderCallback = missing_renderer
pub mut:
	events []string
}

pub struct Window {
pub mut:
	events []string
}

pub struct Element implements IClone {
pub:
	kind string
	id   string
}

pub struct BlockContext['a, 'b] {
pub mut:
	window &'a Window
	app    &'b App
pub:
	anchor_x             f32
	max_width            f32
	margins              &'b EditorMargins
	em_width             f32
	line_height          f32
	block_id             BlockId
	height               int
	selected             bool
	editor_style         &'b EditorStyle
	indent_guide_padding f32
}

pub fn (context &BlockContext['a, 'b]) app_ref['a, 'b]() &'b App { return context.app }

// Rust Arc<Mutex<RenderBlock>> is a shared, locked slot containing an owning Arc.
// Replacing a renderer is visible to older CustomBlock/snapshot Arc owners.
pub type RenderCallback = fn (u64, mut Window, mut App, RenderInput) !Element

pub struct RenderInput implements IClone {
pub:
	anchor_x             f32
	max_width            f32
	margins              EditorMargins
	em_width             f32
	line_height          f32
	block_id             BlockId
	height               int
	selected             bool
	indent_guide_padding f32
	editor_style         EditorStyle
}

pub struct RenderResource implements Drop {
pub:
	id         u64
	callback   RenderCallback = missing_renderer
	on_release ?fn (u64)
}

@[markused]
fn (mut resource RenderResource) drop() {
	if release := resource.on_release { release(resource.id) }
}

pub struct RenderBlock implements IClone {
mut:
	resource arc.Arc[RenderResource]
}

pub fn new_renderer(resource RenderResource) RenderBlock {
	return RenderBlock{ resource: arc.new(resource) }
}

pub fn (renderer &RenderBlock) clone() RenderBlock {
	return RenderBlock{ resource: renderer.resource.clone() }
}

pub fn (renderer &RenderBlock) strong_count() u64 { return renderer.resource.strong_count() }

fn missing_renderer(_ u64, mut _ Window, mut _ App, _ RenderInput) !Element {
	return error('blockmap: missing native RenderBlock adapter')
}

fn empty_renderer(_ u64, mut _ Window, mut _ App, _ RenderInput) !Element {
	return Element{ kind: 'empty' }
}

fn spacer_renderer(id u64, mut window Window, mut app App, input RenderInput) !Element {
	callback := app.spacer_adapter
	return callback(id, mut window, mut app, input)
}

struct RenderState {
mut:
	renderer RenderBlock
}

struct RenderSlot implements Drop {
mut:
	state shared RenderState
}

@[markused]
fn (mut slot RenderSlot) drop() {
	lock slot.state {
		slot.state.renderer.resource.drop()
	}
}

pub struct CustomBlock {
pub:
	id          u64
	placement   BlockPlacement[multibuffer.Anchor]
	height      ?int
	block_style BlockStyle
	priority    u64
	renderer    arc.Arc[RenderSlot]
}

pub struct BlockProperties implements IClone {
pub:
	placement BlockPlacement[multibuffer.Anchor]
	// None if the block takes up no space (e.g. a horizontal line).
	height   ?int
	style    BlockStyle
	render   RenderBlock
	priority u64
}

pub fn (properties &BlockProperties) debug() string {
	return 'BlockProperties { placement: ${properties.placement}, height: ${properties.height}, style: ${properties.style} }'
}

pub struct Block implements IClone {
pub:
	kind         BlockKind
	custom       ?arc.Arc[CustomBlock]
	excerpt      multibuffer.ExcerptBoundaryInfo
	block_height int
	spacer_id    u64
	is_below     bool
}

pub fn (block &Block) id() BlockId {
	return match block.kind {
		.custom {
			owner := block.custom or { panic('custom block payload missing') }
			BlockId{ kind: .custom, value: owner.get().id }
		}
		.folded_buffer { BlockId{ kind: .folded_buffer, value: block.excerpt.buffer_id() } }
		.excerpt_boundary, .buffer_header {
			BlockId{ kind: .excerpt_boundary, anchor: block.excerpt.start_anchor }
		}
		.spacer { BlockId{ kind: .spacer, value: block.spacer_id } }
	}
}

pub fn (block &Block) has_height() bool {
	if owner := block.custom { return owner.get().height != none }
	return true
}

pub fn (block &Block) height() int {
	if owner := block.custom { return owner.get().height or { 0 } }
	return block.block_height
}

pub fn (block &Block) style() BlockStyle {
	if owner := block.custom { return owner.get().block_style }
	return if block.kind == .spacer { .spacer } else { .sticky }
}

pub fn (block &Block) place_above() bool {
	if owner := block.custom { return owner.get().placement.kind == .above }
	return block.kind in [.excerpt_boundary, .buffer_header] || (block.kind == .spacer && !block.is_below)
}

pub fn (block &Block) place_near() bool {
	if owner := block.custom { return owner.get().placement.kind == .near }
	return false
}

pub fn (block &Block) place_below() bool {
	if owner := block.custom { return owner.get().placement.kind in [.below, .near] }
	return block.kind == .spacer && block.is_below
}

pub fn (block &Block) is_replacement() bool {
	if owner := block.custom { return owner.get().placement.kind == .replace }
	return block.kind == .folded_buffer
}

pub fn (block &Block) is_header() bool {
	return block.kind in [.folded_buffer, .excerpt_boundary, .buffer_header]
}

pub fn (block &Block) is_buffer_header() bool {
	return block.kind in [.folded_buffer, .buffer_header]
}

pub fn (block &Block) debug() string {
	return '${block.kind} { id: ${block.id()}, height: ${block.height()} }'
}

pub struct TransformSummary {
pub mut:
	input_rows             int
	output_rows            int
	longest_row            int
	longest_row_chars      int
	has_replacement_blocks bool
}

pub fn zero_summary() TransformSummary { return TransformSummary{} }

pub fn (mut total TransformSummary) add_summary(part &TransformSummary) {
	if part.longest_row_chars > total.longest_row_chars {
		total.longest_row = total.output_rows + part.longest_row
		total.longest_row_chars = part.longest_row_chars
	}
	total.input_rows += part.input_rows
	total.output_rows += part.output_rows
	total.has_replacement_blocks = total.has_replacement_blocks || part.has_replacement_blocks
}

@[heap]
pub struct Transform implements IClone {
pub mut:
	summary_data TransformSummary
	// None means the transform is isomorphic and passes wrap rows through.
	block ?Block
}

pub fn (transform &Transform) summary() TransformSummary {
	mut result := transform.summary_data
	if block := transform.block { result.has_replacement_blocks = block.is_replacement() }
	return result
}

@[heap]
struct PlacedBlock implements IClone {
mut:
	placement BlockPlacement[int]
	block     Block
}

@[heap]
pub struct BlockSnapshot implements IClone {
pub:
	wrap_snapshot                 WrapSnapshot
	transforms                    []Transform
	custom_blocks_by_id           map[u64]arc.Arc[CustomBlock]
	buffer_header_height          int
	excerpt_header_height         int
	buffers_with_disabled_headers map[u64]bool
}

@[heap]
pub struct BlockMap {
mut:
	wrap_snapshot                 WrapSnapshot
	next_block_id                 arc.Atomic[u64]
	custom_blocks                 []arc.Arc[CustomBlock]
	custom_blocks_by_id           map[u64]arc.Arc[CustomBlock]
	transforms                    []Transform
	buffer_header_height          int
	excerpt_header_height         int
	folded_buffers                map[u64]bool
	buffers_with_disabled_headers map[u64]bool
	deferred_edits                []RowEdit
}

pub struct BlockMapReader['a] {
pub:
	blocks &'a []arc.Arc[CustomBlock]
pub mut:
	snapshot BlockSnapshot
}

pub struct BlockPointCursor['a] {
	snapshot &'a BlockSnapshot
mut:
	index        int
	input_start  int
	output_start int
	did_seek     bool
}

pub struct LocatedBlock['a] {
pub:
	row       int
	transform &'a Transform
}

pub struct StickyHeaderExcerpt['a] {
	transform &'a Transform
}

pub struct BlockRows['a] {
	snapshot &'a BlockSnapshot
mut:
	output_row int
}

pub struct BlockChunks['a] {
	snapshot &'a BlockSnapshot
mut:
	index               int
	input_start         int
	output_start        int
	output_row          int
	max_output_row      int
	line_count_overflow int
	input_chunks        []multibuffer.Chunk
	chunk_index         int
	input_chunk         multibuffer.Chunk
	masked              bool
	language_aware      multibuffer.LanguageAwareStyling
	highlights          &'a Highlights
}

// Read an optional payload through an immutable receiver. The returned value
// explicitly clones its Arc, so a mutable cursor cannot consume the snapshot's
// stored Option while inspecting it.
fn (transform &Transform) block_copy() ?Block {
	if block := transform.block { return block.clone() }
	return none
}

// Wrapping the consumed Rust renderer map makes ownership explicit even when
// individual values are read through borrowed map lookups.
pub struct RenderReplacements implements Owned {
pub mut:
	values map[u64]RenderBlock
}

fn (replacements &RenderReplacements) copy_renderer(id u64) ?RenderBlock {
	if renderer := replacements.values[id] { return renderer.clone() }
	return none
}
