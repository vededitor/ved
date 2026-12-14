// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

fn (mut editor Editor) present_file_confirmation() {
	editor.native_file_confirmation = false
	$if macos {
		choice := editor.ask_file_confirmation() or {
			// Leave the editor's keyboard prompt available if AppKit fails.
			editor.report(err.msg())
			return
		}
		editor.resolve_file_confirmation(choice)
	}
}

$if macos {
	fn (mut editor Editor) ask_file_confirmation() !editorplatform.ConfirmationChoice {
		match editor.prompt {
			.confirm_discard {
				title := editor.tab_title(editor.active_tab)
				defer { drop_owned(title) }
				message := '${title} contains unsaved edits. Do you want to save it?'
				defer { drop_owned(message) }
				detail := ''
				return editor.window.confirm_file_action(&message, &detail, 'Save', "Don't Save", false)
			}
			.confirm_overwrite {
				message := 'Replace the existing file?'
				path := editor.pending_save_path.clone()
				defer { drop_owned(path) }
				return editor.window.confirm_file_action(&message, &path, 'Replace', 'Choose Another Path', true)
			}
			.confirm_reload {
				title := editor.tab_title(editor.active_tab)
				defer { drop_owned(title) }
				message := 'Discard changes and reload ${title}?'
				defer { drop_owned(message) }
				detail := 'Reloading reads the current contents of the file from disk.'
				return editor.window.confirm_file_action(&message, &detail, 'Reload', '', true)
			}
			else { return .cancel }
		}
	}
}

fn (mut editor Editor) resolve_file_confirmation(choice editorplatform.ConfirmationChoice) {
	if choice == .cancel {
		editor.cancel_prompt()
		return
	}
	match editor.prompt {
		.confirm_discard {
			if choice == .primary {
				editor.save_document()
			} else {
				editor.finish_pending()
			}
		}
		.confirm_overwrite {
			if choice == .primary {
				editor.save_as_prompt(editor.pending_save_path.clone(), true)
			} else {
				editor.begin_prompt(.save_as, editor.pending_save_path.clone())
				editor.pending_save_path = ''
			}
		}
		.confirm_reload {
			if choice == .primary { editor.reload_document() }
		}
		else {}
	}
}
