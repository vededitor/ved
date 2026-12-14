// SPDX-License-Identifier: GPL-3.0-or-later
module mentioncrease

pub struct MissingUi2Host {}
pub fn (mut _ MissingUi2Host) open_abs_path_at_point(_ u64, _ string, _ ?Point) ! { return error('mentioncrease: open_abs_path_at_point UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) open_abs_path(_ u64, _ string, _ bool) ! { return error('mentioncrease: open_abs_path UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) open_url(_ string) ! { return error('mentioncrease: open_url UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) show_toast(_ u64, _ Toast) ! { return error('mentioncrease: show_toast UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) slugify_skill_name(_ &string) !OptionalText { return error('mentioncrease: slugify_skill_name UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) global_skills_dir() !string { return error('mentioncrease: global_skills_dir UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) project_is_local(_ u64) !bool { return error('mentioncrease: project_is_local UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) local_file_exists(_ &string) !bool { return error('mentioncrease: local_file_exists UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) load_local_file(_ &string) !string { return error('mentioncrease: load_local_file UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) builtin_skill_content(_ &string) !OptionalText { return error('mentioncrease: builtin_skill_content UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) create_local_buffer(_ string) !BufferHandle { return error('mentioncrease: create_local_buffer UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) schedule_language(_ BufferHandle, _ string) ! { return error('mentioncrease: schedule_language UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) create_editor(_ BufferHandle, _ bool, _ string) !EditorHandle { return error('mentioncrease: create_editor UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) active_pane(_ u64) !u64 { return error('mentioncrease: active_pane UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) add_item(_ u64, _ u64, _ EditorHandle, _ bool, _ bool) ! { return error('mentioncrease: add_item UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) find_project_entry(_ u64, _ &string) !OptionalId { return error('mentioncrease: find_project_entry UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) reveal_entry(_ u64, _ u64) ! { return error('mentioncrease: reveal_entry UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) agent_panel(_ u64) !OptionalId { return error('mentioncrease: agent_panel UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) thread_id_for_session(_ &string) !OptionalId { return error('mentioncrease: thread_id_for_session UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) load_native_thread(_ u64, _ u64, _ string, _ bool, _ string) ! { return error('mentioncrease: load_native_thread UI2/sibling adapter is not connected') }
pub fn (mut _ MissingUi2Host) open_thread(_ u64, _ string, _ string) ! { return error('mentioncrease: open_thread UI2/sibling adapter is not connected') }
