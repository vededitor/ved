// SPDX-License-Identifier: GPL-3.0-or-later
// From crates/editor/src/semantic_tokens.rs, Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module semantictokens

import sync.arc

pub enum NativeKind {
	service
	editor
	project
	provider
	buffer
	timer
	query
	snapshot
	interner
	stylizer
	theme
}

pub struct Native implements Owned, IClone, Drop {
	core arc.Arc[NativeCore]
pub:
	id   u64
	kind NativeKind
}

struct NativeCore implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
	parents shared NativeParents
}

struct NativeParents {
mut:
	values []Native
}

pub struct WeakNative implements Owned, IClone, Drop {
	core arc.Weak[NativeCore]
pub:
	id   u64
	kind NativeKind
}

pub struct Natives implements Owned {
pub mut:
	values []Native
}

pub struct Ids implements Owned {
pub:
	values []u64
}

pub struct Versions implements Owned {
pub:
	values []Version
}

pub struct Text implements Owned, IClone {
pub:
	present bool
	value   string
}

pub struct Version implements Owned, IClone {
pub:
	values []u32
}

pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct RgbaOption implements Copy {
pub:
	present bool
	value   Rgba
}

pub struct ColorOption implements Copy {
pub:
	present bool
	value   Hsla
}

pub enum RuleFontWeight {
	normal
	bold
}

pub enum RuleFontStyle {
	normal
	italic
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub struct WeightOption implements Copy {
pub:
	present bool
	value   f32
}

pub struct FontStyleOption implements Copy {
pub:
	present bool
	value   FontStyle
}

pub struct FloatOption implements Copy {
pub:
	present bool
	value   f32
}

pub enum ColorOverrideKind {
	inherit_foreground
	replace
}

pub struct ColorOverride implements Copy {
pub:
	kind    ColorOverrideKind
	inherit bool
	color   Rgba
}

pub struct OverrideOption implements Copy {
pub:
	present bool
	value   ColorOverride
}

pub struct RuleWeightOption implements Copy {
pub:
	present bool
	value   RuleFontWeight
}

pub struct RuleStyleOption implements Copy {
pub:
	present bool
	value   RuleFontStyle
}

pub struct Decoration implements Copy {
pub:
	thickness f32
	color     ColorOption
	wavy      bool
}

pub struct DecorationOption implements Copy {
pub:
	present bool
	value   Decoration
}

pub struct HighlightStyle implements Copy {
pub mut:
	color            ColorOption
	background_color ColorOption
	font_weight      WeightOption
	font_style       FontStyleOption
	underline        DecorationOption
	strikethrough    DecorationOption
	fade_out         FloatOption
}

pub struct Rule implements Owned, IClone {
pub:
	token_type       Text
	token_modifiers  []string
	style            []string
	foreground_color RgbaOption
	background_color RgbaOption
	underline        OverrideOption
	strikethrough    OverrideOption
	font_weight      RuleWeightOption
	font_style       RuleStyleOption
}

pub struct Rules implements Owned, IClone {
pub:
	values []Rule
}

pub struct TokenRules implements Owned, IClone {
pub:
	token_type u32
	values     []Rule
}

pub struct Modifier implements Owned, IClone {
pub:
	name string
	mask u32
}

pub struct Stylizer implements Owned, IClone {
pub:
	owners    []Native
	server_id u64
	rules     []TokenRules
	modifiers []Modifier
}

pub struct NamedStyle implements Owned, IClone {
pub:
	name  string
	style HighlightStyle
}

pub struct Theme implements Owned, IClone {
pub:
	owners []Native
	styles []NamedStyle
}

pub enum Bias {
	left
	right
}

pub struct TextAnchor implements Copy {
pub:
	timestamp_replica_id u16
	timestamp_value      u32
	offset               u32
	bias                 Bias
	buffer_id            u64
}

pub enum AnchorKind {
	min
	excerpt
	max
}

pub struct Anchor implements Copy {
pub:
	kind          AnchorKind = .excerpt
	text          TextAnchor
	path          u64
	has_diff_base bool
	diff_base     TextAnchor
}

pub struct AnchorOption implements Copy {
pub:
	present bool
	value   Anchor
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferToken implements Copy {
pub:
	start           TextAnchor
	end             TextAnchor
	token_type      u32
	token_modifiers u32
}

pub struct ServerTokens implements Owned, IClone {
pub:
	server_id u64
	tokens    []BufferToken
}

pub struct Tokens implements Owned, IClone {
pub:
	present bool
	servers []ServerTokens
}

pub struct Highlight implements Copy {
pub:
	range           AnchorRange
	style           u32
	token_type      u32
	token_modifiers u32
	server_id       u64
	precedence      u32
}

pub struct Highlights implements Owned {
pub:
	values []Highlight
}

pub struct Precedence implements Copy {
pub:
	server_id u64
	value     u32
}

pub struct Precedences implements Owned {
pub:
	values []Precedence
}

pub struct Buffer implements Owned, IClone {
pub:
	id    u64
	owner Native
}

pub struct Buffers implements Owned {
pub:
	values []Buffer
}

pub struct BufferInfo implements Owned, IClone {
pub:
	enabled    bool
	registered bool
	relevant   bool
	version    Version
	language   Text
}

pub enum Op {
	global_rules
	all_buffers
	visible_buffers
	lookup_buffer
	buffer_info
	buffer_version
	buffer_language
	supports_tokens
	collection_order
	start_timer
	poll_timer
	begin_editor_update
	semantic_tokens
	poll_tokens
	multi_buffer_snapshot
	ordered_adapters
	adapter_for_server
	get_stylizer
	syntax_theme
	new_interner
	intern_style
	visible_anchors
	anchor_compare
	notify
	log_fetch_error
}

pub enum ReplyState {
	ready
	pending
}

pub struct Request implements Owned {
pub:
	op            Op
	handles       []Native
	ids           []u64
	operations    []int
	text          string
	language      Text
	buffer_id     u64
	server_id     u64
	duration_ms   u64
	capacity_hint u64
	anchors       []TextAnchor
	left          Anchor
	right         Anchor
	style         HighlightStyle
}

pub struct Reply implements Owned, IClone {
pub:
	state      ReplyState
	available  bool
	handles    []Native
	buffers    []Buffer
	info       BufferInfo
	version    Version
	rules      Rules
	text       Text
	texts      []string
	ids        []u64
	int_value  int
	index      u64
	bool_value bool
	tokens     Tokens
	failed     bool
	error_text string
	stylizers  []Stylizer
	theme      Theme
	anchors    []AnchorOption
}

pub struct Host implements Owned, IClone {
pub:
	owner   Native
	request fn (u64, &Request) !Reply = missing_request
	color   fn (u64, Rgba) !Hsla      = missing_color
}

struct OrderInput implements Owned {
	kind          string
	ids           []u64
	operations    []int
	expected      []u64
	capacity_hint u64
}

struct Fetched implements Owned, IClone {
	buffer_id u64
	version   Version
}

pub struct TokenState implements Owned {
pub mut:
	rules   Rules
	enabled bool
mut:
	fetched            []Fetched
	fetched_ids        []u64
	fetched_operations []int
	tasks              []RefreshTask
}

pub struct HighlightSet implements Owned, IClone, Drop {
	core arc.Arc[HighlightSetCore]
}

struct HighlightSetCore implements Owned, Drop {
mut:
	highlights []Highlight
	interner   Native
}

struct MapEntry implements Owned, IClone {
	buffer_id u64
	set       HighlightSet
}

struct MapEntries implements Owned {
mut:
	values []MapEntry
}

struct MapData {
mut:
	entries    []MapEntry
	history    []u64
	operations []int
}

struct MapCore implements Owned, Drop {
	data shared MapData
}

pub struct HighlightMap implements Owned, IClone, Drop {
mut:
	core arc.Arc[MapCore]
}

pub struct HighlightSnapshot implements Owned, IClone {
pub:
	buffer_id u64
	values    []Highlight
	interner  []Native
}

pub struct HighlightSnapshots implements Owned {
pub:
	values []HighlightSnapshot
}

pub struct Editor implements Owned, Drop {
pub mut:
	lsp_data_enabled bool = true
	state            TokenState
	providers        []Native
	projects         []Native
mut:
	owner      Native
	host       Host
	highlights HighlightMap
}

pub struct EditorConfig implements Owned {
pub:
	owner            Native
	providers        []Native
	projects         []Native
	enabled          bool
	lsp_data_enabled bool = true
}

enum Phase {
	created
	timer
	launch
	queries
	apply
	done
}

struct Fetch implements Owned {
mut:
	buffer_id  u64
	version    Version
	receivers  []Native
	ready      bool
	failed     bool
	error_text string
	tokens     Tokens
}

struct RefreshTask implements Owned, Drop {
mut:
	phase          Phase
	editor         WeakNative
	project        WeakNative
	provider       Native
	host           Host
	buffers        []Buffer
	invalidate_ids []u64
	timers         []Native
	fetches        []Fetch
}
