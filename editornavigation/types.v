// SPDX-License-Identifier: GPL-3.0-or-later
// Typed source values and owning projections of missing editor/GPUI modules.
module editornavigation

import sync.arc

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub fn (a Point) less(b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

pub fn (a Point) less_equal(b Point) bool { return a == b || a.less(b) }

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub enum Bias {
	left
	right
}

pub enum AnchorKind {
	normal
	minimum
	maximum
}

pub struct Anchor implements Copy {
pub:
	kind      AnchorKind
	id        u64
	buffer_id ?u64
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub enum GoalKind {
	none
	horizontal_position
	horizontal_range
	wrapped_horizontal_position
}

pub struct SelectionGoal implements Copy {
pub:
	kind        GoalKind
	x           f64
	end         f64
	wrapped_row u32
	wrapped_x   f32
}

pub struct Selection implements Copy {
pub mut:
	id       u64
	start    Point
	end      Point
	reversed bool
	goal     SelectionGoal
}

pub fn (s Selection) head() Point { return if s.reversed { s.start } else { s.end } }

pub fn (s Selection) tail() Point { return if s.reversed { s.end } else { s.start } }

pub fn (s Selection) is_empty() bool { return s.start == s.end }

pub fn (mut s Selection) collapse_to(point Point, goal SelectionGoal) {
	s.start = point
	s.end = point
	s.goal = goal
	s.reversed = false
}

pub fn (mut s Selection) set_head(point Point, goal SelectionGoal) {
	tail := s.tail()
	s.start = if point.less(tail) { point } else { tail }
	s.end = if point.less(tail) { tail } else { point }
	s.reversed = point.less(tail)
	s.goal = goal
}

pub struct AnchorSelection implements Copy {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
}

pub fn (s AnchorSelection) head() Anchor { return if s.reversed { s.start } else { s.end } }

pub fn (s AnchorSelection) tail() Anchor { return if s.reversed { s.end } else { s.start } }

pub struct OffsetSelection implements Copy {
pub:
	start    u64
	end      u64
	reversed bool
}

pub fn (s OffsetSelection) head() u64 { return if s.reversed { s.start } else { s.end } }

pub fn (s OffsetSelection) tail() u64 { return if s.reversed { s.end } else { s.start } }

pub enum EditorMode {
	full
	single_line
	auto_height
	minimap
}

pub enum Direction {
	next
	prev
}

pub enum ExpandDirection {
	up_and_down
	down
	up
}

pub enum DefinitionKind {
	symbol
	declaration
	implementation
	type_definition
}

pub enum DefinitionFallback {
	none
	find_all_references
}

pub enum ScrollKind {
	default_scroll
	no_scroll
	center
	top_relative
	go_to_definition
	newest
}

pub struct SelectionEffects implements Copy {
pub:
	scroll         ScrollKind
	offset         f32
	nav_history    ?bool
	completions    bool = true
	from_search    bool
	unfold         bool
	clear_disjoint bool
}

pub enum SelectionSpace {
	display
	point
	anchor
	offset
}

pub struct PreviewSettings implements Copy {
pub:
	keep_old_preview          bool
	allow_file_preview        bool
	allow_multibuffer_preview bool
}

pub struct Settings implements Copy {
pub:
	definition_fallback       DefinitionFallback
	expand_excerpt_lines      u32
	excerpt_context_lines     u32
	multibuffer_context_lines u32
	preview                   PreviewSettings
}

pub struct ScrollPosition implements Copy {
pub:
	x f64
	y f64
}

pub struct NavigationData implements Owned, IClone, Drop {
pub mut:
	cursor_anchor   Anchor
	cursor_position Point
	scroll_anchor   Native
	scroll_top_row  u32
}

pub struct RangeFragment implements Copy {
pub:
	deleted_hunk   ?Anchor
	excerpt_anchor ?Anchor
}

pub struct ExcerptInfo implements Copy {
pub:
	present      bool
	end_row      u32
	max_row      u32
	has_previous bool
}

pub struct Snapshot implements Owned, IClone, Drop {
pub mut:
	native                   Native
	buffer                   Native
	display                  Native
	mode                     EditorMode
	selections               []Selection
	anchor_selections        []AnchorSelection
	point_selections         []Selection
	offset_selections        []OffsetSelection
	newest_index             int
	visible_rows             ?u32
	buffer_length            u64
	singleton                []Native
	provider                 []Native
	project                  []Native
	workspace                []Native
	context_menu             []Native
	completion_provider      []Native
	scroll                   ScrollPosition
	scroll_anchor            []Native
	scroll_top_row           u32
	cursor_top_offset        f32
	collapse_matches         bool
	delegate_expand_excerpts bool
	read_highlights          []AnchorRange
	write_highlights         []AnchorRange
}

pub struct NavigationState implements Owned, IClone, Drop {
pub mut:
	nav_history       []Native
	reference_sources []Anchor
	lookup            []LookupKey
}

pub struct Editor implements Owned, Drop {
pub mut:
	native    Native
	state     Shared[NavigationState]
	host      arc.Arc[Backend]
	window_id u64
}

pub fn editor(native_owner Native, host arc.Arc[Backend], window_id u64, state NavigationState) arc.Arc[Editor] {
	return arc.new(Editor{ native: native_owner, state: share(state), host: host, window_id: window_id })
}

pub struct BufferPosition implements Owned, IClone, Drop {
pub mut:
	buffer Native
	anchor Anchor
}

pub struct Location implements Owned, IClone, Drop {
pub mut:
	buffer Native
	range  AnchorRange
}

pub struct LocationLink implements Owned, IClone, Drop {
pub mut:
	origin []AnchorRange
	target Location
}

pub struct LspLocation implements Owned, IClone, Drop {
pub mut:
	uri       string
	range     PointRange
	server_id u64
}

pub struct FileTarget implements Owned, IClone, Drop {
pub mut:
	path   Native
	native Native
}

pub enum HoverKind {
	text
	lsp
	url
	file
}

pub struct HoverLink implements Owned, IClone, Drop {
pub mut:
	kind HoverKind
	text []LocationLink
	lsp  []LspLocation
	url  string
	file []FileTarget
}

pub struct OutlineItem implements Copy {
pub:
	source_range AnchorRange
}

pub struct LocationGroup implements Owned, IClone, Drop {
pub mut:
	buffer    Native
	remote_id u64
	ranges    []PointRange
}

pub struct LookupPart implements Owned, IClone, Drop {
pub mut:
	buffer_id u64
	ranges    []PointRange
}

pub struct LookupKey implements Owned, IClone, Drop {
pub mut:
	title string
	parts []LookupPart
}

pub enum MultiSelectionMode {
	first
	all
}

pub struct Opened implements Owned, IClone, Drop {
pub mut:
	editors []arc.Arc[Editor]
	panes   []Native
}

pub enum QueryStatus {
	pending
	ready
	failed
}

pub enum TaskKind {
	ready
	definitions
	definition_locations
	reference_locations
	reference_cycle
	references
	hover
	compute_location
	url
	file
	symbol
	definition_fallback
}

pub enum TaskStage {
	awaiting
	navigating
	opening
	done
}

pub struct NavigationTask implements Owned, IClone, Drop {
pub mut:
	kind                    TaskKind
	stage                   TaskStage
	editor                  []arc.Weak[Editor]
	host                    arc.Arc[Backend]
	window_id               u64
	tasks                   []Native
	children                []NavigationTask
	completed               bool
	navigated               bool
	result_locations        []Location
	error_message           string
	query_present           bool
	buffer                  []Native
	project                 []Native
	workspace               []Native
	head                    Anchor
	head_offset             u64
	selection               PointRange
	source_anchor           Anchor
	cleanup                 []arc.Arc[ReferenceCleanup]
	direction               Direction
	count                   u64
	definition_kind         ?DefinitionKind
	split                   bool
	always_open_multibuffer bool
	fallback                DefinitionFallback
	origin                  []Native
	links                   []HoverLink
	first_link              []HoverLink
	locations               []Location
	groups                  []LocationGroup
	lsp                     []LspLocation
	files                   []FileTarget
	symbol_offset           i8
	excerpt_context_lines   u32
}

pub enum DeferredKind {
	reference
	definition
}

pub struct DeferredNavigation implements Owned, IClone, Drop {
pub mut:
	kind        DeferredKind
	host        arc.Arc[Backend]
	workspace   Native
	source_pane Native
	buffer      Native
	ranges      []PointRange
	origin      []Native
	split       bool
	offset      f32
	window_id   u64
	completed   bool
}

pub struct NativeBatch implements Owned, IClone, Drop {
pub mut:
	values []Native
}

pub struct LocationBatch implements Owned, IClone, Drop {
pub mut:
	values []Location
}

pub struct LinkBatch implements Owned, IClone, Drop {
pub mut:
	values []HoverLink
}

pub struct GroupBatch implements Owned, IClone, Drop {
pub mut:
	values []LocationGroup
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct ColorCallback implements Owned, IClone, Drop {
pub mut:
	resource Native
	resolve  fn (&NativeResource) !Hsla = missing_color
}

fn missing_color(_ &NativeResource) !Hsla {
	return error('caller highlight color callback unavailable')
}

pub struct TaskList implements Owned, IClone, Drop {
pub mut:
	values []NavigationTask
}

pub struct ReferenceCleanup implements Owned, Drop {
pub mut:
	editor    arc.Weak[Editor]
	anchor    Anchor
	completed Shared[bool]
}
