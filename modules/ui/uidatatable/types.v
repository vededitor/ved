// SPDX-License-Identifier: GPL-3.0-or-later
module uidatatable

import sync.arc

pub enum LengthKind {
	pixels
	rems
	fraction
	auto
}

pub struct Length {
pub:
	kind  LengthKind
	value f32
}

pub fn pixels(value f32) Length { return Length{.pixels, value} }

pub fn rems(value f32) Length { return Length{.rems, value} }

pub fn fraction(value f32) Length { return Length{.fraction, value} }

pub fn (value Length) to_pixels(rem_size f32) f32 {
	return if value.kind == .rems { value.value * rem_size } else { value.value }
}

pub struct ResizeBehavior {
pub:
	resizable bool
	min_rems  ?f32
}

pub struct ResizableColumnsState implements IClone, Drop {
pub mut:
	initial_widths []Length
	widths         []Length
	behaviors      []ResizeBehavior
}

pub fn new_resizable_columns(cols int, initial []Length, behavior []ResizeBehavior) ResizableColumnsState {
	assert initial.len == cols && behavior.len == cols
	return ResizableColumnsState{initial.clone(), initial, behavior}
}

pub fn (state &ResizableColumnsState) cols() int { return state.widths.len }

pub fn (state &'a ResizableColumnsState) resize_behavior['a]() &'a []ResizeBehavior {
	return &state.behaviors
}

pub fn (mut state ResizableColumnsState) on_drag_move(column int, position_x f32, bounds_left f32, h_scroll_offset f32, rem_size f32) {
	state.drag_to(column, position_x - bounds_left - h_scroll_offset, rem_size)
}

pub fn (mut state ResizableColumnsState) drag_to(column int, drag_x f32, rem_size f32) {
	mut left := f32(0)
	for width in state.widths[..column] { left += width.to_pixels(rem_size) }
	state.widths[column] = pixels(state.apply_min_size(drag_x - left, state.behaviors[column], rem_size))
}

pub fn (mut state ResizableColumnsState) set_column_configuration(column int, width Length, behavior ResizeBehavior) {
	state.initial_widths[column] = width
	state.widths[column] = width
	state.behaviors[column] = behavior
}

pub fn (mut state ResizableColumnsState) reset_column_to_initial_width(column int) {
	state.widths[column] = state.initial_widths[column]
}

pub fn (state &ResizableColumnsState) pinned_width(count int, rem_size f32) f32 {
	mut value := f32(0)
	for width in state.widths[..count] { value += width.to_pixels(rem_size) }
	return value
}

pub fn (state &ResizableColumnsState) scrollable_width(count int, rem_size f32) f32 {
	mut value := f32(0)
	for width in state.widths[count..] { value += width.to_pixels(rem_size) }
	return value
}

pub fn (state &ResizableColumnsState) apply_min_size(width f32, behavior ResizeBehavior, rem_size f32) f32 {
	if minimum := behavior.min_rems {
		return if width > minimum * rem_size { width } else { minimum * rem_size }
	}
	return width
}

pub struct Point {
pub:
	x f32
	y f32
}

// Typed native GPUI placeholder: an entity retains its native allocation until
// the final Arc dies. Native implementations provide read/write/notify/release.
pub struct NativeInteraction implements Drop {
pub:
	id                u64
	focus             u64
	vertical_scroll   u64
	horizontal_scroll u64
	get_offset        fn (u64) Point  @[required]
	set_offset        fn (u64, Point) @[required]
	notify            fn (u64)        @[required]
	release           fn (u64)        @[required]
}

fn (mut value NativeInteraction) drop() { value.release(value.id) }

pub struct TableInteractionState {
pub:
	owner            arc.Arc[NativeInteraction]
	custom_scrollbar ?string
}

pub fn new_interaction(native NativeInteraction) TableInteractionState {
	return TableInteractionState{ owner: arc.new(native) }
}

pub fn (state TableInteractionState) with_custom_scrollbar(scrollbar string) TableInteractionState {
	return TableInteractionState{ owner: state.owner, custom_scrollbar: scrollbar }
}

pub fn (state &TableInteractionState) scroll_offset() Point {
	n := state.owner.get()
	return n.get_offset(n.vertical_scroll)
}

pub fn (state &TableInteractionState) set_scroll_offset(offset Point) {
	n := state.owner.get()
	n.set_offset(n.vertical_scroll, offset)
}

pub struct InteractionListener {
	owner    arc.Weak[NativeInteraction]
	callback fn (&NativeInteraction, &Event) @[required]
}

pub struct Event {
pub:
	name  string
	value f32
}

pub fn listener(state &TableInteractionState, callback fn (&NativeInteraction, &Event)) InteractionListener {
	return InteractionListener{state.owner.downgrade(), callback}
}

pub fn (handler &InteractionListener) call(event &Event) bool {
	if owner := handler.owner.upgrade() {
		handler.callback(owner.get(), event)
		return true
	}
	return false
}

pub struct NativeColumns implements Drop {
pub:
	id      u64
	read    fn (u64) ResizableColumnsState  @[required]
	write   fn (u64, ResizableColumnsState) @[required]
	release fn (u64)                        @[required]
}

fn (mut value NativeColumns) drop() { value.release(value.id) }

pub struct ColumnsHandle {
pub:
	owner arc.Arc[NativeColumns]
}

pub fn new_columns_handle(native NativeColumns) ColumnsHandle {
	return ColumnsHandle{arc.new(native)}
}

pub fn (handle &ColumnsHandle) clone() ColumnsHandle { return ColumnsHandle{handle.owner.clone()} }

pub fn (handle &ColumnsHandle) read() ResizableColumnsState {
	native := handle.owner.get()
	return native.read(native.id)
}

pub fn (handle &ColumnsHandle) reset(column int) {
	native := handle.owner.get()
	mut state := native.read(native.id)
	state.reset_column_to_initial_width(column)
	native.write(native.id, state)
}

pub fn (handle &ColumnsHandle) drag(column int, position f32, left f32, offset f32, rem_size f32) {
	native := handle.owner.get()
	mut state := native.read(native.id)
	state.on_drag_move(column, position, left, offset, rem_size)
	native.write(native.id, state)
}

pub enum WidthKind {
	auto
	explicit
	redistributable
	resizable
}

pub struct ColumnWidthConfig {
pub:
	kind        WidthKind
	widths      []Length
	fixed_width ?Length
	columns     ?ColumnsHandle
	hidden      []bool
}

pub fn auto() ColumnWidthConfig { return ColumnWidthConfig{} }

pub fn auto_with_table_width(width Length) ColumnWidthConfig {
	return ColumnWidthConfig{ fixed_width: width }
}

pub fn explicit(widths []Length) ColumnWidthConfig {
	return ColumnWidthConfig{ kind: .explicit, widths: widths }
}

pub fn redistributable(columns ColumnsHandle) ColumnWidthConfig {
	return ColumnWidthConfig{ kind: .redistributable, columns: columns }
}

pub fn resizable(columns ColumnsHandle) ColumnWidthConfig {
	return ColumnWidthConfig{ kind: .resizable, columns: columns }
}

pub fn (config &ColumnWidthConfig) widths_to_render() ?[]Length {
	if config.kind == .auto { return none }
	if config.kind == .explicit { return config.widths.clone() }
	if handle := config.columns {
		state := handle.read()
		return state.widths.clone()
	}
	return none
}

pub fn (config &ColumnWidthConfig) table_width(rem_size f32) ?Length {
	if config.kind == .resizable {
		if handle := config.columns {
			state := handle.read()
			return pixels(state.pinned_width(state.cols(), rem_size))
		}
	}
	return config.fixed_width
}

pub enum HorizontalSizing {
	fit_list
	unconstrained
}

pub fn (config &ColumnWidthConfig) list_horizontal_sizing(rem_size f32) HorizontalSizing {
	if config.kind == .resizable { return .fit_list }
	if _ := config.table_width(rem_size) { return .unconstrained }
	return .fit_list
}

// Owned, lossless layout commands replace the unavailable GPUI element backend.
// The native adapter renders these nodes and routes divider/reset and drag events.
pub interface ElementResource {
	identity() u64
}

pub struct Element {
pub mut:
	kind       string
	text       string
	attributes map[string]string
	children   []Element
	retained   []arc.Arc[ElementResource]
}

pub fn text(value string) Element { return Element{ kind: 'text', text: value } }

fn node(kind string) Element { return Element{ kind: kind } }

fn (mut el Element) flag(name string, value bool) { el.attributes[name] = value.str() }

fn (mut el Element) attr(name string, value string) { el.attributes[name] = value }

fn (mut el Element) child(value Element) { el.children << value }

// Rust boxed/Rc closures become owned callable interfaces. Captured state lives
// in the concrete implementation, so Arc clones share the same closure owner.
// Function adapters below are for static/native function pointers without captures.
pub interface UniformRenderer {
	render(start int, end int) [][]Element
}

pub interface VariableRenderer {
	render(index int) []Element
}

pub interface RowMapper {
	map(index int, row Element) Element
}

pub interface EmptyRenderer {
	render() Element
}

// Optional Rust Rc/Fn owner. A private zero-or-one Arc array preserves the
// optional owner without extracting a value from a borrowed Option field.
// Every non-empty clone shares the original callable and its captured state.
pub struct SharedCallback[T] {
	owners []arc.Arc[T]
}

pub fn shared_callback[T](callback T) SharedCallback[T] {
	return SharedCallback[T]{ owners: [arc.new(callback)] }
}

pub fn (callback &SharedCallback[T]) has_value() bool { return callback.owners.len != 0 }

pub fn (callback &SharedCallback[T]) clone() SharedCallback[T] {
	if callback.has_value() { return SharedCallback[T]{ owners: [callback.owners[0].clone()] } }
	return SharedCallback[T]{}
}

pub type UniformRenderFn = fn (int, int) [][]Element
pub type VariableRenderFn = fn (int) []Element
pub type RowMapFn = fn (int, Element) Element
pub type EmptyRenderFn = fn () Element

pub struct FunctionUniformRenderer {
	callback UniformRenderFn @[required]
}

fn (value &FunctionUniformRenderer) render(start int, end int) [][]Element {
	return value.callback(start, end)
}

pub struct FunctionVariableRenderer {
	callback VariableRenderFn @[required]
}

fn (value &FunctionVariableRenderer) render(index int) []Element { return value.callback(index) }

pub struct FunctionRowMapper {
	callback RowMapFn @[required]
}

fn (value &FunctionRowMapper) map(index int, row Element) Element {
	return value.callback(index, row)
}

pub struct FunctionEmptyRenderer {
	callback EmptyRenderFn @[required]
}

fn (value &FunctionEmptyRenderer) render() Element { return value.callback() }

pub fn uniform_function(callback UniformRenderFn) UniformRenderer {
	return FunctionUniformRenderer{callback}
}

pub fn variable_function(callback VariableRenderFn) VariableRenderer {
	return FunctionVariableRenderer{callback}
}

pub fn row_function(callback RowMapFn) RowMapper { return FunctionRowMapper{callback} }

pub fn empty_function(callback EmptyRenderFn) EmptyRenderer {
	return FunctionEmptyRenderer{callback}
}

pub enum ContentsKind {
	rows
	uniform
	variable
}

pub struct TableContents {
pub mut:
	kind              ContentsKind
	rows              [][]Element
	row_count         int
	element_id        string
	list_state        u64
	uniform_renderer  SharedCallback[UniformRenderer]
	variable_renderer SharedCallback[VariableRenderer]
}

pub fn (mut data TableContents) rows_mut() ?&[][]Element {
	if data.kind == .rows { return &data.rows }
	return none
}

pub fn (data &TableContents) len() int {
	return if data.kind == .rows { data.rows.len } else { data.row_count }
}

pub fn (data &TableContents) is_empty() bool { return data.len() == 0 }

pub struct Table {
pub mut:
	cols                    int
	striped_rows            bool
	show_row_borders        bool = true
	show_row_hover          bool = true
	headers                 ?[]Element
	rows                    TableContents
	interaction             ?arc.Weak[NativeInteraction]
	custom_scrollbar        ?string
	column_width_config     ColumnWidthConfig
	map_row_callback        SharedCallback[RowMapper]
	use_ui_font             bool = true
	empty_callback          SharedCallback[EmptyRenderer]
	disable_base_cell_style bool
	pinned_cols             int
	filter                  ?[]bool
}

pub fn new_table(cols int) Table {
	assert cols >= 0
	return Table{ cols: cols }
}

pub fn (table Table) column_filter(filter []bool) Table {
	mut t := table
	t.filter = filter
	return t
}

pub fn (table Table) disable_base_style() Table {
	mut t := table
	t.disable_base_cell_style = true
	return t
}

pub fn (table Table) uniform_list(id string, count int, renderer UniformRenderer) Table {
	mut t := table
	t.rows = TableContents{ kind: .uniform, row_count: count, element_id: id, uniform_renderer: shared_callback(renderer) }
	return t
}

pub fn (table Table) variable_row_height_list(count int, list_state u64, renderer VariableRenderer) Table {
	mut t := table
	t.rows = TableContents{ kind: .variable, row_count: count, list_state: list_state, variable_renderer: shared_callback(renderer) }
	return t
}

pub fn (table Table) striped() Table {
	mut t := table
	t.striped_rows = true
	return t
}

pub fn (table Table) hide_row_borders() Table {
	mut t := table
	t.show_row_borders = false
	return t
}

pub fn (table Table) width(width Length) Table {
	mut t := table
	t.column_width_config = auto_with_table_width(width)
	return t
}

pub fn (table Table) width_config(config ColumnWidthConfig) Table {
	mut t := table
	t.column_width_config = config
	return t
}

pub fn (table Table) interactable(state &TableInteractionState) Table {
	mut t := table
	t.interaction = state.owner.downgrade()
	t.custom_scrollbar = state.custom_scrollbar
	return t
}

pub fn (table Table) header(headers []Element) Table {
	mut t := table
	assert headers.len == t.cols
	t.headers = headers
	return t
}

pub fn (table Table) row(items []Element) Table {
	mut t := table
	if t.rows.kind == .rows {
		assert items.len == t.cols
		t.rows.rows << items
	}
	return t
}

pub fn (table Table) no_ui_font() Table {
	mut t := table
	t.use_ui_font = false
	return t
}

pub fn (table Table) pin_cols(count int) Table {
	mut t := table
	t.pinned_cols = count
	return t
}

pub fn (table Table) map_row(callback RowMapper) Table {
	mut t := table
	t.map_row_callback = shared_callback(callback)
	return t
}

pub fn (table Table) hide_row_hover() Table {
	mut t := table
	t.show_row_hover = false
	return t
}

pub fn (table Table) empty_table_callback(callback EmptyRenderer) Table {
	mut t := table
	t.empty_callback = shared_callback(callback)
	return t
}

@[markused]
pub fn (mut state ResizableColumnsState) drop() {
	state.initial_widths = []Length{}
	state.widths = []Length{}
	state.behaviors = []ResizeBehavior{}
}

pub fn (element &Element) clone() Element {
	mut children := []Element{}
	for i in 0 .. element.children.len { children << element.children[i].clone() }
	mut retained := []arc.Arc[ElementResource]{}
	for i in 0 .. element.retained.len { retained << element.retained[i].clone() }
	return Element{ kind: element.kind.clone(), text: element.text.clone(), attributes: element.attributes.clone(), children: children, retained: retained }
}
