// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

pub enum LengthUnit {
	pixels
	rems
	relative
}

pub struct Length {
pub:
	unit  LengthUnit
	value f32
}

pub enum Display {
	default_layout
	flex
	grid
	none
}

pub struct LayoutSpec {
pub mut:
	display         Display
	grid            ?Pair16
	grid_span       ?Pair16
	absolute        bool
	top             ?Length
	left            ?Length
	flex_grow       ?f32
	flex_shrink     ?f32
	flex_basis      ?Length
	scrollbar_width ?f32
	align_items     ?Alignment
	align_self      ?Alignment
	align_content   ?Alignment
	justify_content ?Alignment
	aspect_ratio    ?f32
	min_width       ?Length
	max_width       ?Length
	min_height      ?Length
	max_height      ?Length
	margin          ?Length
	gap             Length
	padding         Length
	width           ?Length
	height          ?Length
	vertical        bool
	wrap            bool
	max_width_full  bool
	max_height_full bool
	size_full       bool
	rounded_full    bool
}

pub struct TextRefinement {
pub mut:
	enabled     bool
	color       Color
	font_size   Length
	line_height Length
	white_space WhiteSpace
	overflow    ?TextOverflow
	ellipsis    string
	line_clamp  ?int
	align       TextAlign
}

pub enum RenderKind {
	div
	entity
	spinner
	text
	measured_leaf
	uniform_list
	list
	deferred_popup
	canvas
	rem_scope
}

pub struct PathGeometry {
pub:
	stroke       bool
	stroke_width f32
	origin       Point
	curve_end    Point
	control      Point
	line_end     Point
	closed       bool
}

pub struct Highlight {
pub:
	start               int
	end                 int
	color               Color
	background          Color
	underline_color     Color
	underline_thickness f32
	wavy                bool
	strike_color        Color
	strike_thickness    f32
}

pub struct RenderSpec implements IClone {
pub mut:
	kind                  RenderKind
	parent                int = -1
	node_id               u64
	namespace             string
	element_id            u64
	keyed                 bool
	layout                LayoutSpec
	background            Color
	border_color          Color
	border_width          f32
	corner_radius         f32
	opacity               f32 = 1
	clipped               bool
	visible               bool = true
	hover_enabled         bool
	hover_background      Color
	hover_border          f32
	group_hover_opacity   f32
	group                 string
	hover_group           string
	scroll                bool
	shadow                bool
	shadow_offset         Point
	shadow_blur           f32
	shadow_color          Color
	action_handler        bool
	key_context           bool
	tab_index             int
	tab_stop              bool
	tab_group             bool
	click_handler         bool
	cursor_pointer        bool
	underline             bool
	text                  string
	text_style            TextRefinement
	text_kind             TextKind
	highlights            []Highlight
	interactive_hover     bool
	animation_duration_ms u64
	animation_repeat      bool
	measured              MeasuredContent
	list_version          u64
	list_max_height       ?f32
	list_infer            bool
	popup_priority        int
	popup_position        Point
	popup_snap            bool
	rem_size              ?f32
	cached                bool
	paths                 bool
	path_color            Color
	path_width            f32
	path_bend             f32
	native_index          int = -1
	entity_index          int = -1
}

pub struct RenderPlan implements Owned {
pub mut:
	elements []RenderSpec
	natives  []Native
	entities []ElementEntity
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

pub struct MeasuredLeaf {
pub:
	width  f32
	height f32
	color  Color
	keyed  bool
}

pub struct RemSizeScope implements Owned {
pub:
	rem_size f32
	child    RenderPlan
}

pub struct ElementId {
pub:
	namespace string
	id        u64
}

pub struct HighlightList implements Owned {
pub:
	values []Highlight
}

pub struct PathList implements Owned {
pub:
	values []PathGeometry
}
