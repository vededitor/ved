// Modified V translation of crates/tabular_data_preview/src/table_view.rs.
// The source crate does not declare a package license; no SPDX license is inferred.
module tabulartable

import sync.arc

pub struct DataCellId implements Copy {
pub:
	row u64
	col u64
}

pub struct IndexRangeInclusive implements Copy {
pub:
	start u64
	end   u64
}

pub struct SelectionBounds implements Copy {
pub:
	rows    IndexRangeInclusive
	columns IndexRangeInclusive
}

pub struct CellPosition implements Copy {
pub:
	row    u64
	column u64
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct ContentInfo implements Copy {
pub:
	header_columns u64
	number_of_cols u64
	row_count      u64
}

pub enum NavigationDirection {
	up
	down
	left
	right
}

pub enum MoveUnit {
	cell
	page
	edge
}

pub struct MoveFocusedCell implements Copy {
pub:
	direction NavigationDirection
	unit      MoveUnit
}

pub struct ExtendSelection implements Copy {
pub:
	direction NavigationDirection
	unit      MoveUnit
}

pub enum ResizeBehavior {
	none
	resizable
}

pub enum LengthUnit {
	pixels
	rem
}

pub struct AbsoluteLength implements Copy {
pub:
	value f32
	unit  LengthUnit
}

pub struct ColumnConfiguration {
pub:
	widths           []AbsoluteLength
	resize_behaviors []ResizeBehavior
}

pub struct ScrollSnapshot implements Copy {
pub:
	offset         Point
	viewport_width f32
}

pub struct SortDescription implements Copy {
pub:
	column     u64
	descending bool
}

// Sibling TableLikeContent and filter-stack snapshots retain their real payload.
// Their host implementation supplies the data engine and background computation.
pub interface ContentData {
	info() ContentInfo
}

pub struct TableLikeContent implements IClone {
	data arc.Arc[ContentData]
}

pub fn table_content(data ContentData) TableLikeContent { return TableLikeContent{arc.new(data)} }

pub fn (content &TableLikeContent) clone() TableLikeContent {
	return TableLikeContent{content.data.clone()}
}

pub fn (content &TableLikeContent) info() ContentInfo { return content.data.get().info() }

pub interface FilterData {
	identity() u64
}

pub struct FilterStack implements IClone {
	data arc.Arc[FilterData]
}

pub fn filter_stack(data FilterData) FilterStack { return FilterStack{arc.new(data)} }

pub fn (filters &FilterStack) clone() FilterStack { return FilterStack{filters.data.clone()} }

pub fn (filters &FilterStack) identity() u64 { return filters.data.get().identity() }

pub struct FilterSortInput {
pub:
	contents TableLikeContent
	filters  FilterStack
	sorting  ?SortDescription
}

pub interface DisplayToDataMapping {
	get_display_row(data_row u64) ?u64
	get_data_row(display_row u64) ?u64
	visible_row_count() u64
}

pub interface DataEngine {
	contents_info() ContentInfo
	set_contents(contents TableLikeContent)
	clear_filters_for_col(column u64)
	toggle_filter(column u64, value ?string) !
	filter_sort_input() FilterSortInput
	set_d2d_mapping(mapping DisplayToDataMapping)
	get_display_row(data_row u64) ?u64
	get_data_row(display_row u64) ?u64
	visible_row_count() u64
}

pub enum ResourceKind {
	interaction
	columns
	list
	focus
}

pub interface ResourceApi {
	release(id u64, kind ResourceKind)
}

pub struct NativeResource implements Owned, Drop {
pub:
	id   u64
	kind ResourceKind
mut:
	api      arc.Arc[ResourceApi]
	released bool
}

pub fn native_resource(id u64, kind ResourceKind, api ResourceApi) NativeResource {
	return NativeResource{ id: id, kind: kind, api: arc.new(api) }
}

fn (mut resource NativeResource) drop() {
	if !resource.released {
		resource.api.get().release(resource.id, resource.kind)
		resource.released = true
	}
	resource.api.drop()
}

pub struct FocusHandle implements IClone {
	owner arc.Arc[NativeResource]
}

pub fn focus_handle(resource NativeResource) FocusHandle { return FocusHandle{arc.new(resource)} }

pub fn (handle &FocusHandle) clone() FocusHandle { return FocusHandle{handle.owner.clone()} }

pub fn (handle &FocusHandle) id() u64 { return handle.owner.get().id }

pub interface TaskApi {
	cancel(id u64)
}

pub struct NativeTask implements Owned, Drop {
pub:
	id u64
mut:
	api    arc.Arc[TaskApi]
	active bool
}

pub fn native_task(id u64, api TaskApi) NativeTask {
	return NativeTask{ id: id, api: arc.new(api), active: true }
}

fn empty_task() NativeTask { return NativeTask{ api: arc.new(TaskApi(MissingServices{})) } }

fn (mut task NativeTask) drop() {
	if task.active {
		task.api.get().cancel(task.id)
		task.active = false
	}
	task.api.drop()
}

// Native GPUI/context/renderer services absent from this source file. Every
// local choice, mutation, cancellation, and completion branch stays in table.v.
pub interface TableHost {
	new_engine() DataEngine
	new_interaction_with_editor_scrollbars() NativeResource
	line_height() f32
	pixel_snap(value f32) f32
	new_focus_handle() FocusHandle
	new_columns(config ColumnConfiguration) NativeResource
	new_list(count u64, alignment_top bool, gap f32, uniform_height f32) NativeResource
	reset_list_uniform(id u64, count u64, height f32)
	column_count(id u64) u64
	replace_columns(id u64, config ColumnConfiguration)
	set_column_configuration(id u64, column u64, width AbsoluteLength, resize ResizeBehavior)
	calculate_row_identifier_column_width(info ContentInfo) f32
	spawn_filter_sort(input FilterSortInput, completion FilterSortCompletion) NativeTask
	notify()
	log_error(message string)
	viewport_height(list_id u64) f32
	scroll_to_reveal_item(list_id u64, row u64)
	rem_size() f32
	pinned_width(columns_id u64, count u64, rem_size f32) f32
	horizontal_scroll(interaction_id u64) ScrollSnapshot
	set_horizontal_offset(interaction_id u64, offset Point)
}

pub struct MissingServices {}

pub fn (host &MissingServices) cancel(id u64) { panic('missing GPUI task cancellation adapter') }

pub fn (host &MissingServices) release(id u64, kind ResourceKind) {
	panic('missing GPUI native resource release adapter')
}

pub fn (host &MissingServices) new_engine() DataEngine {
	panic('missing TableHost.new_engine adapter')
}

pub fn (host &MissingServices) new_interaction_with_editor_scrollbars() NativeResource {
	panic('missing TableHost.new_interaction_with_editor_scrollbars adapter')
}

pub fn (host &MissingServices) line_height() f32 { panic('missing TableHost.line_height adapter') }

pub fn (host &MissingServices) pixel_snap(value f32) f32 {
	panic('missing TableHost.pixel_snap adapter')
}

pub fn (host &MissingServices) new_focus_handle() FocusHandle {
	panic('missing TableHost.new_focus_handle adapter')
}

pub fn (host &MissingServices) new_columns(config ColumnConfiguration) NativeResource {
	panic('missing TableHost.new_columns adapter')
}

pub fn (host &MissingServices) new_list(count u64, alignment_top bool, gap f32, uniform_height f32) NativeResource {
	panic('missing TableHost.new_list adapter')
}

pub fn (host &MissingServices) reset_list_uniform(id u64, count u64, height f32) {
	panic('missing TableHost.reset_list_uniform adapter')
}

pub fn (host &MissingServices) column_count(id u64) u64 {
	panic('missing TableHost.column_count adapter')
}

pub fn (host &MissingServices) replace_columns(id u64, config ColumnConfiguration) {
	panic('missing TableHost.replace_columns adapter')
}

pub fn (host &MissingServices) set_column_configuration(id u64, column u64, width AbsoluteLength, resize ResizeBehavior) {
	panic('missing TableHost.set_column_configuration adapter')
}

pub fn (host &MissingServices) calculate_row_identifier_column_width(info ContentInfo) f32 {
	panic('missing TableHost.calculate_row_identifier_column_width adapter')
}

pub fn (host &MissingServices) spawn_filter_sort(input FilterSortInput, completion FilterSortCompletion) NativeTask {
	panic('missing TableHost.spawn_filter_sort adapter')
}

pub fn (host &MissingServices) notify() { panic('missing TableHost.notify adapter') }

pub fn (host &MissingServices) log_error(message string) {
	panic('missing TableHost.log_error adapter')
}

pub fn (host &MissingServices) viewport_height(list_id u64) f32 {
	panic('missing TableHost.viewport_height adapter')
}

pub fn (host &MissingServices) scroll_to_reveal_item(list_id u64, row u64) {
	panic('missing TableHost.scroll_to_reveal_item adapter')
}

pub fn (host &MissingServices) rem_size() f32 { panic('missing TableHost.rem_size adapter') }

pub fn (host &MissingServices) pinned_width(columns_id u64, count u64, rem_size f32) f32 {
	panic('missing TableHost.pinned_width adapter')
}

pub fn (host &MissingServices) horizontal_scroll(interaction_id u64) ScrollSnapshot {
	panic('missing TableHost.horizontal_scroll adapter')
}

pub fn (host &MissingServices) set_horizontal_offset(interaction_id u64, offset Point) {
	panic('missing TableHost.set_horizontal_offset adapter')
}

pub fn (host &MissingServices) contents_info() ContentInfo {
	panic('missing DataEngine.contents_info adapter')
}

pub fn (host &MissingServices) set_contents(contents TableLikeContent) {
	panic('missing DataEngine.set_contents adapter')
}

pub fn (host &MissingServices) clear_filters_for_col(column u64) {
	panic('missing DataEngine.clear_filters_for_col adapter')
}

pub fn (host &MissingServices) toggle_filter(column u64, value ?string) ! {
	panic('missing DataEngine.toggle_filter adapter')
}

pub fn (host &MissingServices) filter_sort_input() FilterSortInput {
	panic('missing DataEngine.filter_sort_input adapter')
}

pub fn (host &MissingServices) set_d2d_mapping(mapping DisplayToDataMapping) {
	panic('missing DataEngine.set_d2d_mapping adapter')
}

pub fn (host &MissingServices) get_display_row(data_row u64) ?u64 {
	panic('missing DataEngine.get_display_row adapter')
}

pub fn (host &MissingServices) get_data_row(display_row u64) ?u64 {
	panic('missing DataEngine.get_data_row adapter')
}

pub fn (host &MissingServices) visible_row_count() u64 {
	panic('missing DataEngine.visible_row_count adapter')
}
