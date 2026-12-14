// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/gpui/src/taffy.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuitaffy

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct KnownSize {
pub:
	width  ?f32
	height ?f32
}

pub enum SpaceKind {
	min_content
	max_content
	definite
}

pub struct AvailableSpace {
pub:
	kind   SpaceKind
	pixels f32
}

pub struct SpaceSize {
pub:
	width  AvailableSpace
	height AvailableSpace
}

pub enum LengthKind {
	auto
	pixels
	rems
	fraction
}

pub struct Length {
pub:
	kind  LengthKind
	value f32
}

pub struct LengthSize {
pub:
	width  Length
	height Length
}

pub struct LengthEdges {
pub:
	top    Length
	right  Length
	bottom Length
	left   Length
}

pub enum GridMinimum {
	zero
	min_content
	max_content
}

pub struct GridTemplate {
pub:
	repeat   u16
	min_size GridMinimum
}

pub enum PlacementKind {
	auto
	line
	span
}

pub struct GridPlacement {
pub:
	kind  PlacementKind
	value int
}

pub struct GridLine {
pub:
	start GridPlacement
	end   GridPlacement
}

pub struct GridLocation {
pub:
	row    GridLine
	column GridLine
}

pub enum Display {
	flex
	grid
	block
	none
}

pub enum Overflow {
	visible
	hidden
	scroll
	clip
}

pub enum Position {
	relative
	absolute
}

pub enum Alignment {
	normal
	start
	end
	flex_start
	flex_end
	center
	stretch
	baseline
	space_between
	space_around
	space_evenly
}

pub enum FlexDirection {
	row
	column
	row_reverse
	column_reverse
}

pub enum FlexWrap {
	no_wrap
	wrap
	wrap_reverse
}

// Imported GPUI style fields that affect layout; paint-only fields do not
// participate in LayoutStyle comparisons, matching layout_style!.
pub struct Style {
pub:
	display         Display
	overflow_x      Overflow
	overflow_y      Overflow
	scrollbar_width Length
	position        Position
	inset           LengthEdges
	size            LengthSize
	min_size        LengthSize
	max_size        LengthSize
	aspect_ratio    ?f32
	margin          LengthEdges
	padding         LengthEdges
	border_widths   LengthEdges
	align_items     ?Alignment
	align_self      ?Alignment
	align_content   ?Alignment
	justify_content ?Alignment
	gap             LengthSize
	flex_direction  FlexDirection
	flex_wrap       FlexWrap
	flex_basis      Length
	flex_grow       f32
	flex_shrink     f32 = 1
	grid_rows       ?GridTemplate
	grid_cols       ?GridTemplate
	grid_location   ?GridLocation
}

pub struct LayoutStyle {
pub:
	style        Style
	rem_size     f32
	scale_factor f32
}

pub enum DimensionKind {
	auto
	length
	percent
}

pub struct Dimension {
pub:
	kind  DimensionKind
	value f32
}

pub struct DimensionSize {
pub mut:
	width  Dimension
	height Dimension
}

pub struct DimensionEdges {
pub:
	top    Dimension
	right  Dimension
	bottom Dimension
	left   Dimension
}

pub struct GridRepeat {
pub:
	repeat      u16
	minimum     GridMinimum
	maximum_fr  f32
	max_content bool
}

pub struct TaffyStyle implements IClone {
pub mut:
	display         Display
	overflow_x      Overflow
	overflow_y      Overflow
	scrollbar_width f32
	position        Position
	inset           DimensionEdges
	size            DimensionSize
	min_size        DimensionSize
	max_size        DimensionSize
	aspect_ratio    ?f32
	margin          DimensionEdges
	padding         DimensionEdges
	border          DimensionEdges
	align_items     Alignment
	align_self      ?Alignment
	align_content   Alignment
	justify_content Alignment
	gap             DimensionSize
	flex_direction  FlexDirection
	flex_wrap       FlexWrap
	flex_basis      Dimension
	flex_grow       f32
	flex_shrink     f32
	grid_rows       []GridRepeat
	grid_columns    []GridRepeat
	grid_row        GridLine
	grid_column     GridLine
}

pub type LayoutId = u64

pub struct Window {
pub mut:
	scale_factor f32 = 1
}

pub interface AppState {
	app_state_marker()
}

pub struct EmptyAppState {}

pub struct App {
pub mut:
	state AppState = EmptyAppState{}
}

// Each erased key owns its Rust K-equivalent payload, including any native
// Drop owner or Arc. The specialization number is type metadata only.
pub interface MeasureKey {
	measure_key_marker()
}

pub struct EmptyMeasureKey {}

pub type MeasureFn = fn (key &MeasureKey, dimensions KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size
pub type ReuseFn = fn (mut replacement MeasureKey, mut previous MeasureKey) bool

pub struct MeasureContext {
pub:
	specialization u64
pub mut:
	key      MeasureKey
	callback MeasureCallback = MissingMeasureCallback{}
}

pub struct TreeNode {
pub mut:
	style    TaffyStyle
	children []LayoutId
	parent   ?LayoutId
	layout   Bounds
	dirty    bool = true
}

// Only the imported Taffy solver is a dependency boundary. It calls
// measure_node for probes/final layout and keeps none of these borrows.
pub interface LayoutSolver {
mut:
	solve(mut tree Tree, root LayoutId, available SpaceSize, scale_factor f32, mut contexts map[u64]MeasureContext, mut window Window, mut app App) !
}

pub struct MissingLayoutSolver {}

pub fn (mut solver MissingLayoutSolver) solve(mut tree Tree, root LayoutId, available SpaceSize, scale_factor f32, mut contexts map[u64]MeasureContext, mut window Window, mut app App) ! {
	return error('Taffy layout solver is not installed')
}

pub struct Tree {
pub mut:
	nodes map[u64]TreeNode
mut:
	next_id u64 = 1
}

pub struct LayoutScope {
pub mut:
	requested int
	nodes     []LayoutId
}

pub struct CachedNode {
pub mut:
	style     LayoutStyle
	frame     u64
	stretched bool
}

pub struct LayoutCache {
pub mut:
	scopes       map[u64]LayoutScope
	nodes        map[u64]CachedNode
	free_nodes   []LayoutId
	frame        u64
	scale_factor ?f32
}

pub struct TaffyLayoutEngine {
pub mut:
	tree                        Tree
	contexts                    map[u64]MeasureContext
	cache                       LayoutCache
	absolute_layout_bounds      map[u64]Bounds
	absolute_outer_origins      map[u64]Point
	computed_layouts            map[u64]bool
	layout_bounds_scratch_space []LayoutId
	solver                      LayoutSolver = MissingLayoutSolver{}
}

pub fn (state &EmptyAppState) app_state_marker() {}

pub fn (key &EmptyMeasureKey) measure_key_marker() {}

// Rust FnMut environments own their captured resources. Stateful callbacks
// implement this owning interface; plain function pointers are capture-free.
pub interface MeasureCallback {
mut:
	measure(key &MeasureKey, dimensions KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size
}

pub struct MissingMeasureCallback {}

pub fn (mut callback MissingMeasureCallback) measure(key &MeasureKey, dimensions KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size {
	panic('measure callback is not installed')
}

pub struct StaticMeasureCallback {
pub:
	callback MeasureFn @[required]
}

pub fn (mut callback StaticMeasureCallback) measure(key &MeasureKey, dimensions KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size {
	return callback.callback(key, dimensions, available, final_layout, mut window, mut app)
}
