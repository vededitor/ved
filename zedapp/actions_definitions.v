// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// Source action-type declarations, including the debug-only third macro.
pub fn builtin_action_definitions(debug_build bool) []ActionDefinition {
	mut result := []ActionDefinition{}
	result << ActionDefinition{ namespace: 'zed', name: 'Hide', description: 'Hides the application window.' }
	result << ActionDefinition{ namespace: 'zed', name: 'HideOthers', description: 'Hides all other application windows.' }
	result << ActionDefinition{ namespace: 'zed', name: 'Minimize', description: 'Minimizes the current window.' }
	result << ActionDefinition{ namespace: 'zed', name: 'OpenDefaultSettings', description: 'Opens the default settings file.' }
	result << ActionDefinition{ namespace: 'zed', name: 'OpenProjectSettingsFile', description: 'Opens project-specific settings file.' }
	result << ActionDefinition{ namespace: 'zed', name: 'OpenTasks', description: 'Opens the tasks panel.' }
	result << ActionDefinition{ namespace: 'zed', name: 'OpenDebugTasks', description: 'Opens debug tasks configuration.' }
	result << ActionDefinition{ namespace: 'zed', name: 'ShowDefaultSemanticTokenRules', description: 'Shows the default semantic token rules (read-only).' }
	result << ActionDefinition{ namespace: 'zed', name: 'ShowAll', description: 'Shows all hidden windows.' }
	result << ActionDefinition{ namespace: 'zed', name: 'ToggleFullScreen', description: 'Toggles fullscreen mode.' }
	result << ActionDefinition{ namespace: 'zed', name: 'Zoom', description: 'Zooms the window.' }
	result << ActionDefinition{ namespace: 'zed', name: 'TestPanic', description: 'Triggers a test panic for debugging.' }
	result << ActionDefinition{ namespace: 'zed', name: 'TestCrash', description: 'Triggers a hard crash for debugging.' }
	result << ActionDefinition{ namespace: 'dev', name: 'OpenUrlPrompt', description: 'Opens a prompt to enter a URL to open.' }
	result << ActionDefinition{ namespace: 'dev', name: 'DumpAccessibilityTree', description: 'Dumps the current accessibility tree (the last update sent to the\nplatform adapter) to a new buffer as JSON, for debugging what is\nexposed to assistive technology.' }
	result << ActionDefinition{ namespace: 'dev', name: 'CopyAccessibilityTree', description: 'Copies the current accessibility tree to the clipboard as JSON,\nwithout opening a buffer. See [`DumpAccessibilityTree`].' }
	if debug_build {
		result << ActionDefinition{ namespace: 'dev', name: 'ShowWorkspaceError', description: 'Show an error on the workspace level.' }
	}
	return result
}
