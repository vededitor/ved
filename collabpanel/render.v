// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

pub fn render_participant_name_and_handle(user &User) string {
	return if user.has_display_name {
		user.display_name + ' (' + user.username + ')'
	} else {
		user.username.clone()
	}
}

pub fn render_call_participant(p &CollabPanel, user &User, peer ?u64, pending bool, role Role, selected bool) RowModel {
	current := p.snapshot.current_user == ?u64(user.id)
	mut row := RowModel{ id: user.username.clone(), kind: 'participant', label: render_participant_name_and_handle(user), avatar_uri: user.avatar_uri.clone(), selected: selected, dock: dock_side(p), tooltip: 'Click to Follow' }
	if pending {
		row.secondary_text = 'Calling'
		row.muted = true
	} else if current {
		append_row_control(mut row, Control{ id: 'leave-call', icon: 'Exit', tooltip: 'Leave Call', style: 'icon_size:small', callbacks: [callback(p, .leave_call, 0)] })
	} else if role == .guest {
		row.secondary_text = 'Guest'
		row.muted = true
	} else if role == .talker {
		row.secondary_text = 'Mic only'
		row.muted = true
	}
	if peer_id := peer {
		if role != .guest {
			row.tooltip = 'Follow ' + user.username
			append_row_callback(mut row, callback(p, .follow, peer_id))
		}
	}
	if p.snapshot.room.present && p.snapshot.room.local.role == .admin {
		append_row_callback(mut row, Callback{ kind: .participant_menu, target: downgrade_handle(&p.resources.panel), id: user.id, role: role })
	}
	return row
}

pub fn render_participant_project(p &CollabPanel, id u64, names &[]string, host_user u64, last bool, selected bool) RowModel {
	name := if names.len == 0 { 'untitled' } else { names.join(', ') }
	return RowModel{
		id:        id.str()
		kind:      'participant_project'
		label:     name.clone()
		icon:      'Folder'
		selected:  selected
		dock:      dock_side(p)
		is_last:   last
		tooltip:   'Open ' + name
		callbacks: [Callback{ kind: .join_project, target: downgrade_handle(&p.resources.panel), id: id, other_id: host_user }]
		style:     {
			'tree_branch': 'true'
			'gap':         '1.5'
			'icon_size':   'small'
			'icon_color':  'muted'
		}
	}
}

pub fn render_participant_screen(p &CollabPanel, peer ?u64, last bool, selected bool) RowModel {
	id := peer or { u64(0xffffffffffffffff) }
	mut row := RowModel{
		id:       'screen-' + id.str()
		kind:     'participant_screen'
		label:    'Screen'
		icon:     'Screen'
		selected: selected
		dock:     dock_side(p)
		is_last:  last
		style:    {
			'tree_branch': 'true'
			'gap':         '1.5'
			'icon_size':   'small'
			'icon_color':  'muted'
		}
	}
	if peer_id := peer {
		row.tooltip = 'Open Shared Screen'
		append_row_callback(mut row, callback(p, .open_screen, peer_id))
	}
	return row
}

pub fn render_channel_notes(p &CollabPanel, id u64, selected bool) RowModel {
	mut changed := false
	if ci := channel_index(&p.snapshot, id) { changed = p.snapshot.channels[ci].buffer_changed }
	return RowModel{
		id:        'channel-notes'
		kind:      'channel_notes'
		label:     'notes'
		icon:      'Reader'
		selected:  selected
		dock:      dock_side(p)
		overdraw:  true
		notes_dot: changed
		tooltip:   'Open Channel Notes'
		callbacks: [callback(p, .open_notes, id)]
		style:     {
			'tree_branch': 'true'
			'gap':         '1.5'
			'icon_size':   'small'
			'icon_color':  'muted'
			'dot_color':   'info'
			'dot_top':     '-0.5'
			'dot_right':   '0'
		}
	}
}

pub fn render_disabled_by_organization() RowModel {
	return RowModel{
		kind:  'disabled'
		label: 'Collaboration is disabled for this organization.'
		style: {
			'flex':       'column'
			'padding':    '4'
			'gap':        '4'
			'size':       'full'
			'text_align': 'center'
			'justify':    'center'
		}
	}
}

pub fn render_signed_out(p &CollabPanel) RowModel {
	// Two distinct "not connected" states:
	//   - Authenticated (has credentials): user just needs to connect.
	//   - Unauthenticated (no credentials): user needs to sign in via GitHub.
	busy := p.snapshot.signing_in
	authenticated := p.snapshot.authenticated
	return RowModel{
		kind:     'signed_out'
		label:    'Work with your team in realtime with collaborative editing, voice, shared notes and more.'
		muted:    true
		style:    {
			'flex':       'column'
			'padding':    '4'
			'gap':        '1'
			'size':       'full'
			'text_align': 'center'
			'justify':    'center'
			'items':      'center'
		}
		controls: [Control{
			id:        if authenticated { 'connect' } else { 'sign_in' }
			label:     if authenticated {
				if busy { 'Connecting…' } else { 'Connect' }
			} else {
				if busy { 'Signing in…' } else { 'Sign In with GitHub' }
			}
			icon:      if authenticated { 'Public' } else { 'Github' }
			disabled:  busy
			style:     'outlined;label_size:small;icon_color:muted'
			callbacks: [callback(p, .connect, 0)]
		}]
	}
}

pub fn render_list_entry(mut p CollabPanel, ix int) !RowModel {
	if ix < 0 || ix >= p.entries.len { return error('list entry index out of bounds') }
	entry := p.entries[ix].clone()
	selected := p.selection == ?int(ix) && p.contains_focus
	return match entry.kind {
		.header {
			render_header(mut p, entry.section, selected, entry.section in p.collapsed_sections)
		}
		.contact {
			mark_contact_request_accepted_notifications_read(mut p, entry.contact.user.id)
			render_contact(&p, &entry.contact, entry.calling, selected)
		}
		.contact_placeholder { render_contact_placeholder(&p, selected) }
		.incoming_request { render_contact_request(&p, &entry.user, true, selected) }
		.outgoing_request { render_contact_request(&p, &entry.user, false, selected) }
		.channel {
			render_channel(&p, &entry.channel, entry.depth, entry.has_children, entry.is_favorite, selected, ix, &entry.string_matches)
		}
		.channel_editor { render_channel_editor(&p, entry.depth) }
		.channel_invite { render_channel_invite(&p, &entry.channel, selected) }
		.call_participant {
			render_call_participant(&p, &entry.user, entry.peer_id, entry.is_pending, entry.role, selected)
		}
		.participant_project {
			render_participant_project(&p, entry.project_id, &entry.worktree_root_names, entry.host_user_id, entry.is_last, selected)
		}
		.participant_screen {
			render_participant_screen(&p, entry.peer_id, entry.is_last, selected)
		}
		.channel_notes { render_channel_notes(&p, entry.channel_id, selected) }
	}
}

pub fn compute_indents(p &CollabPanel, start int, end int) []int {
	mut indents := []int{}
	for i in int_max(start, 0) .. int_min(end, p.entries.len) {
		indents << if p.entries[i].kind in [.channel, .channel_editor] {
			p.entries[i].depth
		} else {
			0
		}
	}
	return indents
}

pub fn render_signed_in(mut p CollabPanel, start int, end int) !RowBatch {
	emit(mut p, Effect{ kind: .initialize_channels, target: p.resources.channel_store.id })
	mut rows := []RowModel{}
	mut filter := render_filter_input(&p)
	filter.icon = 'MagnifyingGlass'
	filter.style['container'] = 'search_header'
	filter.style['padding'] = '2'
	filter.style['height'] = 'tab_container_height'
	filter.style['gap'] = '1.5'
	filter.style['border_bottom'] = '1 border'
	if p.filter_text.len > 0 {
		filter.style['padding_right'] = '2.5'
		filter.controls << Control{ id: 'clear_filter', icon: 'Close', tooltip: 'Clear Filter', style: 'square', callbacks: [callback(&p, .clear_filter, 0)] }
	}
	rows << filter
	for i in int_max(start, 0) .. int_min(end, p.entries.len) {
		rows << render_list_entry(mut p, i)!
	}
	return RowBatch{ rows: rows }
}

pub fn render_filter_input(p &CollabPanel) RowModel {
	return RowModel{
		kind:     'filter_input'
		label:    p.filter_text.clone()
		retained: [p.resources.filter_editor.clone()]
		style:    {
			'text_color':     if p.filter_read_only { 'text_disabled' } else { 'text' }
			'font_family':    p.settings.ui_font_family.clone()
			'font_features':  p.settings.ui_font_features.join(',')
			'font_fallbacks': p.settings.ui_font_fallbacks.join(',')
			'font_size_rem':  '0.875'
			'font_weight':    p.settings.ui_font_weight.str()
			'font_style':     'normal'
			'line_height':    '1.3'
			'local_player':   'theme.local'
		}
	}
}

pub fn render_header(mut p CollabPanel, section Section, selected bool, collapsed bool) RowModel {
	mut text := match section {
		.active_call { 'Current Call' }
		.favorite_channels { 'Favorites' }
		.contact_requests { 'Requests' }
		.contacts { 'Contacts' }
		.channels { 'Channels' }
		.channel_invites { 'Invites' }
		.online { 'Online' }
		.offline { 'Offline' }
	}
	mut controls := []Control{}
	if section == .active_call {
		if id := p.snapshot.room.channel_id {
			if p.snapshot.room.present {
				if ci := channel_index(&p.snapshot, id) {
					text = p.snapshot.channels[ci].name.clone()
					if link := p.host.channel_link(id, false) {
						controls << Control{ id: 'copy-channel-link', icon: 'Copy', tooltip: 'Copy Channel Link', hover_only: true, callbacks: [Callback{ kind: .copy_text, target: downgrade_handle(&p.resources.panel), text: link }] }
					} else {
						p.errors << err.msg()
					}
				}
			}
		}
		state := if workspace_alive(&p) { p.snapshot.auto_watch } else { AutoWatch.off }
		enabled := state != .off
		controls << Control{
			id:         'auto-watch-screens'
			icon:       if enabled { 'Eye' } else { 'EyeOff' }
			tooltip:    match state {
				.paused { 'Auto Watch Screens (paused while sharing)' }
				.active { 'Stop Auto Watching Screens' }
				.off { 'Auto Watch Screens' }
			}
			toggled:    enabled
			hover_only: !enabled
			style:      if state == .paused {
				'tinted_warning;icon_size:small'
			} else {
				'tinted_accent;icon_size:small'
			}
			callbacks:  [callback(&p, .toggle_auto_watch, 0)]
		}
	} else if section == .contacts {
		controls << Control{ id: 'add-contact', icon: 'Plus', tooltip: 'Search for New Contact', style: 'icon_size:small', callbacks: [callback(&p, .contact_finder, 0)] }
	} else if section == .channels {
		controls << Control{
			id:        'filter-occupied-channels'
			icon:      'OnCall'
			toggled:   p.filter_occupied_channels
			tooltip:   if p.filter_occupied_channels {
				'Show All Channels'
			} else {
				'Show Occupied Channels'
			}
			style:     'icon_size:small'
			callbacks: [callback(&p, .filter_occupied, 0)]
		}
		controls << Control{ id: 'add-channel', icon: 'Plus', tooltip: 'Create Channel', style: 'icon_size:small', callbacks: [callback(&p, .new_root, 0)] }
	}
	mut row := RowModel{
		id:       section.str()
		kind:     'header'
		label:    text
		selected: selected
		dock:     dock_side(&p)
		controls: controls
		style:    {
			'group':           'section-header'
			'width':           'full'
			'inset':           'true'
			'controls_gap_px': '1'
		}
	}
	if section in [.channel_invites, .contact_requests, .online, .offline] {
		row.disclosed = !collapsed
		row.style['disclosure_shape'] = 'square'
		append_row_callback(mut row, Callback{ kind: .toggle_section, target: downgrade_handle(&p.resources.panel), section: section })
	}
	return row
}

pub fn contact_tooltip(contact &Contact, calling bool, room_present bool) string {
	if !contact.online { return ' ' + contact.user.username + ' is Offline' }
	if contact.busy || calling { return ' ' + contact.user.username + ' is on a Call' }
	if room_present { return 'Invite ' + contact.user.username + ' to Join Call' }
	return 'Call ' + contact.user.username
}

pub fn render_contact(p &CollabPanel, contact &Contact, calling bool, selected bool) RowModel {
	open := p.contact_context.len > 0 && p.contact_context[0].user_id == contact.user.id
	via_button := open && p.contact_context[0].via_button
	via_row := open && !p.contact_context[0].via_button
	mut row := RowModel{
		id:              contact.user.username.clone()
		kind:            'contact'
		label:           render_participant_name_and_handle(&contact.user)
		avatar_uri:      contact.user.avatar_uri.clone()
		depth:           1
		selected:        selected
		dock:            dock_side(p)
		menu_via_row:    via_row
		menu_via_button: via_button
		availability:    if contact.online {
			if contact.busy || calling { 'busy' } else { 'free' }
		} else {
			''
		}
		style:           {
			'width':               'full'
			'justify':             'between'
			'label_padding_left':  '2'
			'label_gap':           '1.5'
			'availability_border': if selected || via_row {
				'ghost_element_selected'
			} else {
				'panel_background'
			}
			'group':               ''
		}
	}
	if calling {
		row.secondary_text = 'Calling…'
		row.muted = true
	} else {
		append_row_control(mut row, Control{ id: 'contact context menu', icon: 'Ellipsis', color: 'muted', toggled: via_button, hover_only: !via_button, callbacks: [Callback{ kind: .contact_menu, target: downgrade_handle(&p.resources.panel), id: contact.user.id, value: true, contacts: [contact.clone()] }] })
	}
	append_row_callback(mut row, Callback{ kind: .contact_menu, target: downgrade_handle(&p.resources.panel), id: contact.user.id, contacts: [contact.clone()] })
	if !open {
		row.tooltip = contact_tooltip(contact, calling, p.snapshot.room.present)
		row.tooltip_kind = 'contact'
		row.tooltip_contacts = [contact.clone()]
		row.tooltip_calling = calling
	}
	return row
}

pub fn render_contact_request(p &CollabPanel, user &User, incoming bool, selected bool) RowModel {
	pending := user.id in p.snapshot.pending_contact_responses
	color := if pending { 'muted' } else { 'default' }
	mut controls := []Control{}
	if incoming {
		controls << Control{ id: 'decline-contact', icon: 'Close', color: color, tooltip: 'Decline invite', callbacks: [Callback{ kind: .respond_contact, target: downgrade_handle(&p.resources.panel), id: user.id }] }
		controls << Control{ id: 'accept-contact', icon: 'Check', color: color, tooltip: 'Accept invite', callbacks: [Callback{ kind: .respond_contact, target: downgrade_handle(&p.resources.panel), id: user.id, value: true }] }
	} else {
		controls << Control{ id: 'remove_contact', icon: 'Close', color: color, tooltip: 'Cancel invite', callbacks: [Callback{ kind: .remove_contact, target: downgrade_handle(&p.resources.panel), id: user.id, text: user.username.clone() }] }
	}
	return RowModel{
		id:         user.username.clone()
		kind:       if incoming {
			'incoming_request'
		} else {
			'outgoing_request'
		}
		label:      user.username.clone()
		avatar_uri: user.avatar_uri.clone()
		depth:      1
		selected:   selected
		dock:       dock_side(p)
		pending:    pending
		controls:   controls
		style:      {
			'width':   'full'
			'justify': 'between'
		}
	}
}

pub fn render_channel_invite(p &CollabPanel, channel &Channel, selected bool) RowModel {
	color := if channel.invite_response_pending { 'muted' } else { 'default' }
	return RowModel{
		id:       'channel-invite-' + channel.id.str()
		kind:     'channel_invite'
		label:    channel.name.clone()
		icon:     'Hash'
		selected: selected
		dock:     dock_side(p)
		pending:  channel.invite_response_pending
		style:    {
			'width':      'full'
			'justify':    'between'
			'icon_size':  'small'
			'icon_color': 'muted'
		}
		controls: [
			Control{ id: 'reject-invite', icon: 'Close', color: color, tooltip: 'Decline invite', callbacks: [Callback{ kind: .respond_invite, target: downgrade_handle(&p.resources.panel), id: channel.id }] },
			Control{ id: 'accept-invite', icon: 'Check', color: color, tooltip: 'Accept invite', callbacks: [Callback{ kind: .respond_invite, target: downgrade_handle(&p.resources.panel), id: channel.id, value: true }] },
		]
	}
}

pub fn render_contact_placeholder(p &CollabPanel, selected bool) RowModel {
	return RowModel{ id: 'contact-placeholder', kind: 'contact_placeholder', label: 'Add a Contact', icon: 'Plus', selected: selected, dock: dock_side(p), callbacks: [callback(p, .contact_finder, 0)] }
}

pub fn render_channel(p &CollabPanel, channel &Channel, depth int, children bool, favorite_entry bool, selected bool, ix int, matches &[]StringMatch) RowModel {
	active := channel_is_active(p, channel.id)
	mut is_public := false
	mut notes_changed := false
	mut facepile := []string{}
	mut extra := 0
	if ci := channel_index(&p.snapshot, channel.id) {
		is_public = p.snapshot.channels[ci].visibility == .public_channel
		notes_changed = p.snapshot.channels[ci].buffer_changed
		for i in 0 .. int_min(3, p.snapshot.channels[ci].participants.len) {
			facepile << p.snapshot.channels[ci].participants[i].avatar_uri.clone()
		}
		extra = int_max(0, p.snapshot.channels[ci].participants.len - 3)
	}
	favorited := is_channel_favorited(p, channel.id)
	hovered := p.hovered.len > 0 && p.hovered[0].id == channel.id && p.hovered[0].favorite == favorite_entry
	mut row := RowModel{
		id:                 ix.str()
		kind:               'channel'
		label:              channel.name.clone()
		icon:               if is_public {
			'Hash'
		} else {
			'Lock'
		}
		depth:              depth
		selected:           selected
		active:             active
		dock:               dock_side(p)
		notes_dot:          notes_changed && !(children && hovered)
		disclosure_visible: children && hovered
		drag_enabled:       channel.parent_path.len > 0
		drag_root:          channel_root(channel)
		drag_width:         if workspace_alive(p) {
			p.snapshot.panel_width or { f32(240) }
		} else {
			f32(240)
		}
		facepile:           facepile
		facepile_extra:     extra
		tooltip:            'Join Channel'
		tooltip_kind:       'channel'
		tooltip_id:         channel.id
		retained:           [p.resources.channel_store.clone()]
		style:              {
			'width':                      'full'
			'overflow':                   'hidden'
			'group':                      ''
			'inside_id':                  'inside-' + channel.id.str()
			'inside_gap':                 '1'
			'inside_padding_left':        '0.5'
			'icon_size':                  'small'
			'icon_color':                 'muted'
			'icon_slot_size':             '4'
			'icon_slot_flex':             'none'
			'icon_slot_justify':          'center'
			'icon_knockout':              if selected || active {
				'ghost_element_selected'
			} else {
				'panel_background'
			}
			'dot_color':                  'text_accent'
			'dot_position':               '-3,6'
			'facepile_padding':           '1'
			'facepile_extra_margin_left': '2'
			'controls_id':                'channel-controls'
			'controls_position':          'absolute,right:0'
			'controls_padding':           'left:1,right:2'
			'controls_gap_px':            '1'
			'controls_height':            'full'
			'controls_background':        'blend(panel_background,ghost_element_hover)'
			'controls_round_left':        'md'
			'drag_over_color':            'ghost_element_hover'
		}
	}
	if children { row.disclosed = !is_channel_collapsed(p, channel.id) }
	if matches.len > 0 { row.highlight_positions = matches[0].positions.clone() }
	if row.drag_enabled {
		row.dragged_channels = [channel.clone()]
		append_row_callback(mut row, callback(p, .drag_channel, channel.id))
	}
	if row.disclosure_visible {
		append_row_control(mut row, Control{
			id:        'toggle'
			icon:      if is_channel_collapsed(p, channel.id) {
				'ChevronRight'
			} else {
				'ChevronDown'
			}
			style:     'square;stop_left_mouse_down'
			callbacks: [callback(p, .toggle_channel, channel.id)]
		})
	}
	append_row_callback(mut row, callback(p, if active { .open_notes } else { .join_channel }, channel.id))
	append_row_callback(mut row, Callback{ kind: .channel_menu, target: downgrade_handle(&p.resources.panel), id: channel.id, index: ix })
	append_row_callback(mut row, Callback{ kind: .channel_hover, target: downgrade_handle(&p.resources.panel), id: channel.id, value: favorite_entry })
	append_row_callback(mut row, Callback{ kind: .channel_drop, target: downgrade_handle(&p.resources.panel), id: channel.id, other_id: channel_root(channel) })
	append_row_control(mut row, Control{
		id:         'channel_favorite'
		icon:       if favorited {
			'StarFilled'
		} else {
			'Star'
		}
		color:      if favorited { 'accent' } else { 'default' }
		tooltip:    if favorited {
			'Remove from Favorites'
		} else {
			'Add to Favorites'
		}
		hover_only: true
		style:      'layer:modal_surface;icon_size:small'
		action:     'ToggleSelectedChannelFavorite'
		retained:   [p.resources.focus.clone()]
		callbacks:  [callback(p, .favorite, channel.id)]
	})
	append_row_control(mut row, Control{ id: 'channel_notes', icon: 'Reader', tooltip: 'Open Channel Notes', hover_only: true, style: 'layer:modal_surface;icon_size:small', action: 'OpenSelectedChannelNotes', retained: [p.resources.focus.clone()], callbacks: [callback(p, .open_notes, channel.id)] })
	return row
}

pub fn render_channel_editor(p &CollabPanel, depth int) RowModel {
	mut row := RowModel{
		id:    'channel-editor'
		kind:  'channel_editor'
		icon:  'Hash'
		depth: depth
		style: {
			'inset':      'false'
			'icon_size':  'small'
			'icon_color': 'muted'
		}
	}
	if p.editing.len > 0 && p.editing[0].has_pending_name {
		row.label = p.editing[0].pending_name.clone()
	} else {
		row.retained << p.resources.name_editor.clone()
	}
	return row
}

pub struct TreeBranch {
pub:
	quads  [2]Bounds
	width  f32
	height f32
	color  string
}

pub fn render_tree_branch(last bool, overdraw bool, bounds Bounds, rem_size f32) TreeBranch {
	start_x := (bounds.origin.x + bounds.origin.x + bounds.width - 1) / 2
	start_y := (bounds.origin.y + bounds.origin.y + bounds.height - 1) / 2
	end_y := if last {
		start_y
	} else {
		bounds.origin.y + bounds.height + if overdraw { f32(1) } else { f32(0) }
	}
	return TreeBranch{
		quads:  [
			Bounds{ origin: Point{ x: start_x, y: bounds.origin.y }, width: 1, height: end_y - bounds.origin.y },
			Bounds{ origin: Point{ x: start_x, y: start_y }, width: bounds.origin.x + bounds.width - start_x, height: 1 },
		]!
		width:  rem_size
		height: panel_row_height_pixels(rem_size)
		color:  'icon_disabled'
	}
}

pub fn render_dragged_channel(channel &Channel, width f32, settings &Settings) RowModel {
	return RowModel{
		kind:       'dragged_channel'
		label:      channel.name.clone()
		icon:       if channel.visibility == .public_channel {
			'Hash'
		} else {
			'Lock'
		}
		drag_width: width
		style:      {
			'font_family': settings.ui_font_family.clone()
			'background':  'background'
			'padding':     '1'
			'gap':         '1'
			'icon_size':   'small'
			'icon_color':  'muted'
		}
	}
}

pub fn render_join_channel_tooltip(p &CollabPanel, id u64) RowModel {
	mut row := RowModel{
		kind:     'join_channel_tooltip'
		label:    'Join Channel'
		retained: [p.resources.channel_store.clone()]
		style:    {
			'container': 'tooltip'
		}
	}
	if ci := channel_index(&p.snapshot, id) {
		for i in 0 .. p.snapshot.channels[ci].participants.len {
			user := &p.snapshot.channels[ci].participants[i]
			row.children << RowModel{
				kind:       'participant_tooltip'
				label:      render_participant_name_and_handle(user)
				avatar_uri: user.avatar_uri.clone()
				style:      {
					'gap': '2'
				}
			}
		}
	}
	return row
}

pub fn render_panel(mut p CollabPanel, start int, end int) !RenderModel {
	disabled := is_collaboration_disabled_by_organization(&p)
	signed_in := is_signed_in_view_visible(&p.snapshot, disabled)
	mut rows := []RowModel{}
	if disabled {
		rows << render_disabled_by_organization()
	} else if signed_in {
		mut list := render_signed_in(mut p, start, end)!
		for list.rows.len > 0 { rows << list.rows.pop_left() }
	} else {
		rows << render_signed_out(&p)
	}
	mut menus := []MenuModel{}
	mut owners := []NativeHandle{}
	if p.context_menu.len > 0 {
		menus << p.context_menu[0].model.clone()
		owners << p.context_menu[0].resources.menu.clone()
	}
	return RenderModel{
		view:        if disabled {
			'disabled'
		} else if signed_in {
			'signed_in'
		} else {
			'signed_out'
		}
		context:     dispatch_context(&p)
		rows:        rows
		menu:        menus
		menu_owners: owners
		focus:       p.resources.focus.clone()
		actions:     [
			'Cancel',
			'SelectNext',
			'SelectPrevious',
			'Confirm',
			'InsertSpace',
			'Remove',
			'Secondary',
			'SecondaryConfirm',
			'OpenSelectedChannelNotes',
			'ToggleSelectedChannelFavorite',
			'CollapseSelectedChannel',
			'ExpandSelectedChannel',
			'StartMoveChannel',
			'MoveChannelUp',
			'MoveChannelDown',
		]
		style:       {
			'flex':                      'column'
			'size':                      'full'
			'gap':                       '1'
			'list_id':                   'collab-panel-entries'
			'scrollbars':                'vertical'
			'indent_guides_step':        '20'
			'indent_guides_left_offset': p.settings.indent_guide_left_offset.str()
			'indent_guides_color':       'panel'
			'menu_anchor':               'top_left'
			'menu_deferred_priority':    '1'
		}
	}
}

fn append_row_control(mut row RowModel, control Control) { row.controls << control }

fn append_row_callback(mut row RowModel, cb Callback) { row.callbacks << cb }
