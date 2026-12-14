// SPDX-License-Identifier: GPL-3.0-or-later
module fontpicker

import ui
import sync.arc
import modules.settings.settingsnamepicker as names

pub struct FontPickerDelegate {
pub mut:
 state names.NamePicker
}
pub interface FontFamilyCache {
 try_list_font_families() ?[]string
}
pub fn new(current_font string,on_font_changed arc.Arc[names.ChangeCallback],cache &FontFamilyCache) FontPickerDelegate {
 fonts:=cache.try_list_font_families() or {[current_font.clone()]}
 return FontPickerDelegate{state:names.new(fonts,current_font,on_font_changed)}
}
pub fn name() string {return 'font picker'}
pub fn placeholder_text() string {return 'Search fonts…'}
pub fn (picker &FontPickerDelegate) match_count() int {return picker.state.match_count()}
pub fn (picker &FontPickerDelegate) selected_index() int {return picker.state.selected_index}
pub fn (mut picker FontPickerDelegate) set_selected_index(index int,mut host names.Host) {picker.state.set_selected_index(index,mut host)}
pub fn (mut picker FontPickerDelegate) update_matches(query &string,mut host names.Host) {picker.state.update_matches(query,mut host)}
pub fn (picker &FontPickerDelegate) confirm(window u64) {picker.state.confirm(window)}
pub fn (picker &FontPickerDelegate) dismissed(mut host names.Host) {picker.state.dismissed(mut host)}
// Font family must match the candidate being previewed. V UI's host font
// resolver supplies the styled label and preserves its owned text.
pub interface FontHost {
 font_label(string,string,ui.Rect,u32) ui.Element
}
pub fn (picker &FontPickerDelegate) render_match(index int,selected bool,frame ui.Rect,theme names.Theme,host &FontHost) ?ui.Element {
 font:=picker.state.match_name(index) or {return none}
 label:=host.font_label(font.clone(),font,ui.rect(8,0,frame.width-16,frame.height),theme.text)
 return ui.view('font-${index}',frame,ui.BoxStyle{bg:if selected{theme.selected}else{theme.bg},radius:4},[label])
}
pub fn font_picker(current_font string,on_font_changed arc.Arc[names.ChangeCallback],cache &FontFamilyCache) FontPickerDelegate {
 return new(current_font,on_font_changed,cache)
}
pub fn picker_options() names.PickerOptions {return names.PickerOptions{}}
