// SPDX-License-Identifier: GPL-3.0-or-later
module movetoapplications
pub struct MissingHost {}
fn missing() IError { return error('macOS filesystem/GPUI/workspace adapter is not connected') }
pub fn (_ &MissingHost) read_kvp(_ &string) !OptionalString { return missing() }
pub fn (_ &MissingHost) app_path() !string { return missing() }
pub fn (_ &MissingHost) observe_workspaces(_ WorkspaceObserver) { panic(missing().msg()) }
pub fn (_ &MissingHost) schedule_prompt(_ PromptTask) { panic(missing().msg()) }
pub fn (_ &MissingHost) prompt_info(_ u64, _ &string, _ &string, _ &[]string) !int { return missing() }
pub fn (_ &MissingHost) toggle_installing_modal(_ u64) ! { return missing() }
pub fn (_ &MissingHost) finish_installing_modal(_ u64) ! { return missing() }
pub fn (_ &MissingHost) prompt_error(_ u64, _ &string, _ &string) ! { return missing() }
pub fn (_ &MissingHost) write_kvp(_ string, _ string) ! { return missing() }
pub fn (_ &MissingHost) path_exists(_ &string) bool { panic(missing().msg()) }
pub fn (_ &MissingHost) home_directory() ?string { panic(missing().msg()) }
pub fn (_ &MissingHost) create_dir_all(_ &string) ! { return missing() }
pub fn (_ &MissingHost) run_command(_ &Command) !CommandOutput { return missing() }
pub fn (_ &MissingHost) windows() ![]WindowHandle { return missing() }
pub fn (_ &MissingHost) prepare_windows_to_quit(_ &[]WindowHandle) bool { panic(missing().msg()) }
pub fn (_ &MissingHost) restart_at(_ string) ! { return missing() }
pub fn (_ &MissingHost) emit_dismiss() { panic(missing().msg()) }
pub fn (_ &MissingHost) log_error(_ &string) {}
