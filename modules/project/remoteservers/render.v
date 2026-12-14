// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

fn ui_action(target &WeakModal, host &Host, kind ActionKind) Action {
	return Action{ kind: kind, target: [target.clone()], host: host.clone() }
}

fn separator() Element { return Element{ kind: 'separator', selectable: false } }

fn label(text string) Element { return Element{ kind: 'label', text: text } }

fn push_child(mut parent Element, child Element) { parent.children << child }

fn focused(host &Host, entries &[]Lease, index int) !bool {
	if index < 0 || index >= entries.len { return error('missing navigable focus entry') }
	reply := call(host, Request{ op: .focus_contains, handles: [entries[index].clone()] })!
	return reply.flag
}

fn connection_header(connection &Connection, project_picker bool) Element {
	mut text := connection.host.clone()
	mut nickname := connection.nickname.clone()
	if connection.kind == .wsl {
		text = connection.distro_name.clone()
		nickname = Text{}
	}
	if project_picker && connection.kind in [.dev_container, .docker] {
		text = ''
		nickname = Text{}
	}
	return Element{
		kind:   'connection-header'
		text:   text.clone()
		aux:    if nickname.present {
			nickname.value.clone()
		} else {
			''.to_owned()
		}
		styles: [if connection.kind == .wsl { 'wsl' } else { 'ssh' },
			if nickname.present { 'nickname-present' } else { 'nickname-absent' }, 'paths-empty',
			'not-devcontainer']
	}
}

pub fn dev_picker_render_match(picker &DevContainerPickerDelegate, index int, selected bool) Elements {
	if index < 0 || index >= picker.matching_candidates.len { return Elements{} }
	candidate := picker.matching_candidates[index].clone()
	return Elements{
		values: [Element{
			kind:     'list-item'
			id:       'li-devcontainer-config-${index}'
			selected: selected
			icon:     'FileToml'
			styles:   [
				'inset',
				'sparse',
				'icon-muted',
			]
			children: [Element{
				kind:     'v-flex'
				children: [label(candidate.name.clone()), Element{
					kind:   'label'
					text:   candidate.config_path.clone()
					styles: [
						'small',
						'muted',
					]
				}]
			}]
		}]
	}
}

pub fn dev_picker_render_footer(target &WeakModal, host &Host) Element {
	return Element{
		kind:     'h-flex'
		styles:   ['w-full', 'p-1p5', 'gap-1', 'justify-start', 'border-top', 'border-variant']
		services: host.owners.clone()
		children: [
			Element{ kind: 'button', id: 'run-action', text: 'Start Dev Container', key_binding: 'menu::Confirm@12px', actions: [ui_action(target, host, .confirm)] },
			Element{ kind: 'button', id: 'run-action-secondary', text: 'Open devcontainer.json', key_binding: 'menu::SecondaryConfirm@12px', actions: [ui_action(target, host, .secondary_confirm)] },
		]
	}
}

pub fn project_picker_render(picker &ProjectPicker, host &Host) Element {
	mut header := connection_header(&picker.connection, true)
	header.text = picker.connection_string.clone()
	return Element{
		kind:     'v-flex'
		services: host.owners.clone()
		children: [
			header.clone(),
			Element{ kind: 'native-picker', styles: ['border-top', 'border-variant'], focus: picker.picker.clone() },
		]
	}
}

pub fn render_server_header(picker &RemoteServerPickerDelegate, index int, positions &[]int) Elements {
	if index < 0 || index >= picker.state.servers.len { return Elements{} }
	server := picker.state.servers[index].clone()
	connection := entry_connection(&server)
	mut main_label := connection.name.clone()
	mut aux := ''
	if connection.kind == .ssh {
		if connection.nickname.present {
			main_label = connection.nickname.value.clone()
			aux = '(${connection.host})'
		} else {
			main_label = connection.host.clone()
		}
	} else if connection.kind == .wsl {
		main_label = connection.distro_name.clone()
	}
	mut children := []Element{}
	if connection.kind == .wsl {
		children << Element{ kind: 'label', text: 'WSL:', styles: ['small', 'muted'] }
	}
	children << Element{
		kind:      'highlighted-label'
		text:      main_label.clone()
		positions: positions.clone()
		styles:    [
			'small',
			'muted',
		]
	}
	return Elements{
		values: [Element{
			kind:       'h-flex'
			id:         'remote-server-${display_host(&server)}'
			aux:        aux.clone()
			selectable: false
			styles:     [
				'w-full',
				'pt-1',
				'px-3',
				'gap-1',
				'overflow-hidden',
			]
			children:   [
				Element{
					kind:     'h-flex'
					styles:   ['gap-1', 'max-w-96', 'overflow-hidden', 'text-ellipsis']
					children: children.clone()
				},
				Element{ kind: 'label', text: aux.clone(), styles: ['small', 'muted'] },
			]
		}]
	}
}

pub fn render_action_item(index int, icon string, text string, selected bool) Element {
	return Element{
		kind:     'list-item'
		id:       'remote-action-${index}'
		icon:     icon
		text:     text
		selected: selected
		styles:   [
			'inset',
			'sparse',
			'icon-muted',
		]
	}
}

pub fn picker_render_match(picker &RemoteServerPickerDelegate, index int, selected bool, target &WeakModal, host &Host) Elements {
	if index < 0 || index >= picker.matches.len { return Elements{} }
	entry := picker.matches[index].clone()
	match entry.kind {
		.separator { return Elements{ values: [separator()] } }
		.server_header { return render_server_header(picker, entry.server, &entry.positions) }
		.add_server {
			return Elements{ values: [render_action_item(index, 'Plus', 'Connect SSH Server', selected)] }
		}
		.add_dev_container {
			return Elements{ values: [render_action_item(index, 'Plus', 'Connect Dev Container', selected)] }
		}
		.add_wsl {
			return Elements{ values: [render_action_item(index, 'Plus', 'Add WSL Distro', selected)] }
		}
		.open_folder {
			return Elements{ values: [render_action_item(index, 'Plus', 'Open Folder', selected)] }
		}
		.view_server_options {
			return Elements{ values: [render_action_item(index, 'Settings', 'View Server Options', selected)] }
		}
		.project {
			if entry.server < 0 || entry.server >= picker.state.servers.len { return Elements{} }
			server := picker.state.servers[entry.server].clone()
			if server.kind != .project || entry.project < 0 || entry.project >= server.projects.len {
				return Elements{}
			}
			project := server.projects[entry.project].clone()
			action := Action{ kind: .delete_project, host: host.clone(), target: [target.clone()], index: server.index, project: project.clone() }
			return Elements{
				values: [Element{
					kind:      'list-item'
					id:        'remote-project-${index}'
					selected:  selected
					icon:      'Folder'
					text:      project.paths.join(', ')
					positions: entry.positions.clone()
					tooltip:   project.paths.join('\n')
					styles:    [
						'inset',
						'sparse',
						'icon-muted',
						'icon-small',
						'truncate-start',
						'show-end-slot-on-hover',
					]
					services:  host.owners.clone()
					children:  [Element{
						kind:    'icon-button'
						id:      'remove-remote-project'
						icon:    'Trash'
						tooltip: 'Delete Remote Project'
						styles:  [
							'mr-2',
							'icon-small',
							'square',
							'large',
						]
						actions: [action]
					}]
				}]
			}
		}
	}
}

pub fn picker_render_footer(picker &RemoteServerPickerDelegate, target &WeakModal, host &Host) Element {
	selected_project := picker.selected_index >= 0 && picker.selected_index < picker.matches.len && picker.matches[picker.selected_index].kind == .project
	mut buttons := []Element{}
	if selected_project {
		buttons << Element{ kind: 'button', id: 'open_new_window', text: 'New Window', key_binding: 'menu::SecondaryConfirm', actions: [ui_action(target, host, .secondary_confirm)] }
	}
	buttons << Element{
		kind:        'button'
		id:          'select'
		text:        if selected_project {
			'Open'
		} else {
			'Select'
		}
		key_binding: 'menu::Confirm'
		actions:     [ui_action(target, host, .confirm)]
	}
	return Element{
		kind:     'h-flex'
		services: host.owners.clone()
		styles:   ['w-full', 'p-1p5', 'justify-end', 'border-top', 'border-variant']
		children: [Element{ kind: 'h-flex', styles: ['gap-1'], children: buttons.clone() }]
	}
}

pub fn render_create_dev_container(state &State, target &WeakModal, host &Host) !Element {
	match state.container.progress.kind {
		.selecting_config { return render_config_selection(state, host) }
		.creating {
			focus_state(state, host)
			return Element{
				kind:     'v-flex'
				focus:    state.focus.clone()
				services: host.owners.clone()
				styles:   [
					'size-full',
					'pb-1',
				]
				children: [
					Element{ kind: 'modal-header', text: 'Dev Containers', styles: ['headline-xsmall'] },
					separator(),
					Element{
						kind:     'list-item'
						id:       'creating'
						disabled: true
						icon:     'ArrowCircle'
						text:     'Creating Dev Container'
						styles:   [
							'inset',
							'sparse',
							'icon-muted',
							'rotate-2s',
							'opacity-0.6',
							'gap-1',
						]
						children: [Element{ kind: 'loading-label', text: '' }]
					},
				]
			}
		}
		.error {
			return Element{
				kind:     'navigable'
				focus:    state.container.entries.clone()
				services: host.owners.clone()
				children: [
					Element{
						kind:       'list-item'
						id:         'Error'
						icon:       'XCircle'
						text:       'Error Creating Dev Container:'
						aux:        state.container.progress.message.clone()
						selectable: false
						focus:      state.focus.clone()
						styles:     [
							'inset',
							'sparse',
							'icon-error',
							'buffer-font',
							'py-1',
						]
					},
					separator(),
					Element{
						kind:        'list-item'
						id:          'devcontainer-see-log'
						text:        'Open Zed Log'
						icon:        'File'
						focus:       [state.container.entries[0].clone()]
						selected:    focused(host, &state.container.entries, 0)!
						styles:      [
							'inset',
							'sparse',
							'icon-muted',
							'icon-small',
						]
						key_binding: 'menu::Confirm'
						actions:     [
							ui_action(target, host, .open_log),
							ui_action(target, host, .open_log),
						]
					},
					Element{
						kind:        'list-item'
						id:          'devcontainer-go-back'
						text:        'Exit'
						icon:        'Exit'
						focus:       [state.container.entries[1].clone()]
						selected:    focused(host, &state.container.entries, 1)!
						styles:      [
							'inset',
							'sparse',
							'icon-muted',
							'icon-small',
						]
						key_binding: 'menu::Confirm'
						actions:     [
							ui_action(target, host, .cancel_notify),
							ui_action(target, host, .cancel_notify),
						]
					},
				]
			}
		}
	}
}

pub fn render_config_selection(state &State, host &Host) Element {
	if state.dev_container_picker.len == 0 { return Element{ kind: 'div' } }
	focus_leases(host, &state.dev_container_picker)
	return Element{ kind: 'v-flex', services: host.owners.clone(), styles: ['pb-1'], children: [Element{ kind: 'native-picker', focus: state.dev_container_picker.clone() }] }
}

pub fn render_create_remote_server(state &State, target &WeakModal, host &Host) !Element {
	if state.create_server.address.len == 0 {
		effect(host, Request{ op: .editor_set_placeholder, text: 'ssh user@example -p 2222', handles: state.create_server.address_editor.clone() })!
	}
	mut footer := Element{ kind: 'h-flex', styles: ['editor-background', 'rounded-bottom-sm', 'w-full'] }
	if state.create_server.ssh_prompt.len > 0 {
		push_child(mut footer, Element{ kind: 'native-prompt', focus: state.create_server.ssh_prompt.clone(), styles: ['w-full'] })
	} else if state.create_server.address_error.present {
		push_child(mut footer, Element{
			kind:   'label'
			text:   state.create_server.address_error.value.clone()
			styles: [
				'p-2',
				'w-full',
				'gap-2',
				'small',
				'error',
			]
		})
	} else {
		push_child(mut footer, Element{
			kind:     'h-flex'
			styles:   ['p-2', 'w-full', 'gap-1']
			children: [
				Element{
					kind:   'label'
					text:   'Enter the command you use to SSH into this server.'
					styles: [
						'muted',
						'small',
					]
				},
				Element{
					kind:    'button'
					id:      'learn-more'
					text:    'Learn More'
					icon:    'ArrowUpRight'
					styles:  [
						'label-small',
						'icon-xsmall',
					]
					actions: [ui_action(target, host, .learn_more)]
				},
			]
		})
	}
	return Element{
		kind:     'v-flex'
		id:       'create-remote-server'
		focus:    state.focus.clone()
		services: host.owners.clone()
		styles:   [
			'overflow-hidden',
			'size-full',
			'flex-1',
		]
		children: [
			Element{
				kind:   'native-editor'
				focus:  state.create_server.address_editor.clone()
				styles: [
					'p-2',
					'border-bottom',
					'border-variant',
				]
			},
			footer.clone(),
		]
	}
}

pub fn render_add_wsl_distro(state &State, host &Host) Element {
	focus_leases(host, &state.wsl.picker)
	return Element{
		kind:     'v-flex'
		id:       'add-wsl-distro'
		services: host.owners.clone()
		styles:   [
			'overflow-hidden',
			'size-full',
			'flex-1',
		]
		children: [Element{
			kind:  if state.wsl.connection_prompt.len > 0 {
				'native-prompt'
			} else {
				'native-picker'
			}
			focus: if state.wsl.connection_prompt.len > 0 {
				state.wsl.connection_prompt.clone()
			} else {
				state.wsl.picker.clone()
			}
		}]
	}
}

pub fn render_edit_wsl(options &ViewServerOptionsState, target &WeakModal, host &Host) !Element {
	action := Action{ kind: .remove_server, target: [target.clone()], host: host.clone(), index: options.index, text: options.connection.distro_name.clone() }
	return Element{
		kind:     'v-flex'
		services: host.owners.clone()
		children: [Element{
			kind:        'list-item'
			id:          'wsl-options-remove-distro'
			text:        'Remove Distro'
			icon:        'Trash'
			focus:       [options.entries[0].clone()]
			selected:    focused(host, &options.entries, 0)!
			key_binding: 'menu::Confirm'
			styles:      [
				'inset',
				'sparse',
				'error',
				'icon-error',
			]
			actions:     [
				action.clone(),
				action.clone(),
			]
		}]
	}
}

pub fn render_edit_ssh(options &ViewServerOptionsState, state &State, target &WeakModal, host &Host) !Element {
	nickname := Action{ kind: .edit_nickname, target: [target.clone()], host: host.clone(), index: options.index }
	copy_action := Action{ kind: .copy_address, target: [target.clone()], host: host.clone(), workspace: state.workspace.clone(), text: options.connection.host.clone() }
	remove := Action{ kind: .remove_server, target: [target.clone()], host: host.clone(), index: options.index, text: options.connection.host.clone() }
	return Element{
		kind:     'v-flex'
		services: host.owners.clone()
		children: [
			Element{
				kind:        'list-item'
				id:          'ssh-options-add-nickname'
				icon:        'Pencil'
				text:        if options.connection.nickname.present {
					'Edit Nickname'
				} else {
					'Add Nickname to Server'
				}
				focus:       [options.entries[0].clone()]
				selected:    focused(host, &options.entries, 0)!
				key_binding: 'menu::Confirm'
				styles:      ['inset', 'sparse', 'icon-muted']
				actions:     [nickname.clone(), nickname.clone()]
			},
			Element{
				kind:        'list-item'
				id:          'ssh-options-copy-server-address'
				icon:        'Copy'
				text:        'Copy Server Address'
				aux:         options.connection.host.clone()
				focus:       [options.entries[1].clone()]
				selected:    focused(host, &options.entries, 1)!
				key_binding: 'menu::Confirm'
				styles:      ['inset', 'sparse', 'icon-muted', 'show-end-slot-on-hover', 'aux-muted']
				actions:     [copy_action.clone(), copy_action.clone()]
			},
			Element{
				kind:        'list-item'
				id:          'ssh-options-copy-server-address'
				icon:        'Trash'
				text:        'Remove Server'
				focus:       [options.entries[2].clone()]
				selected:    focused(host, &options.entries, 2)!
				key_binding: 'menu::Confirm'
				styles:      ['inset', 'sparse', 'error', 'icon-error']
				actions:     [remove.clone(), remove.clone()]
			},
		]
	}
}

pub fn render_view_options(state &State, target &WeakModal, host &Host) !Element {
	options := state.view_options.clone()
	if options.entries.len == 0 { return error('view options has no navigation entries') }
	last := options.entries.len - 1
	edit := if options.index.kind == .ssh {
		render_edit_ssh(&options, state, target, host)!
	} else {
		render_edit_wsl(&options, target, host)!
	}
	return Element{
		kind:     'navigable'
		focus:    options.entries.clone()
		services: host.owners.clone()
		styles:   ['size-full']
		children: [
			connection_header(&options.connection, false),
			separator(),
			edit.clone(),
			separator(),
			Element{
				kind:        'list-item'
				id:          'ssh-options-copy-server-address'
				text:        'Go Back'
				icon:        'ArrowLeft'
				focus:       [options.entries[last].clone()]
				selected:    focused(host, &options.entries, last)!
				key_binding: 'menu::Confirm'
				styles:      [
					'inset',
					'sparse',
					'icon-muted',
				]
				actions:     [
					ui_action(target, host, .go_back),
					ui_action(target, host, .go_back),
				]
			},
		]
	}
}

pub fn render_edit_nickname(state &State, host &Host) !Element {
	reply := call(host, Request{ op: .read_settings })!
	index := state.edit_nickname.index.value
	if index < 0 || index >= reply.settings.ssh_connections.len {
		return Element{ kind: 'v-flex', id: 'ssh-edit-nickname', focus: state.focus.clone(), services: host.owners.clone() }
	}
	return Element{
		kind:     'v-flex'
		id:       'ssh-edit-nickname'
		focus:    state.focus.clone()
		services: host.owners.clone()
		children: [
			connection_header(&reply.settings.ssh_connections[index], false),
			Element{
				kind:   'native-editor'
				focus:  state.edit_nickname.editor.clone()
				styles: [
					'p-2',
					'border-top',
					'border-variant',
				]
			},
		]
	}
}

pub fn render_default(state &State, host &Host) Element {
	return Element{ kind: 'v-flex', services: host.owners.clone(), styles: ['size-full'], children: [Element{ kind: 'native-picker', focus: state.default_picker.clone() }] }
}

pub fn render(modal &Modal) !Element {
	core := modal.core.get()
	target := downgrade_modal(modal)
	rlock core.storage {
		state := &core.storage.states[0]
		content := match state.mode {
			.default_mode { render_default(state, &core.host) }
			.view_server_options { render_view_options(state, &target, &core.host)! }
			.project_picker { project_picker_render(&state.project_picker, &core.host) }
			.create_remote_server { render_create_remote_server(state, &target, &core.host)! }
			.create_remote_dev_container {
				render_create_dev_container(state, &target, &core.host)!
			}
			.edit_nickname { render_edit_nickname(state, &core.host)! }
			.add_wsl_distro { render_add_wsl_distro(state, &core.host) }
		}
		return Element{
			kind:     'div'
			services: core.host.owners.clone()
			styles:   [
				'elevation-3',
				'width-34rem',
				'key-context:RemoteServerModal',
			]
			actions:  [ui_action(&target, &core.host, .cancel),
				ui_action(&target, &core.host, .modal_confirm),
				ui_action(&target, &core.host, .mouse_down),
				ui_action(&target, &core.host, .mouse_out)]
			children: [content.clone()]
		}
	}
}
