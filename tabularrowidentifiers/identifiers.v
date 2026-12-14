// Zed crates/tabular_data_preview/src/renderer/row_identifiers.rs.
module tabularrowidentifiers
import ui
pub enum RowIdentDisplayMode {
	// E.g. 1, -, 5 on separate lines.
	vertical
	// E.g. 1-5.
	horizontal
}
pub struct LineNumber {pub: start u64 end u64 is_range bool}
pub fn (line LineNumber) display_string(mode RowIdentDisplayMode) string {
	if !line.is_range {return line.start.str()}
	if mode==.horizontal {return '${line.start}-${line.end}'}
	if line.start+1==line.end {return '${line.start}\n${line.end}'}
	return '${line.start}\n-\n${line.end}'
}
pub enum RowIdentifiers {src_lines row_num}
pub struct TableView {
pub mut:
	numbering_type RowIdentifiers
	line_numbers []LineNumber
	row_count int
	multiline bool
}
fn width_for_number(n u64) f64 {
	digit_count:=n.str().len
	char_width_px:=9.0 // TODO: get real width of the characters
	base_width:=f64(digit_count)*char_width_px
	padding:=20.0
	min_width:=60.0
	return if base_width+padding>min_width {base_width+padding} else {min_width}
}
// Calculate the optimal width for the row identifier column (line numbers or row numbers).
//
// This ensures the column is wide enough to display the largest identifier comfortably,
// but not wastefully wide for small files.
pub fn (view &TableView) calculate_row_identifier_column_width() f64 {
	return if view.numbering_type==.src_lines {view.calculate_line_number_width()} else {view.calculate_row_number_width()}
}
// Calculate width needed for line numbers (can be multi-line)
fn (view &TableView) calculate_line_number_width() f64 {
	// Find the maximum line number that could be displayed
	mut max:=u64(0)
	for line in view.line_numbers {n:=if line.is_range {line.end} else {line.start};if n>max {max=n}}
	return width_for_number(max)
}
// Calculate width needed for sequential row numbers
fn (view &TableView) calculate_row_number_width() f64 {return width_for_number(u64(view.row_count))}
pub interface Host {
	settings_popover(frame ui.Rect) ui.Element
mut:
	sync_column_widths()
	notify()
}
pub fn (mut view TableView) toggle(mut host Host) {
	view.numbering_type=if view.numbering_type==.src_lines {RowIdentifiers.row_num} else {RowIdentifiers.src_lines}
	host.sync_column_widths()
	host.notify()
}
pub fn (view &TableView) create_row_identifier_header(frame ui.Rect,host &Host) ui.Element {
	mut children:=[]ui.Element{}
	if view.line_numbers.len>0 {
		// A dedicated toggle (rather than only exposing this in the settings popover) so
		// toggling shows its effect on the row identifier column immediately, instead of
		// being hidden behind the open popover until it's dismissed.
		icon:=if view.numbering_type==.src_lines {'<> '} else {'#'}
		tooltip:=if view.numbering_type==.src_lines {'Showing file line numbers.\nClick to show sequential row numbers.'} else {'Showing sequential row numbers.\nClick to show file line numbers.'}
		children << ui.with_tooltip(ui.button('row-identifier-toggle',icon,ui.rect(4,0,26,frame.height),ui.BoxStyle{transparent:true},ui.TextStyle{}),tooltip)
	}
	children << host.settings_popover(ui.rect(frame.width-30,0,30,frame.height))
	return ui.view('',frame,ui.BoxStyle{transparent:true},children)
}
pub fn (view &TableView) create_row_identifier_cell(display_row int,data_row int,frame ui.Rect) ui.Element {
	// Fall back to a sequential row number when there is no source line for this row (e.g.
	// content that did not originate from a text buffer, such as a database result set).
	text:=if view.numbering_type==.src_lines && data_row>=0 && data_row<view.line_numbers.len {view.line_numbers[data_row].display_string(if view.multiline {RowIdentDisplayMode.vertical} else {RowIdentDisplayMode.horizontal})} else {(display_row+1).str()}
	return ui.view('',frame,ui.BoxStyle{bg:0x303030},[ui.label('',text,ui.rect(4,0,frame.width-8,frame.height),ui.TextStyle{color:0x999999,align:.center,lines:0})])
}
