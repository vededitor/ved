// SPDX-License-Identifier: GPL-3.0-or-later
module iconthemepicker

import ui
import sync.arc
import modules.settings.settingsnamepicker as names

pub struct IconThemePickerDelegate {
pub mut:
 state names.NamePicker
}
pub interface ThemeRegistry {
 list_icon_themes() []string
}
pub fn new(current_theme string,on_theme_changed arc.Arc[names.ChangeCallback],registry &ThemeRegistry) IconThemePickerDelegate {
 return IconThemePickerDelegate{state:names.new(registry.list_icon_themes(),current_theme,on_theme_changed)}
}
pub fn name() string {return 'icon theme picker'}
pub fn placeholder_text() string {return 'Search icon themes…'}
pub fn (picker &IconThemePickerDelegate) match_count() int {return picker.state.match_count()}
pub fn (picker &IconThemePickerDelegate) selected_index() int {return picker.state.selected_index}
pub fn (mut picker IconThemePickerDelegate) set_selected_index(index int,mut host names.Host) {picker.state.set_selected_index(index,mut host)}
pub fn (mut picker IconThemePickerDelegate) update_matches(query &string,mut host names.Host) {picker.state.update_matches(query,mut host)}
pub fn (picker &IconThemePickerDelegate) confirm(window u64) {picker.state.confirm(window)}
pub fn (picker &IconThemePickerDelegate) dismissed(mut host names.Host) {picker.state.dismissed(mut host)}
pub fn (picker &IconThemePickerDelegate) render_match(index int,selected bool,frame ui.Rect,theme names.Theme) ?ui.Element {
 return picker.state.render_match(index,selected,frame,theme)
}
pub fn icon_theme_picker(current_theme string,on_theme_changed arc.Arc[names.ChangeCallback],registry &ThemeRegistry) IconThemePickerDelegate {
 return new(current_theme,on_theme_changed,registry)
}
pub fn picker_options() names.PickerOptions {return names.PickerOptions{}}
