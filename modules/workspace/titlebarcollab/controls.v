module titlebarcollab

import sync.arc

fn icon_button(id string, icon string, tooltip string, meta string, selected bool, style string, action string) Node {
	return Node{
		kind:       'icon_button'
		id:         id
		properties: {
			'icon':           icon
			'icon_size':      'small'
			'tooltip':        tooltip
			'tooltip_meta':   meta
			'selected':       selected.str()
			'selected_style': style
		}
		action:     action
	}
}

pub fn (bar &TitleBar) render_call_controls(host &Host) Node {
	room := room_ref(host) or { return Node{ kind: 'empty' } }
	connecting := if workspace := bar.workspace.upgrade() {
		host.workspace_connecting[workspace.get().id] or { false }
	} else {
		false
	}
	local := host.project.local || host.project.via_remote_server
	shared := local && host.project.shared
	deafened := room.deafened or { false }
	quality := room.stats.effective_quality or { ConnectionQuality.lost }
	icon := match quality {
		.excellent, .good { 'signal_high' }
		.poor { 'signal_medium' }
		.lost { 'signal_low' }
	}
	color := match quality {
		.excellent { 'success' }
		.good { '' }
		.poor { 'warning' }
		.lost { 'error' }
	}
	quality_label := match quality {
		.excellent { 'Excellent' }
		.good { 'Good' }
		.poor { 'Poor' }
		.lost { 'Lost' }
	}
	mut children := []Node{}
	children << Node{
		kind:       'horizontal'
		properties: {
			'gap': '1'
		}
		children:   [
			icon_button('leave-call', 'exit', 'Leave Call', '', false, '', 'hang_up'),
			Node{
				kind:       'divider'
				properties: {
					'direction': 'vertical'
					'color':     'border'
				}
			},
		]
	}
	mut stats_rows := []Node{}
	stats_rows << stat_row('Latency', format_stat[f64](room.stats.latency_ms, fn (value f64) string {
		return '${value:.0f}ms'
	}))
	stats_rows << stat_row('Jitter', format_stat[f64](room.stats.jitter_ms, fn (value f64) string {
		return '${value:.0f}ms'
	}))
	stats_rows << stat_row('Packet loss', format_stat[f64](room.stats.packet_loss_pct, fn (value f64) string {
		return '${value:.1f}%'
	}))
	stats_rows << stat_row('Input lag', format_stat[u64](room.stats.input_lag_ms, fn (value u64) string {
		return '${value}ms'
	}))
	mut quality_heading := []Node{}
	quality_heading << Node{ kind: 'label', text: 'Connection: ${quality_label}' }
	if host.stats_key_binding != '' {
		quality_heading << Node{ kind: 'key_binding', text: host.stats_key_binding.clone() }
	}
	tooltip := Node{
		kind:     'vertical'
		children: [
			Node{
				kind:       'horizontal'
				properties: {
					'gap':     '4'
					'justify': 'between'
				}
				children:   quality_heading
			},
			Node{
				kind:       'vertical'
				properties: {
					'gap': '0.5'
				}
				children:   stats_rows
			},
		]
	}
	children << Node{
		kind:       'icon_button'
		id:         'call-quality'
		properties: {
			'icon':       icon
			'icon_size':  'small'
			'icon_color': color
		}
		children:   [tooltip]
		action:     'show_call_stats'
	}
	if room.can_use_microphone {
		children << icon_button('mute-microphone', if room.muted { 'mic_mute' } else { 'mic' }, if room.muted {
			'Unmute Microphone'
		} else {
			'Mute Microphone'
		}, if room.muted && deafened { 'Audio will be unmuted' } else { '' }, room.muted, 'tinted_error', 'toggle_mute')
	}
	audio_meta := if !room.muted_by_user {
		if deafened { 'Microphone will be unmuted' } else { 'Microphone will be muted' }
	} else {
		''
	}
	children << icon_button('mute-sound', if deafened { 'audio_off' } else { 'audio_on' }, if deafened {
		'Unmute Audio'
	} else {
		'Mute Audio'
	}, audio_meta, deafened, 'tinted_error', 'toggle_deafen')
	if local && room.can_share_projects && !connecting {
		public_channel := if channel_id := room.channel_id {
			(host.channels[channel_id] or { ChannelVisibility.members }) == .public
		} else {
			false
		}
		sharing_disabled := public_channel && host.project.worktrees.any(it.visible && it.prevent_sharing_in_public_channels)
		mut names := []string{}
		for i in 0 .. host.project.worktrees.len {
			tree := &host.project.worktrees[i]
			if tree.visible && tree.root_name != none {
				names << (tree.root_name or { '' }).clone()
			}
		}
		folder_list := names.join(', ')
		unshare_meta := if folder_list == '' {
			'Stop sharing project with call participants'
		} else {
			'Stop sharing ${folder_list} with call participants'
		}
		share_meta := if folder_list == '' {
			'Share active project with call participants'
		} else {
			'Share ${folder_list} with call participants'
		}
		if shared {
			children << icon_button('toggle_sharing', 'folder_shared', 'Unshare Project', unshare_meta, true, 'tinted_accent', 'unshare_project')
		} else if sharing_disabled {
			children << Node{
				kind:       'icon_button'
				id:         'toggle_sharing'
				properties: {
					'icon':           'folder_share'
					'icon_size':      'small'
					'selected_style': 'tinted_accent'
					'disabled':       'true'
					'tooltip':        'This project may not be shared in a public channel.'
				}
			}
		} else {
			children << icon_button('toggle_sharing', 'folder_share', 'Share Project', share_meta, false, 'tinted_accent', 'share_project')
		}
	}
	if room.can_use_microphone && host.screen_capture_supported {
		wayland := host.is_linux && host.compositor == 'Wayland'
		trigger := Node{
			kind:       'icon_button'
			id:         'screen-share'
			properties: {
				'icon':           'screen'
				'style':          'subtle'
				'icon_size':      'small'
				'selected':       room.sharing_screen.str()
				'selected_style': 'tinted_accent'
				'tooltip':        if room.sharing_screen {
					'Stop Sharing Screen'
				} else {
					'Share Screen'
				}
			}
			action:     if wayland { 'screen_wayland' } else { 'screen_main' }
		}
		if wayland {
			children << trigger
		} else {
			children << Node{
				kind:       'split_button'
				properties: {
					'style': 'transparent'
				}
				children:   [trigger, bar.render_screen_list()]
			}
		}
	}
	return Node{
		kind:       'horizontal'
		properties: {
			'gap':           '1'
			'padding_right': '1.5'
		}
		children:   children
	}
}

fn stat_row(label string, value string) Node {
	return Node{
		kind:       'horizontal'
		properties: {
			'justify': 'between'
			'gap':     '4'
		}
		children:   [
			Node{
				kind:       'label'
				text:       label
				properties: {
					'size':  'small'
					'color': 'muted'
				}
			},
			Node{
				kind:       'label'
				text:       value
				properties: {
					'size': 'small'
				}
			},
		]
	}
}

pub fn (bar &TitleBar) render_screen_list() Node {
	return Node{
		kind:       'popover_menu'
		id:         'screen-share-screen-list'
		properties: {
			'handle':   'screen_share_popover'
			'deployed': bar.screen_popover_deployed.str()
		}
		children:   [Node{
			kind:       'rounded_right_button'
			id:         'screen-share-screen-list-trigger'
			properties: {
				'margin_x':  '-0.5'
				'height':    'full'
				'justify':   'center'
				'icon':      'chevron_down'
				'icon_size': 'xsmall'
				'selected':  bar.screen_popover_deployed.str()
			}
			action:     'populate_screens'
		}]
	}
}

pub fn populate_screen_list(host &Host) ![]Node {
	sources := screen_sources(host)!
	active := if room := room_ref(host) { room.shared_screen_id } else { none }
	mut entries := []Node{}
	for i in 0 .. sources.len {
		screen := &(*sources)[i]
		meta := screen.get().metadata() or { continue }
		label := if text := meta.label { text.clone() } else { 'Unknown screen' }
		resolution := '${pixel_dimension(meta.width)} × ${pixel_dimension(meta.height)}'
		entries << Node{
			kind:       'custom_menu_entry'
			properties: {
				'gap':                 '2'
				'selectable':          'true'
				'documentation_aside': 'none'
			}
			children:   [
				Node{
					kind:       'icon'
					properties: {
						'name':  'screen'
						'size':  'xsmall'
						'color': if active == ?u64(meta.id) { 'accent' } else { 'muted' }
					}
				},
				Node{ kind: 'label', text: label },
				Node{
					kind:       'label'
					text:       resolution
					properties: {
						'color': 'muted'
						'size':  'small'
					}
				},
			]
			screen:     screen.clone()
			action:     'select_screen'
		}
	}
	return entries
}

fn screen_sources(host &Host) !&[]arc.Arc[Screen] {
	if host.screens.source_error != '' { return error(host.screens.source_error) }
	if host.screens.platform_error != '' { return error(host.screens.platform_error) }
	return &host.screens.sources
}

pub fn pick_default_screen(host &Host) !ScreenChoice {
	sources := screen_sources(host)!
	for i in 0 .. sources.len {
		if meta := (*sources)[i].get().metadata() {
			if meta.is_main or { false } { return ScreenChoice{ source: (*sources)[i].clone() } }
		}
	}
	if sources.len > 0 { return ScreenChoice{ source: (*sources)[0].clone() } }
	return ScreenChoice{}
}

pub fn (bar &TitleBar) activate(node &Node, mut host Host) {
	match node.action {
		'toggle_mute' { toggle_mute(mut host) }
		'toggle_deafen' { toggle_deafen(mut host) }
		'show_call_stats' { host.actions << 'ShowCallStats' }
		'hang_up' {
			host.actions << 'hang_up'
			host.active_room = none
		}
		'share_project' {
			host.actions << 'share_project'
			host.project.shared = true
		}
		'unshare_project' {
			host.actions << 'unshare_project'
			host.project.shared = false
		}
		'follow', 'unfollow' {
			if workspace := bar.workspace.upgrade() {
				host.being_followed[following_key(workspace.get().id, node.peer_id)] = node.action == 'follow'
				host.actions << '${node.action}:${node.peer_id}'
			}
		}
		'select_screen' {
			if node.screen != none {
				toggle_screen_sharing(ScreenRequest{ source: (node.screen or { panic('checked screen source') }).clone() }, mut host)
			}
		}
		'screen_main', 'screen_wayland' {
			main_screen_click(node.action == 'screen_wayland', mut host)
		}
		'populate_screens' {
			_ := populate_screen_list(&host) or {
				host.errors << err.msg()
				return
			}
		}
		else {}
	}
}

pub fn main_screen_click(wayland bool, mut host Host) {
	current := room_snapshot(&host)
	should_share := if room := current { !room.sharing_screen } else { false }
	if wayland {
		mut room := room_snapshot(&host) or { return }
		if should_share {
			host.adapters.share_wayland(mut room) or { host.prompts << Prompt{ title: 'Sharing Screen Failed', description: err.msg() } }
		} else {
			host.adapters.unshare_screen(mut room, true) or { host.prompts << Prompt{ title: 'Sharing Screen Failed', description: err.msg() } }
		}
		host.rooms[room.id] = room
	} else {
		if should_share {
			choice := pick_default_screen(&host) or {
				toggle_screen_sharing(ScreenRequest{ failure: err.msg() }, mut host)
				return
			}
			share_selected_choice(choice, mut host)
		} else {
			toggle_screen_sharing(ScreenRequest{}, mut host)
		}
	}
}

fn pixel_dimension(value f32) string {
	text := value.str()
	if text.ends_with('.0') { return text[..text.len - 2].clone() }
	return text
}

fn share_selected_choice(choice ScreenChoice, mut host Host) {
	if source := choice.source {
		toggle_screen_sharing(ScreenRequest{ source: source }, mut host)
	} else {
		toggle_screen_sharing(ScreenRequest{}, mut host)
	}
}
