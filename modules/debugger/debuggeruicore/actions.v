// SPDX-License-Identifier: GPL-3.0-or-later
module debuggeruicore

// Let's see the diff-test in action.
pub enum Action {
	/// Starts a new debugging session.
	start
	/// Continues all threads until the next breakpoint.
	continue_program
	/// Continues the selected thread until the next breakpoint.
	continue_thread
	/// Detaches the debugger from the running process.
	detach
	/// Pauses the currently running program.
	pause
	/// Restarts the current debugging session.
	restart
	/// Reruns the current debugging session with the same configuration.
	rerun_session
	/// Steps into the next function call.
	step_into
	/// Steps over the current line.
	step_over
	/// Steps out of the current function.
	step_out
	/// Steps back to the previous statement.
	step_back
	/// Stops the debugging session.
	stop
	/// Toggles whether to ignore all breakpoints.
	toggle_ignore_breakpoints
	/// Clears all breakpoints in the project.
	clear_all_breakpoints
	/// Focuses on the debugger console panel.
	focus_console
	/// Focuses on the variables panel.
	focus_variables
	/// Focuses on the breakpoint list panel.
	focus_breakpoint_list
	/// Focuses on the call stack frames panel.
	focus_frames
	/// Focuses on the loaded modules panel.
	focus_modules
	/// Focuses on the loaded sources panel.
	focus_loaded_sources
	/// Focuses on the terminal panel.
	focus_terminal
	/// Toggles the thread picker dropdown.
	toggle_thread_picker
	/// Toggles the session picker dropdown.
	toggle_session_picker
	/// Reruns the last debugging session.
	rerun
	/// Toggles expansion of the selected item in the debugger UI.
	toggle_expand_item
	/// Toggle the user frame filter in the stack frame list
	/// When toggled on, only frames from the user's code are shown
	/// When toggled off, all frames are shown
	toggle_user_frames
	/// Set a data breakpoint on the selected variable or memory region.
	toggle_data_breakpoint
	/// Copies debug adapter launch arguments to clipboard.
	copy_debug_adapter_arguments
	spawn
	toggle_focus
	toggle_panel
	shutdown_debug_adapters
	run_to_cursor
	evaluate_selected_text
}

pub struct ActionDefinition implements IClone {
pub:
	action              Action
	namespace           string
	name                string
	description         string
	deprecated_aliases  []string
	deny_unknown_fields bool
}

pub fn action_definitions() []ActionDefinition {
	return [
		ActionDefinition{ action: .start, namespace: 'debugger', name: 'Start', description: 'Starts a new debugging session.' },
		ActionDefinition{ action: .continue_program, namespace: 'debugger', name: 'Continue', description: 'Continues all threads until the next breakpoint.' },
		ActionDefinition{ action: .continue_thread, namespace: 'debugger', name: 'ContinueThread', description: 'Continues the selected thread until the next breakpoint.' },
		ActionDefinition{ action: .detach, namespace: 'debugger', name: 'Detach', description: 'Detaches the debugger from the running process.' },
		ActionDefinition{ action: .pause, namespace: 'debugger', name: 'Pause', description: 'Pauses the currently running program.' },
		ActionDefinition{ action: .restart, namespace: 'debugger', name: 'Restart', description: 'Restarts the current debugging session.' },
		ActionDefinition{ action: .rerun_session, namespace: 'debugger', name: 'RerunSession', description: 'Reruns the current debugging session with the same configuration.' },
		ActionDefinition{ action: .step_into, namespace: 'debugger', name: 'StepInto', description: 'Steps into the next function call.' },
		ActionDefinition{ action: .step_over, namespace: 'debugger', name: 'StepOver', description: 'Steps over the current line.' },
		ActionDefinition{ action: .step_out, namespace: 'debugger', name: 'StepOut', description: 'Steps out of the current function.' },
		ActionDefinition{ action: .step_back, namespace: 'debugger', name: 'StepBack', description: 'Steps back to the previous statement.' },
		ActionDefinition{ action: .stop, namespace: 'debugger', name: 'Stop', description: 'Stops the debugging session.' },
		ActionDefinition{ action: .toggle_ignore_breakpoints, namespace: 'debugger', name: 'ToggleIgnoreBreakpoints', description: 'Toggles whether to ignore all breakpoints.' },
		ActionDefinition{ action: .clear_all_breakpoints, namespace: 'debugger', name: 'ClearAllBreakpoints', description: 'Clears all breakpoints in the project.' },
		ActionDefinition{ action: .focus_console, namespace: 'debugger', name: 'FocusConsole', description: 'Focuses on the debugger console panel.' },
		ActionDefinition{ action: .focus_variables, namespace: 'debugger', name: 'FocusVariables', description: 'Focuses on the variables panel.' },
		ActionDefinition{ action: .focus_breakpoint_list, namespace: 'debugger', name: 'FocusBreakpointList', description: 'Focuses on the breakpoint list panel.' },
		ActionDefinition{ action: .focus_frames, namespace: 'debugger', name: 'FocusFrames', description: 'Focuses on the call stack frames panel.' },
		ActionDefinition{ action: .focus_modules, namespace: 'debugger', name: 'FocusModules', description: 'Focuses on the loaded modules panel.' },
		ActionDefinition{ action: .focus_loaded_sources, namespace: 'debugger', name: 'FocusLoadedSources', description: 'Focuses on the loaded sources panel.' },
		ActionDefinition{ action: .focus_terminal, namespace: 'debugger', name: 'FocusTerminal', description: 'Focuses on the terminal panel.' },
		ActionDefinition{ action: .toggle_thread_picker, namespace: 'debugger', name: 'ToggleThreadPicker', description: 'Toggles the thread picker dropdown.' },
		ActionDefinition{ action: .toggle_session_picker, namespace: 'debugger', name: 'ToggleSessionPicker', description: 'Toggles the session picker dropdown.' },
		ActionDefinition{ action: .rerun, namespace: 'debugger', name: 'Rerun', description: 'Reruns the last debugging session.', deprecated_aliases: ['debugger::RerunLastSession'] },
		ActionDefinition{ action: .toggle_expand_item, namespace: 'debugger', name: 'ToggleExpandItem', description: 'Toggles expansion of the selected item in the debugger UI.' },
		ActionDefinition{ action: .toggle_user_frames, namespace: 'debugger', name: 'ToggleUserFrames', description: "Toggle the user frame filter in the stack frame list\nWhen toggled on, only frames from the user's code are shown\nWhen toggled off, all frames are shown" },
		ActionDefinition{ action: .toggle_data_breakpoint, namespace: 'debugger', name: 'ToggleDataBreakpoint', description: 'Set a data breakpoint on the selected variable or memory region.', deny_unknown_fields: true },
		ActionDefinition{ action: .copy_debug_adapter_arguments, namespace: 'dev', name: 'CopyDebugAdapterArguments', description: 'Copies debug adapter launch arguments to clipboard.' },
	]
}

pub enum DataBreakpointAccessType {
	read
	read_write
	write
}

/// Set a data breakpoint on the selected variable or memory region.
// The host action/JSON-schema adapter uses deny_unknown_fields and defaults
// omitted access_type to none, matching the original serde declaration.
pub struct ToggleDataBreakpoint {
pub:
	/// The type of data breakpoint
	/// Read & Write
	/// Read
	/// Write
	access_type ?DataBreakpointAccessType
}
