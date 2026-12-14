// SPDX-License-Identifier: Apache-2.0
// Modified translation of Zed's pinned randomized_element_tree.rs.
module randomizedelementtree

import sync.arc

pub enum Topology {
	wide
	deep
	mixed
	narrow
}

pub const all_topologies = [Topology.wide, .deep, .mixed, .narrow]

pub enum MutationKind {
	root_color
	root_opacity
	root_border
	root_bounds
	root_clipping
	root_visibility
	root_text_style
	root_scope
	child_color
	child_opacity
	child_border
	child_bounds
	child_clipping
	child_visibility
	child_text
	child_display
	child_layout
	child_text_style
	child_measured_content
	child_popup
	reorder
	insert
	remove
	remove_leaf
}

pub const all_mutations = [MutationKind.root_color, .root_opacity, .root_border, .root_bounds,
	.root_clipping, .root_visibility, .root_text_style, .root_scope, .child_color, .child_opacity,
	.child_border, .child_bounds, .child_clipping, .child_visibility, .child_text, .child_display,
	.child_layout, .child_text_style, .child_measured_content, .child_popup, .reorder, .insert,
	.remove, .remove_leaf]

pub enum MutationTag {
	root_color
	root_opacity
	root_border
	root_bounds
	root_clipping
	root_visibility
	root_text_style
	root_scope
	child_color
	child_opacity
	child_border
	child_bounds
	child_clipping
	child_visibility
	child_text
	child_display
	child_layout
	child_text_style
	child_measured_content
	child_popup
	reordered
	inserted
	removed
}

enum ChildMutation {
	color
	opacity
	border
	bounds
	clipping
	visibility
	text
	display
	layout
	text_style
	measured_content
	popup
}

pub enum ChangeLocality {
	localized
	spread
}

pub struct RecoloredChildren {
pub:
	recolored int
	notified  int
}

pub struct Mutation {
pub:
	kind                  MutationTag
	element_id            u64
	parent_id             ?u64
	old_index             int
	new_index             int
	index                 int
	removed_element_count int
}

struct Applied {
	mutation             Mutation
	owner_entity_id      ?u64
	synchronize_entities bool
}

pub struct Config {
pub mut:
	seed              u64
	element_count     int
	topology          Topology
	entity_density    f64
	handler_density   f64
	animation_density f64
	cached_views      bool
	hover_styles      bool
	paths             bool = true
}

pub struct IntRange {
pub:
	start int
	end   int
}

pub struct FloatRange {
pub:
	start f64
	end   f64
}

pub struct TreeBounds implements IClone {
pub mut:
	topologies      []Topology
	element_count   IntRange
	entity_density  FloatRange
	handler_density FloatRange
}

pub struct Action {}

pub struct ActionMetadata {
pub:
	namespace string
	json      bool
	register  bool
}

pub struct Color {
pub mut:
	h f32
	s f32
	l f32
	a f32
}

pub enum Alignment {
	flex_start
	center
	flex_end
	stretch
	space_between
}

pub enum WhiteSpace {
	normal
	nowrap
}

pub enum TextOverflow {
	truncate
	truncate_start
	truncate_middle
}

pub enum TextAlign {
	left
	center
	right
}

pub enum TextKind {
	plain
	styled_runs
	interactive
}

pub enum MeasuredKind {
	none
	keyed_leaf
	unkeyed_leaf
	uniform_list
	list
}

pub struct Pair16 {
pub:
	first  u16
	second u16
}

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

pub struct Rect {
pub:
	origin Point
	size   Size
}

pub struct TextStyle {
pub mut:
	color                Color
	highlight_color      Color
	highlight_bg         Color
	size_in_rems         bool
	font_size            f32
	line_height_relative bool
	line_height          f32
	white_space          WhiteSpace
	text_overflow        ?TextOverflow
	line_clamp           ?int
	text_align           TextAlign
	kind                 TextKind
}

pub struct MeasuredContent {
pub mut:
	kind          MeasuredKind
	width         f32
	height        f32
	color         Color
	item_count    int
	item_width    f32
	item_height   f32
	scroll_offset f32
	scroll_index  int
}

pub struct Popup {
pub mut:
	priority int
	offset_x f32
	offset_y f32
	width    f32
	height   f32
	label    int
	color    Color
}

pub struct RichLayout {
pub mut:
	display_none      bool
	grid              ?Pair16
	grid_span         ?Pair16
	absolute_inset    ?Point
	auto_width        bool
	auto_height       bool
	min_width         ?f32
	max_width         ?f32
	min_height        ?f32
	max_height        ?f32
	rem_sized         bool
	rem_size_override ?f32
	margin            f32
	flex_basis        ?f32
	flex_grow         f32
	flex_shrink       f32
	scrollbar_width   ?f32
	align_items       ?Alignment
	align_self        ?Alignment
	align_content     ?Alignment
	justify_content   ?Alignment
	aspect_ratio      ?f32
	unkeyed           bool
	text_override     bool
	text              TextStyle
	measured          MeasuredContent
	popup             ?Popup
	list_version      u64
}

pub struct ElementStyle {
pub mut:
	background    Color
	border_color  Color
	opacity       f32
	border_width  f32
	corner_radius f32
	width         f32
	height        f32
	padding       f32
	gap           f32
	clipped       bool
	visible       bool
	vertical      bool
	wrap          bool
	label         int
	rich          RichLayout
}

pub struct Features {
pub mut:
	action_handler bool
	click_handler  bool
	key_context    bool
	animated       bool
}

pub struct RenderOptions {
pub mut:
	cached_views  bool
	hover_styles  bool
	paths         bool
	id_generation u64
	root_scope    u8
}

pub struct Node implements IClone {
pub mut:
	id        u64
	style     ElementStyle
	is_entity bool
	features  Features
	children  []u64
}

pub struct NodeChoice implements Owned {
pub:
	values []Node
}

pub struct Path implements IClone {
pub mut:
	indices []int
}

pub struct Paths implements Owned {
pub mut:
	values []Path
}

pub struct PathChoice implements Owned {
pub mut:
	values []Path
}

pub struct Ids implements Owned {
pub mut:
	values []u64
}

// The arena stores only live nodes. Roots/child IDs preserve Vec order; paths retain source indices.
pub struct Snapshot implements IClone {
pub mut:
	root                ElementStyle
	roots               []u64
	nodes               []Node
	next_element_id     u64
	render_options      RenderOptions
	paths_by_element_id map[u64]Path
}

pub struct WorkCounters {}

pub struct Native implements IClone, Drop {
pub:
	id   u64
	core arc.Arc[NativeCore]
}

struct NativeCore implements Drop {
	id      u64
	release fn (u64) = missing_release
mut:
	keepers []Native
}

pub struct WeakNative implements IClone, Drop {
	id   u64
	core arc.Weak[NativeCore]
}

pub struct Natives implements Owned {
pub mut:
	values []Native
}

// Each request describes the exact Rust distribution type, including inclusive endpoints.
pub enum DrawKind {
	random_u64
	bool
	usize_exclusive
	usize_inclusive
	i32_exclusive
	u16_inclusive
	f32_exclusive
	f64_inclusive
}

pub struct DrawRequest {
pub:
	kind        DrawKind
	low_u64     u64
	high_u64    u64
	low_float   f64
	high_float  f64
	probability f64
}

pub struct DrawReply {
pub:
	integer u64
	real    f64
	boolean bool
}

pub struct RngFactory implements IClone {
pub:
	owner Native
	seed  fn (u64, u64) !Native            = missing_seed
	draw  fn (u64, DrawRequest) !DrawReply = missing_draw
}

pub struct OwnedRng implements Owned {
pub:
	context Native
	state   Native
	draw    fn (u64, DrawRequest) !DrawReply = missing_draw
}

pub enum ResourceKind {
	entity
	scroll
	list
	uniform_list
}

pub enum HostOp {
	notify_root
	notify_entity
	set_scroll_offset
	reset_list
	scroll_list
	request_layout
	prepaint
	paint
	paint_quad
	paint_path
	submit_element
}

pub struct HostRequest {
pub:
	op         HostOp
	resource   u64
	element_id u64
	count      int
	index      int
	offset     Point
	rem_size   ?f32
	bounds     Rect
	color      Color
	path       PathGeometry
	keyed      bool
	intrinsic  Size
}

pub struct HostReply {
pub:
	layout_id u64
}

pub struct Host implements IClone {
pub:
	owner       Native
	create      fn (u64, ResourceKind, u64, int) !Native      = missing_create
	call        fn (u64, HostRequest) !HostReply              = missing_host_call
	child_phase fn (u64, &RenderPlan, HostRequest) !HostReply = missing_child_phase
}

struct CacheEntry implements IClone {
mut:
	owner   Native
	version u64
}

struct TreeData {
mut:
	snapshots       []Snapshot
	scroll_handles  map[u64]CacheEntry
	list_states     map[u64]CacheEntry
	uniform_handles map[u64]CacheEntry
}

struct DataCore implements Drop {
mut:
	state shared TreeData
}

struct SharedData implements IClone, Drop {
	core arc.Arc[DataCore]
}

struct EntityStore {
mut:
	entities map[u64]ElementEntity
}

struct RegistryCore implements Drop {
mut:
	state shared EntityStore
}

struct Registry implements IClone, Drop {
	core arc.Arc[RegistryCore]
}

struct WeakRegistry implements IClone, Drop {
	core arc.Weak[RegistryCore]
}

pub struct ElementEntity implements IClone, Drop {
	core arc.Arc[EntityCore]
}

struct EntityCore implements Drop {
	element_id u64
mut:
	data     SharedData
	registry WeakRegistry
	host     Host
	native   Native
}

struct Registries implements Owned {
	values []Registry
}

pub struct Entities implements Owned {
pub mut:
	values []ElementEntity
}

pub struct Tree implements Owned {
mut:
	data     SharedData
	registry Registry
	config   Config
	rng      OwnedRng
	host     Host
}
