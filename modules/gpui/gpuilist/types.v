// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI's list.rs at the pin in docs/gpui_list_upstream.json.
module gpuilist

import sync.arc

pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Size {
pub mut:
	width  f32
	height f32
}

pub struct Bounds {
pub mut:
	origin Point
	size   Size
}

pub struct Edges {
pub mut:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub enum LengthKind {
	pixels
	rems
	fraction
}

pub struct Length {
pub:
	kind  LengthKind
	value f32
}

pub enum AbsoluteLengthKind {
	pixels
	rems
}

pub struct AbsoluteLength {
pub:
	kind  AbsoluteLengthKind
	value f32
}

pub struct AbsoluteEdges {
pub:
	top    AbsoluteLength
	right  AbsoluteLength
	bottom AbsoluteLength
	left   AbsoluteLength
}

pub struct LengthEdges {
pub:
	top    Length
	right  Length
	bottom Length
	left   Length
}

pub enum SpaceKind {
	definite
	min_content
	max_content
}

pub struct AvailableSpace {
pub:
	kind  SpaceKind
	value f32
}

pub struct AvailableSize {
pub:
	width  AvailableSpace
	height AvailableSpace
}

pub struct KnownSize {
pub:
	width  ?f32
	height ?f32
}

pub struct IndexRange {
pub:
	start int
	end   int
}

pub struct ListOffset {
pub mut:
	item_ix        int
	offset_in_item f32
}

pub enum ListAlignment {
	top
	bottom
}

pub enum FollowMode {
	normal
	tail
}

enum FollowState {
	normal
	following
	stopped
}

pub enum ListSizingBehavior {
	auto
	infer
}

pub enum ListHorizontalSizingBehavior {
	fit_list
	unconstrained
}

pub enum ListMeasuringBehavior {
	visible
	measure_pending
	measure_complete
}

pub enum ScrollAnchorMode {
	absolute
	proportional
}

enum PendingKind {
	absolute
	proportional
}

struct PendingScroll {
	kind  PendingKind
	value f32
}

struct ScrollAnchor {
mut:
	position    ListOffset
	pending     ?PendingScroll
	provisional bool
	pending_end bool
}

pub struct ListScrollEvent {
pub:
	visible_range     IndexRange
	count             int
	is_scrolled       bool
	is_following_tail bool
}

pub struct ListItemSummary {
pub mut:
	count              int
	rendered_count     int
	unrendered_count   int
	height             f32
	has_focus_handles  bool
	has_unknown_height bool
}

// HostResource is one retained lease, shared only by explicit Arc clones.
struct ResourceCore implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

pub struct HostResource implements Owned, IClone, Drop {
	core arc.Arc[ResourceCore]
pub:
	id u64
}

pub struct WeakResource implements Owned, IClone, Drop {
	core arc.Weak[ResourceCore]
pub:
	id u64
}

pub struct FocusHandle implements Owned, IClone {
pub:
	owner    HostResource
	contains fn (&HostResource, &Window, &App) bool @[required]
}

pub struct Element implements Owned {
pub:
	owner    HostResource
	layout   fn (&HostResource, AvailableSize, mut Window, mut App) Size @[required]
	prepaint fn (&HostResource, Point, mut Window, mut App)              @[required]
	paint    fn (&HostResource, mut Window, mut App)                     @[required]
}

pub struct RenderItem implements Owned {
pub:
	owner HostResource
	call  fn (&HostResource, int, mut Window, mut App) Element @[required]
}

pub struct ScrollHandler implements Owned {
pub:
	owner HostResource
	call  fn (&HostResource, &ListScrollEvent, mut Window, mut App) @[required]
}

pub struct ItemReadiness implements Owned {
pub:
	owner HostResource
	call  fn (&HostResource, int, &App) bool @[required]
}

pub struct ChildScrollHandler implements Owned, IClone {
pub:
	owner HostResource
	call  fn (&HostResource, ScrollEvent, DispatchPhase, mut Window, mut App) @[required]
}

// Optional owners use zero-or-one owning arrays; optional Copy geometry uses ?T.
pub struct StyleRefinement implements Owned, IClone {
pub mut:
	attachment        []HostResource
	padding           ?LengthEdges
	border_widths     ?AbsoluteEdges
	overflow_y_scroll ?bool
	text_style        []HostResource
}

pub struct Style implements Owned {
pub:
	attachment        []HostResource
	padding           LengthEdges
	border_widths     AbsoluteEdges
	overflow_y_scroll bool
	text_style        []HostResource
}

pub struct MeasureLayout {
pub:
	max_item_width f32
	total_height   f32
}

pub struct HostHooks {
pub:
	resolve_style        fn (&HostResource, &StyleRefinement, bool) Style @[required]
	push_text_style      fn (&HostResource, &Style)                       @[required]
	pop_text_style       fn (&HostResource) @[required]
	request_layout       fn (&HostResource, &Style, ?MeasureLayout) u64 @[required]
	insert_hitbox        fn (&HostResource, Bounds) u64                 @[required]
	should_handle_scroll fn (&HostResource, u64) bool                   @[required]
	push_content_mask    fn (&HostResource, Bounds)                     @[required]
	pop_content_mask     fn (&HostResource)            @[required]
	begin_transaction    fn (&HostResource) u64        @[required]
	end_transaction      fn (&HostResource, u64, bool) @[required]
}

pub struct Window implements Owned {
pub:
	owner HostResource
	hooks HostHooks
pub mut:
	rem_size     f32 = 16
	current_view u64
mut:
	autoscroll ?Bounds
	listeners  []MouseListener
}

pub struct App implements Owned {
pub:
	owner  HostResource
	notify fn (&HostResource, u64) @[required]
pub mut:
	propagation_stopped bool
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum ScrollDeltaKind {
	lines
	pixels
}

pub struct ScrollDelta {
pub:
	kind  ScrollDeltaKind
	delta Point
}

pub struct ScrollEvent {
pub:
	delta ScrollDelta
}

struct MouseListener implements Owned, IClone {
mut:
	state        []ListState
	child        []ChildScrollHandler
	height       f32
	scroll_top   ListOffset
	hitbox       u64
	current_view u64
	accumulated  ScrollDelta
}

struct ListItem implements Owned, IClone {
	measured  bool
	size_hint ?Size
	focus     []FocusHandle
}

struct ItemTreeCore implements Owned {
	items []ListItem
	// A 12-way immutable summary tree, using the pinned SumTree branching factor.
	nodes []SummaryNode
	root  int
}

struct SummaryNode {
	summary     ListItemSummary
	start       int
	end         int
	child_start int
	child_end   int
	leaf        bool
}

struct ItemTree implements Owned, IClone, Drop {
	core arc.Arc[ItemTreeCore]
}

struct StateCore implements Owned, Drop {
	borrowed arc.Atomic[bool]
	state    shared StateInner
}

pub struct ListState implements Owned, IClone, Drop {
	core arc.Arc[StateCore]
}

pub struct WeakListState implements Owned, IClone, Drop {
	core arc.Weak[StateCore]
}

struct StateInner {
mut:
	last_layout_bounds          ?Bounds
	last_padding                ?Edges
	items                       ItemTree
	scroll_anchor               ?ScrollAnchor
	alignment                   ListAlignment
	overdraw                    f32
	reset                       bool
	scroll_handler              []ScrollHandler
	scrollbar_drag_start_height ?f32
	measuring_behavior          ListMeasuringBehavior
	item_measurement_ready      []ItemReadiness
	follow_state                FollowState
}

pub struct List implements Owned {
pub mut:
	state           ListState
	render_item     RenderItem
	style           StyleRefinement
	sizing_behavior ListSizingBehavior
}

pub struct ItemLayout implements Owned {
pub:
	index int
	size  Size
pub mut:
	element Element
}

pub struct LayoutItemsResponse implements Owned {
pub:
	max_item_width f32
	scroll_top     ListOffset
pub mut:
	item_layouts []ItemLayout
}

pub struct ListPrepaintState implements Owned {
pub:
	hitbox u64
pub mut:
	layout LayoutItemsResponse
}

struct PrepaintResult implements Owned {
	retry ?ListOffset
mut:
	layout []LayoutItemsResponse
}

pub struct FocusEntry implements Owned {
pub:
	handle []FocusHandle
}
