// SPDX-License-Identifier: GPL-3.0-or-later
module editorconfig

import sync.arc

pub struct MissingUi2Host {}
fn missing() { panic('editorconfig: ui2 editor host is not connected') }
pub fn (mut host MissingUi2Host) create_style() !EditorStyle { return error('editorconfig: create_style adapter is not connected') }
pub fn (mut host MissingUi2Host) settings() EditorSettings { missing(); return EditorSettings{} }
pub fn (mut host MissingUi2Host) override_settings(_ EditorSettings) { missing() }
pub fn (mut host MissingUi2Host) language_settings() LanguageSettings { missing(); return LanguageSettings{} }
pub fn (mut host MissingUi2Host) notify() { missing() }
pub fn (mut host MissingUi2Host) breadcrumbs_changed() { missing() }
pub fn (mut host MissingUi2Host) set_font(_ u64, _ &string, _ f32) !bool { return error('editorconfig: display map is not connected') }
pub fn (mut host MissingUi2Host) set_wrap_width(_ u64, _ ?f32) !bool { return error('editorconfig: display map is not connected') }
pub fn (mut host MissingUi2Host) set_soft_wrap_indent(_ u64, _ int) !bool { return error('editorconfig: display map is not connected') }
pub fn (mut host MissingUi2Host) inlay_hint_visibility_changed() { missing() }
pub fn (mut host MissingUi2Host) create_minimap_with_show_override() !arc.Arc[NativeResource] { return error('editorconfig: minimap adapter is not connected') }
pub fn (mut host MissingUi2Host) update_tab_bar_setting(_ bool) ! { return error('editorconfig: settings file adapter is not connected') }
