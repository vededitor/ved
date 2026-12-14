// Zed crates/tabular_data_preview/src/renderer/settings.rs.
module tabularsettingsmenu
import ui
pub enum VerticalAlignment {top center}
pub enum FilterSortOrder {alpha_then_count count_then_alpha}
pub enum RowRenderMechanism {variable_list uniform_list}
pub struct TableViewSettings {
pub mut:
	vertical_alignment VerticalAlignment
	filter_sort_order FilterSortOrder
	multiline_cells_enabled bool
	rendering_with RowRenderMechanism
	show_perf_metrics_overlay bool
	show_debug_info bool
}
pub enum Action {top center alpha count multiline variable uniform perf positions}
pub struct Entry {
pub:
	label string
	description ?string
	selected bool
	action Action
	header string
	separator bool
}
// Settings related
// Adds a toggleable entry that applies set to the pane's settings when clicked. description,
// when given, shows as a documentation aside explaining what the entry does.
fn toggle_entry(label string,description ?string,selected bool,action Action,header string,separator bool) Entry {
	return Entry{label:label,description:description,selected:selected,action:action,header:header,separator:separator}
}
pub fn settings_entries(s TableViewSettings,dev_tools bool) []Entry {
	mut entries:=[
		toggle_entry('Top','Choose vertical text alignment within cells',s.vertical_alignment==.top,.top,'Text Alignment',false),
		toggle_entry('Center',none,s.vertical_alignment==.center,.center,'',false),
		toggle_entry('A-Z, then Count','Choose how filter values are sorted in the filter menu',s.filter_sort_order==.alpha_then_count,.alpha,'Filter Sort',true),
		toggle_entry('Count, then A-Z',none,s.filter_sort_order==.count_then_alpha,.count,'',false),
		toggle_entry('Display multiline rows','When enabled, row height grows to show all content. When disabled, only the first line is visible — hover a cell to see the rest.',s.multiline_cells_enabled,.multiline,'',true),
	]
	if dev_tools {entries << dev_only_entries(s)}
	return entries
}
fn dev_only_entries(s TableViewSettings) []Entry {
	return [
		toggle_entry('Variable Height','Dev-only section used for debugging purposes.\nWill be removed on public release of the tabular data preview feature',s.rendering_with==.variable_list,.variable,'Dev-only: Rendering Mode',true),
		toggle_entry('Uniform Height',none,s.rendering_with==.uniform_list,.uniform,'',false),
		toggle_entry('Show perf metrics',none,s.show_perf_metrics_overlay,.perf,'',true),
		toggle_entry('Show cell positions',none,s.show_debug_info,.positions,'',false),
	]
}
pub fn (mut s TableViewSettings) apply(action Action) {
	match action {
		.top {s.vertical_alignment=.top}
		.center {s.vertical_alignment=.center}
		.alpha {s.filter_sort_order=.alpha_then_count}
		.count {s.filter_sort_order=.count_then_alpha}
		.multiline {s.multiline_cells_enabled=!s.multiline_cells_enabled}
		.variable {s.rendering_with=.variable_list}
		.uniform {s.rendering_with=.uniform_list}
		.perf {s.show_perf_metrics_overlay=!s.show_perf_metrics_overlay}
		.positions {s.show_debug_info=!s.show_debug_info}
	}
}
pub interface PopoverHost {
mut:
	open_persistent_top_right(entries []Entry)
	notify()
}
pub fn settings_popover_menu(frame ui.Rect) ui.Element {
	return ui.with_tooltip(ui.button('table-settings-trigger','☰',frame,ui.BoxStyle{transparent:true},ui.TextStyle{}),'Table Settings')
}
pub fn open_menu(s TableViewSettings,dev_tools bool,mut host PopoverHost) {host.open_persistent_top_right(settings_entries(s,dev_tools))}
pub fn click(mut s TableViewSettings,action Action,mut host PopoverHost) {s.apply(action);host.notify()}
