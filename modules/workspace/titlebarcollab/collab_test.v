module titlebarcollab

import sync.arc

fn screen_fixture(id u64, main bool) arc.Arc[Screen] {
	return arc.new(Screen{ metadata_value: ScreenMetadata{ id: id, label: 'Screen ${id}', width: 1920, height: 1080, is_main: main } })
}

fn test_screen_switching_tasks_telemetry_errors_and_none_branch() {
	first := screen_fixture(1, false)
	second := screen_fixture(2, true)
	mut host := Host{
		active_room: 1
		rooms:       {
			u64(1): Room{ id: 1, channel_id: 42 }
		}
	}
	toggle_screen_sharing(ScreenRequest{ source: first.clone() }, mut host)
	assert host.pending.len == 1 && !host.rooms[1].sharing_screen
	assert first.strong_count() == 2
	run_screen_tasks(mut host)
	assert host.rooms[1].shared_screen_id == ?u64(1)
	assert first.strong_count() == 1
	toggle_screen_sharing(ScreenRequest{ source: second.clone() }, mut host)
	assert host.rooms[1].operations.last() == 'unshare:false'
	run_screen_tasks(mut host)
	assert host.rooms[1].shared_screen_id == ?u64(2)
	toggle_screen_sharing(ScreenRequest{ source: second.clone() }, mut host)
	run_screen_tasks(mut host)
	assert !host.rooms[1].sharing_screen
	assert second.strong_count() == 1
	assert host.telemetry.map(it.event) == ['Screen Share Enabled', 'Screen Share Disabled',
		'Screen Share Disabled']
	mut room := host.rooms[1].clone()
	room.sharing_screen = true
	room.fail_unshare = 'native failure'
	host.rooms[1] = room
	toggle_screen_sharing(ScreenRequest{ source: first.clone() }, mut host)
	run_screen_tasks(mut host)
	assert host.prompts.len == 1 && host.prompts[0].description.contains('permissions')
	toggle_screen_sharing(ScreenRequest{}, mut host)
	assert host.prompts.len == 1
	toggle_screen_sharing(ScreenRequest{ failure: 'capture platform'.to_owned() }, mut host)
	assert host.prompts.len == 2
	host.active_room = none
	toggle_screen_sharing(ScreenRequest{ source: first.clone() }, mut host)
	assert host.pending.len == 0 && first.strong_count() == 1
}

fn test_default_source_screen_list_and_wayland_gate() {
	workspace := arc.new(Workspace{ id: 1 })
	bar := TitleBar{ workspace: workspace.downgrade() }
	invalid := arc.new(Screen{ metadata_error: 'unavailable' })
	main := screen_fixture(4, true)
	mut host := Host{
		active_room: 1
		rooms:       {
			u64(1): Room{ id: 1 }
		}
		screens:     ScreenSources{ sources: [invalid.clone(), main.clone()] }
	}
	choice := pick_default_screen(&host) or { panic(err) }
	assert ((choice.source or { panic('no source') }).get().metadata() or { panic(err) }).id == 4
	entries := populate_screen_list(&host) or { panic(err) }
	assert entries.len == 1
	assert entries[0].children[2].text == '1920 × 1080'
	assert main.strong_count() == 4
	assert invalid.strong_count() == 2
	bar.activate(&entries[0], mut host)
	run_screen_tasks(mut host)
	assert main.strong_count() == 4
	bar.activate(&entries[0], mut host)
	run_screen_tasks(mut host)
	assert !host.rooms[1].sharing_screen
	assert main.strong_count() == 4
	main_screen_click(false, mut host)
	run_screen_tasks(mut host)
	assert host.rooms[1].shared_screen_id == ?u64(4)
	host.is_linux = true
	host.compositor = 'Wayland'
	controls := bar.render_call_controls(&host)
	assert controls.children.last().id == 'screen-share'
	main_screen_click(true, mut host)
	assert !host.rooms[1].sharing_screen
	main_screen_click(true, mut host)
	assert host.rooms[1].operations.last() == 'share_wayland'
	assert main.strong_count() == 4
}

fn test_collaborator_roles_followers_order_and_quality_permissions() {
	workspace := arc.new(Workspace{ id: 1 })
	bar := TitleBar{ workspace: workspace.downgrade() }
	me := arc.new(User{ id: 1, username: 'me', avatar_uri: 'me.png' })
	other := arc.new(User{ id: 2, username: 'other', avatar_uri: 'other.png' })
	guest := arc.new(User{ id: 3, username: 'guest' })
	mut host := Host{
		active_room:   1
		current_user:  me.clone()
		local_peer_id: 10
		project:       Project{ id: 99, local: true, worktrees: [Worktree{ root_name: 'project', prevent_sharing_in_public_channels: true }] }
		channels:      {
			u64(42): ChannelVisibility.public
		}
		rooms:         {
			u64(1): Room{
				id:           1
				channel_id:   42
				muted:        true
				deafened:     true
				roles:        {
					u64(3): ChannelRole.guest
				}
				participants: [
					Participant{ index: 3, peer_id: 30, user: guest.clone() },
					Participant{ index: 2, peer_id: 20, user: other.clone(), project_id: 99 },
				]
				followers:    {
					'20:99': [u64(10), 30, 999, 10, 30]
				}
				stats:        Stats{ effective_quality: .poor, latency_ms: 20.4, packet_loss_pct: 1.25 }
			}
		}
	}
	list := bar.render_collaborator_list(&host)
	assert list.children.len == 2
	assert list.children[1].id == 'collaborator-2'
	assert me.strong_count() == 2
	assert other.strong_count() == 2
	assert guest.strong_count() == 2
	face := list.children[1].children[0].children[0].clone()
	assert face.children.last().text == '+2'
	bar.activate(&list.children[1], mut host)
	assert host.being_followed['1:20']
	controls := bar.render_call_controls(&host)
	mut disabled := false
	for node in controls.children {
		if node.id == 'toggle_sharing' { disabled = node.properties['disabled'] == 'true' }
		if node.id == 'call-quality' {
			assert node.properties['icon'] == 'signal_medium'
		}
	}
	assert disabled
	toggle_mute(mut host)
	assert host.telemetry.last().event == 'Microphone Enabled'
	segments := ribbon_path(Bounds{ x: 10, y: 20, width: 100, height: 8 })
	assert segments[1].point == Point{ x: 18, y: 24 }
	assert segments[3].control == Point{ x: 110, y: 24 }
}
