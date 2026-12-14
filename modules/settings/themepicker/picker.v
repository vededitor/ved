// SPDX-License-Identifier: GPL-3.0-or-later
module themepicker

import ui
import sync.arc
import modules.settings.settingsnamepicker as names

pub struct ThemePickerDelegate {
pub mut:
 state names.NamePicker
}
pub interface ThemeRegistry {
 list_names() []string
}
pub fn new(current_theme string,on_theme_changed arc.Arc[names.ChangeCallback],registry &ThemeRegistry) ThemePickerDelegate {
 return ThemePickerDelegate{state:names.new(registry.list_names(),current_theme,on_theme_changed)}
}
pub fn name() string {return 'theme picker'}
pub fn placeholder_text() string {return 'Search theme…'}
pub fn (picker &ThemePickerDelegate) match_count() int {return picker.state.match_count()}
pub fn (picker &ThemePickerDelegate) selected_index() int {return picker.state.selected_index}
pub fn (mut picker ThemePickerDelegate) set_selected_index(index int,mut host names.Host) {picker.state.set_selected_index(index,mut host)}
pub fn (mut picker ThemePickerDelegate) update_matches(query &string,mut host names.Host) {picker.state.update_matches(query,mut host)}
pub fn (picker &ThemePickerDelegate) confirm(window u64) {picker.state.confirm(window)}
pub fn (picker &ThemePickerDelegate) dismissed(mut host names.Host) {picker.state.dismissed(mut host)}
pub fn (picker &ThemePickerDelegate) render_match(index int,selected bool,frame ui.Rect,theme names.Theme) ?ui.Element {
 return picker.state.render_match(index,selected,frame,theme)
}
pub fn theme_picker(current_theme string,on_theme_changed arc.Arc[names.ChangeCallback],registry &ThemeRegistry) ThemePickerDelegate {
 return new(current_theme,on_theme_changed,registry)
}
pub fn picker_options() names.PickerOptions {return names.PickerOptions{}}
