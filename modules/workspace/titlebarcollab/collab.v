module titlebarcollab

import sync.arc

pub enum ConnectionQuality {
	excellent
	good
	poor
	lost
}

pub enum ChannelRole {
	admin
	member
	guest
}

pub enum ChannelVisibility {
	public
	members
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub enum PathOperation {
	move
	curve
	line
	close
}

pub struct PathSegment {
pub:
	operation PathOperation
	point     Point
	control   Point
}

pub struct User implements IClone {
pub:
	id         u64
	username   string
	avatar_uri string
}

pub struct Participant implements IClone {
pub:
	index      u32
	peer_id    u64
	user       arc.Arc[User]
	project_id ?u64
	speaking   bool
	muted      bool
}

pub struct PlayerColor {
pub:
	cursor    Hsla
	selection Hsla
}

pub struct Stats {
pub:
	effective_quality ?ConnectionQuality
	latency_ms        ?f64
	jitter_ms         ?f64
	packet_loss_pct   ?f64
	input_lag_ms      ?u64
}

pub struct ScreenMetadata implements IClone {
pub:
	id      u64
	label   ?string
	width   f32
	height  f32
	is_main ?bool
}

pub struct Screen implements IClone {
pub:
	metadata_value ?ScreenMetadata
	metadata_error string
}

pub fn (screen &Screen) metadata() !ScreenMetadata {
	if screen.metadata_error != '' { return error(screen.metadata_error) }
	return (screen.metadata_value or { return error('screen metadata unavailable') }).clone()
}

pub struct ScreenChoice {
pub:
	source ?arc.Arc[Screen]
}

pub struct ScreenRequest {
pub:
	source  ?arc.Arc[Screen]
	failure ?string
}

pub struct ScreenSources {
pub:
	sources        []arc.Arc[Screen]
	source_error   string
	platform_error string
}

pub struct Worktree implements IClone {
pub:
	id                                 u64
	visible                            bool = true
	root_name                          ?string
	prevent_sharing_in_public_channels bool
}

pub struct Project implements IClone {
pub:
	id                ?u64
	local             bool
	via_remote_server bool
pub mut:
	shared    bool
	worktrees []Worktree
}

pub struct Workspace {
pub:
	id u64
}

pub struct Room implements IClone {
pub mut:
	id                 u64
	channel_id         ?u64
	sharing_screen     bool
	shared_screen_id   ?u64
	speaking           bool
	muted              bool
	muted_by_user      bool
	deafened           ?bool
	can_use_microphone bool = true
	can_share_projects bool = true
	roles              map[u64]ChannelRole
	participants       []Participant
	followers          map[string][]u64
	stats              Stats
	operations         []string
	fail_share         string
	fail_unshare       string
}

pub struct Telemetry implements IClone {
pub:
	event      string
	room_id    u64
	channel_id ?u64
}

pub struct Prompt implements IClone {
pub:
	title       string
	description string
}

pub struct ScreenTask implements Owned {
pub:
	room_id         u64
	screen          arc.Arc[Screen]
	unshare_error   ?string
	clicked_current bool
}

pub struct NativeAdapters {
pub:
	share_screen   fn (mut Room, arc.Arc[Screen]) ! = share_screen
	unshare_screen fn (mut Room, bool) !            = unshare_screen
	share_wayland  fn (mut Room) !                  = share_wayland
	toggle_mute    fn (mut Room)                    = room_toggle_mute
	toggle_deafen  fn (mut Room)                    = room_toggle_deafen
}

fn share_screen(mut room Room, screen arc.Arc[Screen]) ! {
	if room.fail_share != '' { return error(room.fail_share) }
	meta := screen.get().metadata()!
	room.operations << 'share:${meta.id}'
	room.shared_screen_id = meta.id
	room.sharing_screen = true
}

fn unshare_screen(mut room Room, stop bool) ! {
	room.operations << 'unshare:${stop}'
	if room.fail_unshare != '' { return error(room.fail_unshare) }
	room.sharing_screen = false
	room.shared_screen_id = none
}

fn share_wayland(mut room Room) ! {
	if room.fail_share != '' { return error(room.fail_share) }
	room.operations << 'share_wayland'
	room.sharing_screen = true
}

fn room_toggle_mute(mut room Room) {
	room.operations << 'toggle_mute'
	room.muted = !room.muted
	room.muted_by_user = room.muted
	if !room.muted { room.deafened = false }
}

fn room_toggle_deafen(mut room Room) {
	room.operations << 'toggle_deafen'
	value := room.deafened or { false }
	room.deafened = !value
	if !room.muted_by_user { room.muted = !value }
}

pub struct Host {
pub mut:
	active_room              ?u64
	rooms                    map[u64]Room
	current_user             ?arc.Arc[User]
	local_peer_id            ?u64
	channels                 map[u64]ChannelVisibility
	project                  Project
	workspace_connecting     map[u64]bool
	being_followed           map[string]bool
	player_colors            map[u32]PlayerColor
	local_color              PlayerColor
	screen_capture_supported bool = true
	is_linux                 bool
	compositor               string
	screens                  ScreenSources
	stats_key_binding        string
	telemetry                []Telemetry
	prompts                  []Prompt
	errors                   []string
	pending                  []ScreenTask
	actions                  []string
	adapters                 NativeAdapters
}

pub struct TitleBar implements Owned {
pub:
	workspace               arc.Weak[Workspace]
	screen_popover_deployed bool
}

fn following_key(workspace u64, peer u64) string { return '${workspace}:${peer}' }

fn followers_key(peer u64, project u64) string { return '${peer}:${project}' }

pub fn format_stat[T](value ?T, format fn (T) string) string {
	if actual := value { return format(actual) }
	return '—'
}

fn room_snapshot(host &Host) ?Room {
	id := host.active_room or { return none }
	if id !in host.rooms { return none }
	return host.rooms[id].clone()
}

// UI reads borrow the native room/user owners. Sorting a lightweight index list
// mirrors Rust's Vec<&Participant> without cloning participant Arc handles.
fn room_ref(host &Host) ?&Room {
	id := host.active_room or { return none }
	if id !in host.rooms { return none }
	// The key was checked above. Callers hold an immutable Host borrow while
	// using this map entry, so its backing storage cannot be replaced or grown.
	return unsafe { &host.rooms[id] }
}

fn current_user_ref(host &Host) ?&User {
	if host.current_user == none { return none }
	return (host.current_user or { panic('checked current user') }).get()
}

struct ParticipantOrder {
	index    u32
	position int
}

fn permissions_prompt(message string, mut host Host) {
	host.prompts << Prompt{ title: 'Sharing Screen Failed', description: message + '\n\nPlease check that you have given Zed permissions to record your screen in Settings.' }
}

// Screen/native operation adapters make the source's asynchronous order explicit:
// unshare runs first, and an owned pending task retains the chosen screen until
// the scheduler invokes run_screen_tasks. None-screen unshare errors are discarded,
// matching the source's Task::ready(Ok(())) branch.
pub fn toggle_screen_sharing(screen_result ScreenRequest, mut host Host) {
	if screen_result.failure != none {
		permissions_prompt((screen_result.failure or { '' }).clone(), mut host)
		return
	}
	choice := screen_result
	mut room := room_snapshot(&host) or { return }
	clicked_current := is_current_screen(&choice, room.shared_screen_id)
	should_unshare := room.sharing_screen
	mut unshare_error := ?string(none)
	if should_unshare {
		host.telemetry << Telemetry{ event: 'Screen Share Disabled', room_id: room.id, channel_id: room.channel_id }
		host.adapters.unshare_screen(mut room, clicked_current || choice.source == none) or { unshare_error = err.msg() }
	}
	if source := choice.source {
		if !should_unshare {
			host.telemetry << Telemetry{ event: 'Screen Share Enabled', room_id: room.id, channel_id: room.channel_id }
		}
		host.pending << ScreenTask{ room_id: room.id, screen: source, unshare_error: unshare_error, clicked_current: clicked_current }
	}
	room_id := room.id
	host.rooms[room_id] = room
}

pub fn run_screen_tasks(mut host Host) {
	for host.pending.len > 0 {
		task := host.pending.pop_left()
		if task.unshare_error != none {
			permissions_prompt((task.unshare_error or { '' }).clone(), mut host)
			continue
		}
		if task.clicked_current { continue }
		mut room := (host.rooms[task.room_id] or {
			permissions_prompt('Room no longer available', mut host)
			continue
		}).clone()
		host.adapters.share_screen(mut room, task.screen.clone()) or { permissions_prompt(err.msg(), mut host) }
		host.rooms[task.room_id] = room
	}
}

pub fn toggle_mute(mut host Host) {
	mut room := room_snapshot(&host) or { return }
	operation := if room.muted { 'Microphone Enabled' } else { 'Microphone Disabled' }
	host.telemetry << Telemetry{ event: operation, room_id: room.id, channel_id: room.channel_id }
	host.adapters.toggle_mute(mut room)
	id := room.id
	host.rooms[id] = room
}

pub fn toggle_deafen(mut host Host) {
	mut room := room_snapshot(&host) or { return }
	host.adapters.toggle_deafen(mut room)
	id := room.id
	host.rooms[id] = room
}

pub struct Node implements IClone {
pub:
	kind         string
	id           string
	text         string
	properties   map[string]string
	children     []Node
	action       string
	peer_id      u64
	screen       ?arc.Arc[Screen]
	ribbon_color ?Hsla
}

pub fn render_color_ribbon(color Hsla) Node {
	return Node{
		kind:         'canvas'
		properties:   {
			'height': '1'
			'width':  'full'
		}
		ribbon_color: color
	}
}

pub fn ribbon_path(bounds Bounds) []PathSegment {
	horizontal := bounds.height
	vertical := bounds.height / f32(2)
	return [
		PathSegment{ operation: .move, point: Point{ x: bounds.x, y: bounds.y + bounds.height } },
		PathSegment{ operation: .curve, point: Point{ x: bounds.x + horizontal, y: bounds.y + vertical }, control: Point{ x: bounds.x, y: bounds.y + vertical } },
		PathSegment{ operation: .line, point: Point{ x: bounds.x + bounds.width - horizontal, y: bounds.y + vertical } },
		PathSegment{ operation: .curve, point: Point{ x: bounds.x + bounds.width, y: bounds.y + bounds.height }, control: Point{ x: bounds.x + bounds.width, y: bounds.y + vertical } },
		PathSegment{ operation: .close },
	]
}

pub fn (bar &TitleBar) render_collaborator_list(host &Host) Node {
	peer := host.local_peer_id or { return collaborator_container([]Node{}) }
	room := room_ref(host) or { return collaborator_container([]Node{}) }
	current := current_user_ref(host) or { return collaborator_container([]Node{}) }
	mut children := []Node{}
	if face := bar.render_collaborator(current, peer, true, room.speaking, room.muted, none, room, host.project.id, current, host) {
		children << Node{
			kind:       'vertical'
			properties: {
				'prevent_left_mouse_down': 'true'
			}
			children:   [face, render_color_ribbon(host.local_color.cursor)]
		}
	}
	mut participants := []ParticipantOrder{}
	for i in 0 .. room.participants.len {
		participants << ParticipantOrder{ index: room.participants[i].index, position: i }
	}
	participants.sort(a.index < b.index)
	if workspace := bar.workspace.upgrade() {
		for order in participants {
			participant := &room.participants[order.position]
			color := host.player_colors[participant.index] or { PlayerColor{} }
			following := host.being_followed[following_key(workspace.get().id, participant.peer_id)] or { false }
			present := if id := host.project.id {
				participant.project_id == ?u64(id)
			} else {
				false
			}
			selection := if following { ?Hsla(color.selection) } else { none }
			if face := bar.render_collaborator(participant.user.get(), participant.peer_id, present, participant.speaking, participant.muted, selection, room, host.project.id, current, host) {
				children << Node{
					kind:       'vertical'
					id:         'collaborator-${participant.user.get().id}'
					properties: {
						'cursor':                  'pointer'
						'prevent_left_mouse_down': 'true'
						'stop_propagation':        'true'
						'occlude':                 'true'
						'tooltip':                 'Follow ${participant.user.get().username}'
					}
					children:   [face, render_color_ribbon(color.cursor)]
					action:     if following {
						'unfollow'
					} else {
						'follow'
					}
					peer_id:    participant.peer_id
				}
			}
		}
	}
	return collaborator_container(children)
}

fn collaborator_container(children []Node) Node {
	return Node{
		kind:       'horizontal'
		id:         'collaborator-list'
		properties: {
			'width':      'full'
			'gap':        '1'
			'overflow_x': 'scroll'
		}
		children:   children
	}
}

pub fn (bar &TitleBar) render_collaborator(user &User, peer_id u64, present bool, speaking bool, muted bool, selection ?Hsla, room &Room, project_id ?u64, current_user &User, host &Host) ?Node {
	if room.roles[user.id] or { ChannelRole.member } == .guest { return none }
	mut followers := []u64{}
	if project := project_id {
		key := followers_key(peer_id, project)
		if key in room.followers { followers = room.followers[key].clone() }
	}
	extra := if followers.len > 3 { followers.len - 3 } else { 0 }
	mut avatars := []Node{}
	mut props := {
		'uri':          user.avatar_uri.clone()
		'grayscale':    (!present).str()
		'border_color': if speaking { 'info' } else { 'transparent_black' }
	}
	// We draw the border in a transparent color rather to avoid the layout shift that would come with adding/removing the border.
	if muted {
		props['audio_status'] = 'muted'
		props['audio_tooltip'] = '${user.username} is muted'
	}
	avatars << Node{ kind: 'avatar', properties: props }
	for index in 0 .. if followers.len < 3 { followers.len } else { 3 } {
		follower_id := followers[index]
		mut follower_uri := ?string(none)
		for i in 0 .. room.participants.len {
			participant := &room.participants[i]
			if participant.peer_id == follower_id {
				follower_uri = participant.user.get().avatar_uri.clone()
				break
			}
		}
		if follower_uri == none && host.local_peer_id == ?u64(follower_id) {
			follower_uri = current_user.avatar_uri.clone()
		}
		if uri := follower_uri {
			avatars << Node{
				kind:       'avatar'
				properties: {
					'uri':        uri
					'margin_top': '-4px'
					'size':       '0.75rem'
				}
			}
		}
	}
	if extra > 0 {
		avatars << Node{
			kind:       'label'
			text:       '+${extra}'
			properties: {
				'margin_left': '1'
			}
		}
	}
	// When the collaborator is not followed, still draw this wrapper div, but leave
	// it transparent, so that it does not shift the layout when following.
	mut wrapper := {
		'margin':  '0.5'
		'padding': '0.5'
	}
	if color := selection {
		wrapper['rounded'] = 'small'
		wrapper['background'] = '${color.h},${color.s},${color.l},${color.a}'
	}
	return Node{ kind: 'wrapper', properties: wrapper, children: [Node{ kind: 'facepile', children: avatars }] }
}

fn is_current_screen(choice &ScreenRequest, shared_id ?u64) bool {
	shared := shared_id or { return false }
	if choice.source == none { return false }
	source := (choice.source or { panic('checked screen source') }).clone()
	meta := source.get().metadata() or { return false }
	return shared == meta.id
}
