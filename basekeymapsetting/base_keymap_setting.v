// Zed crates/settings/src/base_keymap_setting.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module basekeymapsetting

// Base key bindings scheme. Base keymaps can be overridden with user keymaps.
//
// Default: Zed
pub enum BaseKeymap {
	zed
	vscode
	jet_brains
	sublime_text
	atom
	text_mate
	emacs
	cursor
	none
}

// Sibling settings_content adapter. Replace with its canonical definition.
pub enum BaseKeymapContent {
	zed
	vscode
	jet_brains
	sublime_text
	atom
	text_mate
	emacs
	cursor
	none
}

pub fn from_content(value BaseKeymapContent) BaseKeymap {
	return match value {
		.zed { .zed }
		.vscode { .vscode }
		.jet_brains { .jet_brains }
		.sublime_text { .sublime_text }
		.atom { .atom }
		.text_mate { .text_mate }
		.emacs { .emacs }
		.cursor { .cursor }
		.none { .none }
	}
}

pub fn (value BaseKeymap) into_content() BaseKeymapContent {
	return match value {
		.zed { .zed }
		.vscode { .vscode }
		.jet_brains { .jet_brains }
		.sublime_text { .sublime_text }
		.atom { .atom }
		.text_mate { .text_mate }
		.emacs { .emacs }
		.cursor { .cursor }
		.none { .none }
	}
}

pub fn (value BaseKeymap) str() string {
	return match value {
		.zed { 'Zed' }
		.vscode { 'VS Code' }
		.jet_brains { 'JetBrains' }
		.sublime_text { 'Sublime Text' }
		.atom { 'Atom' }
		.text_mate { 'TextMate' }
		.emacs { 'Emacs (beta)' }
		.cursor { 'Cursor (beta)' }
		.none { 'None' }
	}
}

pub struct KeymapOption {
pub:
	name string
	value BaseKeymap
}

pub fn options() []KeymapOption {
	mut result := [
		KeymapOption{'Zed (Default)', .zed},
		KeymapOption{'VS Code', .vscode},
		KeymapOption{'Atom', .atom},
		KeymapOption{'JetBrains', .jet_brains},
		KeymapOption{'Sublime Text', .sublime_text},
		KeymapOption{'Emacs (beta)', .emacs},
	]
	$if macos {
		result << KeymapOption{'TextMate', .text_mate}
	}
	result << KeymapOption{'Cursor', .cursor}
	return result
}

pub fn (value BaseKeymap) asset_path() ?string {
	$if macos {
		return match value {
			.jet_brains { 'keymaps/macos/jetbrains.json' }
			.sublime_text { 'keymaps/macos/sublime_text.json' }
			.atom { 'keymaps/macos/atom.json' }
			.text_mate { 'keymaps/macos/textmate.json' }
			.emacs { 'keymaps/macos/emacs.json' }
			.cursor { 'keymaps/macos/cursor.json' }
			.vscode { 'keymaps/macos/vscode.json' }
			.zed, .none { none }
		}
	} $else {
		return match value {
			.jet_brains { 'keymaps/linux/jetbrains.json' }
			.sublime_text { 'keymaps/linux/sublime_text.json' }
			.atom { 'keymaps/linux/atom.json' }
			.emacs { 'keymaps/linux/emacs.json' }
			.cursor { 'keymaps/linux/cursor.json' }
			.vscode { 'keymaps/linux/vscode.json' }
			.text_mate, .zed, .none { none }
		}
	}
}

pub fn names() []string {
	mut result := []string{}
	for option in options() {
		result << option.name.clone()
	}
	return result
}

pub fn from_names(option &string) BaseKeymap {
	for entry in options() {
		if entry.name == *option {
			return entry.value
		}
	}
	return .zed
}

// Placeholder for the registered settings content supplied by the sibling module.
pub struct SettingsContent {
pub:
	base_keymap ?BaseKeymapContent
}

pub fn from_settings(s &SettingsContent) BaseKeymap {
	value := s.base_keymap or { panic('base_keymap missing from settings') }
	return from_content(value)
}
