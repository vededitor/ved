module workspace

pub fn WindowTitleNeeds.from_template(template string) WindowTitleNeeds {
	return WindowTitleNeeds{
		file_path:     template.contains(r'${filePath}')
		relative_path: template.contains(r'${relativePath}')
		file_stem:     template.contains(r'${fileStem}')
		remote:        template.contains(r'${remoteName}') || template.contains(r'${remoteHost}')
		app_name:      template.contains(r'${appName}')
		branch:        template.contains(r'${branch}')
	}
}

pub fn (context &WindowTitleContext) value_for(variable string) ?string {
	return match variable {
		'projectName' { context.project_name.clone() }
		'fileName' { context.file_name }
		'filePath' { context.file_path }
		'relativePath' { context.relative_path }
		'fileStem' { context.file_stem }
		'remoteName' { context.remote_name }
		'remoteHost' { context.remote_host }
		'appName' { context.app_name.clone() }
		'branch' { context.branch }
		// Unknown placeholders collapse like missing values so imported and
		// native templates follow the same rendering rules.
		else { none }
	}
}

pub fn parse_window_title_format(template string) []WindowTitleTemplatePart {
	mut parts := []WindowTitleTemplatePart{}
	mut start := 0
	// Keep this placeholder scan in sync with the importer in
	// settings/src/vscode_import.rs.
	for start < template.len {
		offset := template[start..].index(r'${') or { break }
		variable_start := start + offset
		if variable_start > start {
			parts << WindowTitleTemplatePart{ kind: .literal, text: template[start..variable_start].clone() }
		}
		content_start := variable_start + 2
		content_end_offset := template[content_start..].index('}') or {
			parts << WindowTitleTemplatePart{ kind: .literal, text: template[variable_start..].clone() }
			return parts
		}
		content_end := content_start + content_end_offset
		variable := template[content_start..content_end].clone()
		parts << WindowTitleTemplatePart{ kind: if variable == 'separator' {
			.separator
		} else {
			.variable
		}, text: variable }
		start = content_end + 1
	}
	if start < template.len {
		parts << WindowTitleTemplatePart{ kind: .literal, text: template[start..].clone() }
	}
	return parts
}

pub fn render_window_title_format(template string, separator string, context &WindowTitleContext) string {
	parts := parse_window_title_format(template)
	mut segments := []string{}
	mut current_segment := ''
	for part in parts {
		match part.kind {
			.literal { current_segment += part.text }
			.variable {
				if value := context.value_for(part.text) { current_segment += value }
			}
			.separator {
				if current_segment.len > 0 {
					segments << current_segment.clone()
					current_segment = ''
				}
			}
		}
	}
	if current_segment.len > 0 { segments << current_segment.clone() }
	return segments.join(separator)
}

pub fn Open.default() Open { return Open{} }

pub fn default_1() int { return 1 }

pub fn default_right() SplitDirection { return .right }

pub fn Toast.new(id string, message string) Toast {
	return Toast{ id: id.clone(), message: message.clone() }
}

pub fn (toast Toast) on_click(message string, action string) Toast {
	mut result := toast.clone()
	result.click_message = message.clone()
	result.click_action = action.clone()
	return result
}

pub fn (toast Toast) autohide() Toast {
	mut result := toast.clone()
	result.auto_hide = true
	return result
}

pub fn (toast &Toast) eq(other &Toast) bool {
	return toast.id == other.id && toast.message == other.message && (toast.click_action != none) == (other.click_action != none)
}

pub fn WorkspaceId.from_i64(value i64) WorkspaceId { return WorkspaceId{ value: value } }

pub fn (id WorkspaceId) to_i64() i64 { return id.value }

pub fn (id WorkspaceId) bind(mut statement WorkspaceStatement, start_index int) !int {
	if statement.error != '' { return error(statement.error) }
	statement.columns[start_index] = id.value
	return start_index + 1
}

pub fn WorkspaceId.column(statement &WorkspaceStatement, start_index int) !(WorkspaceId, int) {
	if statement.error != '' {
		return error('Failed to read WorkspaceId at index ${start_index}: ${statement.error}')
	}
	value := statement.columns[start_index] or { return error('Failed to read WorkspaceId at index ${start_index}') }
	return WorkspaceId{ value: value }, start_index + 1
}

pub fn AppState.global(cx &WorkspaceContext) !AppState {
	return cx.app_state or { return error('GlobalAppState is not installed') }
}

pub fn AppState.try_global(cx &WorkspaceContext) ?AppState { return cx.app_state }

pub fn AppState.set_global(state AppState, mut cx WorkspaceContext) { cx.app_state = state.clone() }

pub fn DelayedDebouncedEditAction.new() DelayedDebouncedEditAction {
	return DelayedDebouncedEditAction{}
}

pub fn (mut action DelayedDebouncedEditAction) fire_new(delay_ms i64, callback string, mut window Window, mut cx WorkspaceContext) {
	if cancel_id := action.cancel_id { cx.emit('cancel_debounced_edit', cancel_id, {}) }
	action.previous_task_id = action.task_id
	action.cancel_id = cx.allocate_id()
	action.task_id = cx.allocate_id()
	action.deadline_ms = cx.now_ms + delay_ms
	action.action = callback.clone()
	action.pending = true
	cx.emit('schedule_debounced_edit', action.task_id or { u64(0) }, {
		'window':      window.id.str()
		'deadline_ms': action.deadline_ms.str()
		'wait_for':    (action.previous_task_id or { u64(0) }).str()
	})
}

// The previous invocation finishes before the timer is selected; cancellation
// wins over a ready timer, mirroring select_biased in the Rust implementation.
pub fn (mut action DelayedDebouncedEditAction) complete_wait(previous_finished bool, cancelled bool, mut self Workspace, mut window Window, mut cx WorkspaceContext) {
	if !action.pending || !previous_finished { return }
	if cancelled {
		action.pending = false
		return
	}
	if cx.now_ms < action.deadline_ms { return }
	action.pending = false
	cx.emit('invoke_edit_action', self.id, {
		'action': action.action
		'window': window.id.str()
		'task':   (action.task_id or { u64(0) }).str()
	})
}

// These provider methods are explicit external-module placeholders. Task IDs
// retain asynchronous identity and allow a host to attach real implementations.
pub fn (provider &TerminalProviderAdapter) spawn(task SpawnInTerminal, mut window Window, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('terminal_spawn', provider.id, {
		'task':    id.str()
		'command': task.command
		'cwd':     task.cwd
		'window':  window.id.str()
	})
	return id
}

pub fn (provider &DebuggerProviderAdapter) start_session(definition DebugScenario, task_context SharedTaskContext, active_buffer ?u64, worktree_id ?u64, mut window Window, mut cx WorkspaceContext) {
	// active_buffer resolves a build task's name against language-specific tasks.
	cx.emit('debug_start_session', provider.id, {
		'name':          definition.name
		'configuration': definition.configuration
		'active_buffer': (active_buffer or { u64(0) }).str()
		'worktree_id':   (worktree_id or { u64(0) }).str()
		'context':       task_context.values.str()
		'window':        window.id.str()
	})
}

pub fn (provider &DebuggerProviderAdapter) spawn_task_or_modal(mut self Workspace, action string, mut window Window, mut cx WorkspaceContext) {
	cx.emit('debug_spawn_task_or_modal', provider.id, {
		'workspace': self.id.str()
		'action':    action
		'window':    window.id.str()
	})
}

pub fn (mut provider DebuggerProviderAdapter) task_scheduled(mut cx WorkspaceContext) {
	provider.debug_scheduled_last = false
	cx.emit('debug_task_scheduled', provider.id, {})
}

pub fn (mut provider DebuggerProviderAdapter) debug_scenario_scheduled(mut cx WorkspaceContext) {
	provider.debug_scheduled_last = true
	cx.emit('debug_scenario_scheduled', provider.id, {})
}

pub fn (provider &DebuggerProviderAdapter) debug_scenario_scheduled_last() bool {
	return provider.debug_scheduled_last
}

pub fn (provider &DebuggerProviderAdapter) active_thread_state() ?string {
	return provider.active_state
}
