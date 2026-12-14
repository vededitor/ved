module debuggernewprocess

struct PreferredAdapter {
	name     string
	rank     int
	position int
}

pub fn (mut modal NewProcessModal) adapter_drop_down_menu(mut host Host, mut cx UiContext) !Ui {
	mut language := []LanguageInfo{}
	if modal.debug_picker.task_contexts.len > 0 && modal.debug_picker.task_contexts[0].get().active_buffer.len > 0 {
		buffer := &modal.debug_picker.task_contexts[0].get().active_buffer[0]
		response := host.invoke(Request{ call: .language_info, entity: buffer.get().id })!
		language = response.language.clone()
	}
	mut adapters := []string{}
	if mut workspace := modal.workspace.upgrade() {
		defer { workspace.drop() }
		response := host.invoke(Request{ call: .enumerate_adapters, entity: workspace.get().id })!
		adapters = response.texts.clone()
	}
	if language.len > 0 {
		mut preferred := []PreferredAdapter{}
		for index, adapter in adapters {
			rank := language[0].debuggers.index(adapter.clone())
			preferred << PreferredAdapter{ name: adapter.clone(), rank: if rank < 0 {
				max_int
			} else {
				rank
			}, position: index }
		}
		preferred.sort_with_compare(fn (left &PreferredAdapter, right &PreferredAdapter) int {
			if left.rank != right.rank { return if left.rank < right.rank { -1 } else { 1 } }
			return left.position - right.position
		})
		adapters = preferred.map(it.name.clone())
		if modal.debugger.len == 0 && adapters.len > 0 { modal.debugger = [adapters[0].clone()] }
	}
	mut entries := []Ui{}
	for adapter in adapters {
		entries << Ui{ kind: 'menu_entry', label: adapter.clone(), clicks: [Click{ action: .select_adapter, target: modal.identity.downgrade(), text: adapter.clone() }] }
	}
	return Ui{ kind: 'dropdown_menu', id: 'dap-adapter-picker', label: if modal.debugger.len == 0 {
		'Select Debugger'
	} else {
		modal.debugger[0].clone()
	}, styles: ['Outlined', 'attach:BottomLeft', 'offset:0,2'], tab_index: 0, children: entries }
}

pub fn (mode &AttachMode) render(mut host Host) !Ui {
	focus := allocate(Request{ call: .focus_handle, entity: mode.attach_picker.get().id }, mut host)!
	return Ui{ kind: 'v_flex', styles: ['w_full', 'track_focus'], retained: [focus,
		mode.attach_picker.clone()] }
}

pub fn (mode &ConfigureMode) render(adapter_menu Ui, mut host Host) !Ui {
	focus := allocate(Request{ call: .focus_handle, entity: mode.program.get().id }, mut host)!
	return Ui{
		kind:     'v_flex'
		styles:   ['tab_group', 'track_focus', 'p_2', 'w_full', 'gap_3']
		actions:  [.tab, .tab_previous]
		retained: [focus]
		children: [
			Ui{ kind: 'h_flex', styles: ['gap_1'], children: [Ui{ kind: 'label', label: 'Debugger:', styles: ['Muted'] },
				adapter_menu] },
			Ui{ kind: 'input', retained: [mode.program.clone()] },
			Ui{ kind: 'input', retained: [mode.cwd.clone()] },
			Ui{ kind: 'switch', id: 'debugger-stop-on-entry', label: 'Stop on Entry', selected: mode.stop_on_entry, tab_index: 3, styles: ['label_position:Start',
				'label_size:Default'], clicks: [Click{ action: .stop_on_entry, target: mode.identity.downgrade() }] },
		]
	}
}

pub fn (mut modal NewProcessModal) render_mode(mut host Host, mut cx UiContext) !Ui {
	menu := modal.adapter_drop_down_menu(mut host, mut cx)!
	return match modal.mode {
		.task {
			Ui{ kind: 'task_picker', retained: [allocate(Request{ call: .task_picker, entity: modal.task_mode.task_modal.get().id }, mut host)!] }
		}
		.attach { modal.attach_mode.render(mut host)! }
		.launch { modal.configure_mode.render(menu, mut host)! }
		.debug {
			Ui{ kind: 'v_flex', styles: ['w:34rem'], retained: [modal.debug_picker.identity.clone()] }
		}
	}
}

pub fn (mut modal NewProcessModal) render(mut host Host, mut cx UiContext) !Ui {
	mut focus := modal.mode_focus_handle(mut host)!
	defer { focus.drop() }
	mut buttons := []Ui{}
	for mode in [NewProcessMode.task, .debug, .attach, .launch] {
		action := match mode {
			.task { Action.activate_task }
			.debug { .activate_debug }
			.attach { .activate_attach }
			.launch { .activate_launch }
		}
		tooltip := match mode {
			.task { 'Run predefined task' }
			.debug { 'Start a predefined debug scenario' }
			.attach { 'Attach the debugger to a running process' }
			.launch { 'Launch a new process with a debugger' }
		}
		buttons << Ui{ kind: 'toggle_button', label: mode.str(), tooltip: tooltip, styles: ['action_tooltip_in_focus'], clicks: [Click{ action: action, target: modal.identity.downgrade(), focus: [focus.clone()] }] }
	}
	mut children := [
		Ui{ kind: 'h_flex', styles: ['p_2', 'pb_0p5', 'w_full'], children: [Ui{ kind: 'toggle_button_group', id: 'debugger-mode-buttons', selected_index: int(modal.mode), styles: [
			'single_row',
			'Outlined',
			'label_size:Default',
			'auto_width',
		], children: buttons }] },
		Ui{ kind: 'v_flex', children: [modal.render_mode(mut host, mut cx)!] },
	]
	if modal.mode == .launch {
		disabled := modal.debugger.len == 0 || input_empty(&modal.configure_mode.program, mut host)!
		children << Ui{
			kind:     'h_flex'
			styles:   ['w_full', 'p_1p5', 'gap_2', 'justify_between', 'border_t_1', 'border_variant']
			children: [
				Ui{ kind: 'button', id: 'edit-custom-debug', label: 'Edit in debug.json', styles: ['key_binding:SecondaryConfirm'], disabled: disabled, clicks: [Click{ action: .save, target: modal.identity.downgrade(), disabled: disabled }] },
				Ui{ kind: 'button', id: 'debugger-spawn', label: 'Start', disabled: disabled, clicks: [Click{ action: .start, target: modal.identity.downgrade(), disabled: disabled }] },
			]
		}
	} else if modal.mode == .attach {
		disabled := modal.debugger.len == 0 || host.invoke(Request{ call: .attach_matches, entity: modal.attach_mode.attach_picker.get().id })!.number == 0
		children << Ui{
			kind:     'h_flex'
			styles:   ['w_full', 'p_1p5', 'gap_2', 'justify_between', 'border_t_1', 'border_variant']
			children: [
				Ui{ kind: 'button', id: 'edit-attach-task', label: 'Edit in debug.json', disabled: disabled, styles: ['key_binding:SecondaryConfirm'], clicks: [Click{ action: .secondary_confirm, target: modal.identity.downgrade(), global_action: true, disabled: disabled }] },
				modal.adapter_drop_down_menu(mut host, mut cx)!,
			]
		}
	}
	return Ui{ kind: 'v_flex', styles: ['key_context:platform_defaults,Pane,RunModal', 'size_full',
		'w:34rem', 'elevation_3', 'overflow_hidden'], actions: [.cancel, .next, .previous,
		.activate_task, .activate_debug, .activate_attach, .activate_launch], children: children }
}

pub fn (delegate &DebugDelegate) render_footer(cx &UiContext) Ui {
	mut children := []Ui{}
	if delegate.matches.len == 0 {
		children << Ui{ kind: 'button', id: 'edit-debug-json', label: 'Edit debug.json', clicks: [Click{ action: .open_debug_json, target: delegate.identity.downgrade() }] }
	} else {
		children << Ui{ kind: 'button', id: 'edit-debug-task', label: 'Edit in debug.json', styles: ['key_binding:SecondaryConfirm'], clicks: [Click{ action: .secondary_confirm, target: delegate.identity.downgrade(), global_action: true }] }
	}
	if (cx.alt || delegate.matches.len == 0) && delegate.prompt.len > 0 {
		children << Ui{ kind: 'button', id: 'launch-custom', label: 'Launch Custom', styles: ['key_binding:ConfirmInput(false)'], clicks: [Click{ action: .confirm_input, target: delegate.identity.downgrade(), global_action: true }] }
	} else {
		recent := if divider := delegate.divider_index {
			divider >= delegate.selected_index_value
		} else {
			false
		}
		children << Ui{ kind: 'button', id: 'spawn', label: if recent { 'Rerun' } else { 'Spawn' }, styles: ['key_binding:Confirm'], clicks: [Click{ action: .confirm, target: delegate.identity.downgrade(), global_action: true }] }
	}
	return Ui{ kind: 'h_flex', styles: ['w_full', 'p_1p5', 'justify_between', 'border_t_1',
		'border_variant'], children: children }
}

fn language_icon(language &string, mut host Host) !string {
	return host.invoke(Request{ call: .icon_path, text: host.lowercase_unicode(language) })!.text.clone()
}

pub fn (delegate &DebugDelegate) render_match(index int, selected bool, mut host Host) ![]Ui {
	if index < 0 || index >= delegate.matches.len { return [] }
	hit := &delegate.matches[index]
	if hit.candidate_id < 0 || hit.candidate_id >= delegate.candidates.len {
		return error('candidate index out of range')
	}
	candidate := &delegate.candidates[hit.candidate_id]
	subtitle := delegate.get_task_subtitle(&candidate.source, &candidate.context, mut host)!
	mut icon := if candidate.language.len > 0 {
		language_icon(&candidate.language[0], mut host)!
	} else {
		''.to_owned()
	}
	mut fallback := ''.to_owned()
	mut indicator := ''.to_owned()
	if candidate.source.len == 0 {
		fallback = 'HistoryRerun'
	} else {
		source := &candidate.source[0]
		match source.kind {
			.user_input { fallback = 'Terminal' }
			.abs_path { fallback = 'Settings' }
			.worktree { fallback = 'FileTree' }
			.lsp {
				fallback = language_icon(&source.language_name, mut host)!
				indicator = 'BoltFilled,Muted,Small'
			}
			.language { fallback = language_icon(&source.language_name, mut host)! }
		}
	}
	if icon.len == 0 { icon = fallback.clone() }
	mut content := [Ui{ kind: 'highlighted_match', label: hit.string_value.clone(), positions: hit.positions.clone(), styles: ['Default'] }]
	if subtitle.len > 0 {
		content << Ui{ kind: 'label', label: subtitle[0].clone(), styles: ['Small', 'Muted'] }
	}
	return [Ui{ kind: 'list_item', id: 'debug-scenario-selection-${index}', selected: selected, icon: icon, indicator: if icon.len > 0 {
		indicator
	} else {
		''
	}, styles: ['inset', 'start_slot:IconWithIndicator', 'icon:Muted,Small',
		'indicator_border:border_transparent', 'Sparse'], children: [Ui{ kind: 'v_flex', styles: [
		'w_full',
		'min_w_0',
		'items_start',
	], children: content }] }]
}

pub fn (click &Click) apply(mut modal NewProcessModal, state bool, mut host Host, mut cx UiContext) ! {
	if click.disabled { return }
	if click.global_action {
		host.invoke(Request{ call: .dispatch, text: click.action.str() })!
		return
	}
	mut owner := click.target.upgrade() or { return }
	defer { owner.drop() }
	id := owner.get().id
	if id == modal.configure_mode.identity.get().id && click.action == .stop_on_entry {
		modal.configure_mode.stop_on_entry = state
		return
	}
	if id == modal.debug_picker.identity.get().id && click.action == .open_debug_json {
		host.invoke(Request{ call: .dispatch, text: 'OpenProjectDebugTasks' })!
		cx.dismissed++
		return
	}
	if id != modal.identity.get().id { return }
	modal.dispatch(click.action, click.text.clone(), mut host, mut cx)!
}

pub fn (mut modal NewProcessModal) dispatch(action Action, text string, mut host Host, mut cx UiContext) ! {
	match action {
		.cancel { cx.dismissed++ }
		.next {
			modal.set_mode(match modal.mode {
				.task { .debug }
				.debug { .attach }
				.attach { .launch }
				.launch { .task }
			}, false, mut host, mut cx)!
		}
		.previous {
			modal.set_mode(match modal.mode {
				.task { .launch }
				.debug { .task }
				.attach { .debug }
				.launch { .attach }
			}, false, mut host, mut cx)!
		}
		.activate_task { modal.set_mode(.task, true, mut host, mut cx)! }
		.activate_debug { modal.set_mode(.debug, true, mut host, mut cx)! }
		.activate_attach { modal.set_mode(.attach, true, mut host, mut cx)! }
		.activate_launch { modal.set_mode(.launch, true, mut host, mut cx)! }
		.start { modal.start_new_session(mut host, mut cx)! }
		.save { modal.save_debug_scenario(mut host, mut cx)! }
		.select_adapter { modal.select_adapter(text, mut host, mut cx)! }
		.tab { modal.configure_mode.on_tab(mut host)! }
		.tab_previous { modal.configure_mode.on_tab_prev(mut host)! }
		else { host.invoke(Request{ call: .dispatch, text: action.str() })! }
	}
}
