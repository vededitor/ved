// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:7356. Dynamic discriminants retain the enum's exact tag;
// the data-carrying enum itself stays in terminal.project.shell.
fn terminal_pick_shell_discriminant(settings &SettingsContent, _ &PageContext) ?Value {
	shell := settings.read('terminal.project.shell')?
	return sv_variant(shell.tag, {})
}

// page_data.rs:7416. strum's VariantArray order is declaration order.
fn terminal_shell_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	shell := settings.read('terminal.project.shell')?
	return match shell.tag {
		'System' { 0 }
		'Program' { 1 }
		'WithArguments' { 2 }
		else { return none }
	}
}

fn terminal_default_shell_program() string {
	$if windows {
		return 'powershell.exe'
	} $else {
		return 'sh'
	}
}

// page_data.rs:7367. Resetting a missing terminal leaves it missing.
// Variant changes clone the original program/arguments/title before replacing
// the owned enum, just as the Rust match does before assigning settings_value.
fn terminal_write_shell_discriminant(mut settings SettingsContent, value ?Value, _ &PageContext) {
	chosen := value or {
		if settings.has('terminal') {
			settings.write('terminal.project.shell', none)
		}
		return
	}
	old := settings.read('terminal.project.shell') or { sv_variant('System', {}) }
	default_program := terminal_default_shell_program()
	match chosen.tag {
		'System' {
			settings.write('terminal.project.shell', sv_variant('System', {}))
		}
		'Program' {
			program := match old.tag {
				'Program' { old.payload() or { sv_text(default_program) } }
				'WithArguments' { old.field('program') or { sv_text(default_program) } }
				else { sv_text(default_program) }
			}
			settings.write('terminal.project.shell', sv_variant('Program', {
				'value': program
			}))
		}
		'WithArguments' {
			mut program := sv_text(default_program)
			mut args := sv_list([]Value{})
			mut title := ?Value(none)
			match old.tag {
				'Program' {
					program = old.payload() or { sv_text(default_program) }
				}
				'WithArguments' {
					program = old.field('program') or { sv_text(default_program) }
					args = old.field('args') or { sv_list([]Value{}) }
					title = old.field('title_override')
				}
				else {}
			}
			mut fields := {
				'program': program
				'args':    args
			}
			if title_override := title {
				fields['title_override'] = title_override
			}
			settings.write('terminal.project.shell', sv_variant('WithArguments', fields))
		}
		else {}
	}
}

fn terminal_ensure_settings(mut settings SettingsContent) {
	if !settings.has('terminal') {
		settings.write('terminal', sv_object({}))
	}
}

// page_data.rs:7438,7443. Only the Program variant exposes a tuple payload.
fn terminal_pick_shell_program(settings &SettingsContent, _ &PageContext) ?Value {
	shell := settings.read('terminal.project.shell')?
	if shell.tag != 'Program' {
		return none
	}
	return shell.payload()
}

fn terminal_write_shell_program(mut settings SettingsContent, value ?Value, _ &PageContext) {
	program := value or { return }
	terminal_ensure_settings(mut settings)
	mut shell := settings.read('terminal.project.shell') or { return }
	if shell.tag != 'Program' {
		return
	}
	shell.fields['value'] = program
	settings.write('terminal.project.shell', shell)
}

// page_data.rs:7469,7475. Creating terminal defaults precedes the variant
// check, but an absent proposed program leaves the content untouched.
fn terminal_pick_shell_with_arguments_program(settings &SettingsContent, _ &PageContext) ?Value {
	shell := settings.read('terminal.project.shell')?
	if shell.tag != 'WithArguments' {
		return none
	}
	return shell.field('program')
}

fn terminal_write_shell_with_arguments_program(mut settings SettingsContent, value ?Value, _ &PageContext) {
	program := value or { return }
	terminal_ensure_settings(mut settings)
	mut shell := settings.read('terminal.project.shell') or { return }
	if shell.tag != 'WithArguments' {
		return
	}
	shell.fields['program'] = program
	settings.write('terminal.project.shell', shell)
}

// page_data.rs:7503,7509. These callbacks are retained even though the source
// marks the Arguments UI field unimplemented.
fn terminal_pick_shell_arguments(settings &SettingsContent, _ &PageContext) ?Value {
	shell := settings.read('terminal.project.shell')?
	if shell.tag != 'WithArguments' {
		return none
	}
	return shell.field('args')
}

fn terminal_write_shell_arguments(mut settings SettingsContent, value ?Value, _ &PageContext) {
	args := value or { return }
	terminal_ensure_settings(mut settings)
	mut shell := settings.read('terminal.project.shell') or { return }
	if shell.tag != 'WithArguments' {
		return
	}
	shell.fields['args'] = args
	settings.write('terminal.project.shell', shell)
}

// page_data.rs:7536,7544. The default empty string applies only inside the
// matching variant; an empty write clears the optional title override.
fn terminal_pick_shell_title(settings &SettingsContent, _ &PageContext) ?Value {
	shell := settings.read('terminal.project.shell')?
	if shell.tag != 'WithArguments' {
		return none
	}
	return shell.field('title_override') or { sv_text('') }
}

fn terminal_write_shell_title(mut settings SettingsContent, value ?Value, _ &PageContext) {
	terminal_ensure_settings(mut settings)
	mut shell := settings.read('terminal.project.shell') or { return }
	if shell.tag != 'WithArguments' {
		return
	}
	if title := value {
		if title.text.len > 0 {
			shell.fields['title_override'] = title
		} else {
			shell.fields.delete('title_override')
		}
	} else {
		shell.fields.delete('title_override')
	}
	settings.write('terminal.project.shell', shell)
}

// page_data.rs:7573,7584,7622. WorkingDirectory variants retain declaration order.
fn terminal_pick_working_directory_discriminant(settings &SettingsContent, _ &PageContext) ?Value {
	directory := settings.read('terminal.project.working_directory')?
	return sv_variant(directory.tag, {})
}

fn terminal_working_directory_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	directory := settings.read('terminal.project.working_directory')?
	return match directory.tag {
		'CurrentFileDirectory' { 0 }
		'CurrentProjectDirectory' { 1 }
		'FirstProjectDirectory' { 2 }
		'AlwaysHome' { 3 }
		'Always' { 4 }
		else { return none }
	}
}

fn terminal_write_working_directory_discriminant(mut settings SettingsContent, value ?Value, _ &PageContext) {
	chosen := value or {
		if settings.has('terminal') {
			settings.write('terminal.project.working_directory', none)
		}
		return
	}
	old := settings.read('terminal.project.working_directory') or {
		sv_variant('CurrentProjectDirectory', {})
	}
	match chosen.tag {
		'CurrentFileDirectory', 'CurrentProjectDirectory', 'FirstProjectDirectory', 'AlwaysHome' {
			settings.write('terminal.project.working_directory', sv_variant(chosen.tag, {}))
		}
		'Always' {
			if old.tag == 'Always' {
				return
			}
			settings.write('terminal.project.working_directory', sv_variant('Always', {
				'directory': sv_text('')
			}))
		}
		else {}
	}
}

// page_data.rs:7647,7653. None becomes an empty path, but this field cannot
// change an unrelated working-directory variant.
fn terminal_pick_always_directory(settings &SettingsContent, _ &PageContext) ?Value {
	directory := settings.read('terminal.project.working_directory')?
	if directory.tag != 'Always' {
		return none
	}
	return directory.field('directory')
}

fn terminal_write_always_directory(mut settings SettingsContent, value ?Value, _ &PageContext) {
	path := value or { sv_text('') }
	terminal_ensure_settings(mut settings)
	mut directory := settings.read('terminal.project.working_directory') or { return }
	if directory.tag != 'Always' {
		return
	}
	directory.fields['directory'] = path
	settings.write('terminal.project.working_directory', directory)
}

// page_data.rs:8182,8183. This delegates to the translated source-local
// scrollbar fallback helper, preserving the editor scrollbar fallback.
fn terminal_pick_direct_scrollbar(settings &SettingsContent, _ &PageContext) ?Value {
	return settings.read('terminal.scrollbar.show')
}

fn terminal_pick_show_scrollbar(settings &SettingsContent, cx &PageContext) ?Value {
	return show_scrollbar_or_editor(settings, terminal_pick_direct_scrollbar, cx)
}
