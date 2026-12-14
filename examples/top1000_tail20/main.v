// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for top1000 ranks 981 through 1000.
// All native effects are excluded: UI2 output is inspected as typed data.
module main

import modules.agent.agenttools
import modules.project.cargolocator
import modules.collaboration.collabcli
import modules.collaboration.collabextensionsapi
import modules.collaboration.collabserver
import modules.ui.commandpalettepersistence
import modules.git.commitcontextmenu
import db.sqlite
import modules.collaboration.dbnotifications
import modules.settings.featureflags
import modules.gpui.gpuiinspector
import tooling.gpuipublishplan
import modules.platform.linux.linuxpower
import modules.llm.modelselectorcomponents
import modules.llm.providers.openaibatches
import modules.application.releasechannel
import modules.runtime.schedulercore
import sync.arc
import modules.telemetry.systemspecs
import modules.llm.toolschema
import modules.ui.uilistheader
import modules.agent.edit_prediction.zedpredictiondelegate

// Rank 981: probability scheduling preserves the medium default and weights.
fn check_scheduler() {
	assert schedulercore.default_priority() == .medium
	assert schedulercore.Priority.high.weight() +
		schedulercore.Priority.medium.weight() + schedulercore.Priority.low.weight() == 100
	assert schedulercore.Priority.realtime_audio.weight() == 0
	assert schedulercore.new_session_id(17).id == 17
}

// Rank 982: absence and enabled presence are distinct retained flag values.
fn check_feature_flags() {
	flag := featureflags.presence_flag('integration'.to_owned())
	fallback := flag.default_variant()
	enabled := flag.on_variant()
	assert fallback.override_key == 'off'
	assert enabled.override_key == 'on'
	assert featureflags.enabled_for_staff(&flag)
	assert !featureflags.enabled_for_all(&flag)
	assert featureflags.PresenceFlag.on.deref()
	assert !featureflags.PresenceFlag.off.deref()
}

// Rank 983: serializing a batch request does not send an HTTP request.
fn check_openai_batches() {
	request := openaibatches.new_create_batch_request('file-integration'.to_owned())
	assert request.endpoint == '/v1/chat/completions'
	assert request.completion_window == '24h'
	encoded := request.to_json()
	assert encoded.contains('"input_file_id":"file-integration"')
	assert !encoded.contains('"metadata"')
}

// Rank 984: converting a stored row uses the initialized notification-kind map.
fn check_notifications() {
	database := dbnotifications.Database{
		notification_kinds_by_id: {7: 'contact_request'.to_owned()}
	}
	proto := dbnotifications.model_to_proto(&database, dbnotifications.NotificationModel{
		id: 12
		recipient_id: 5
		kind: 7
		created_at: 100
		content: '{"requester":9}'.to_owned()
		entity_id: 9
	}) or { panic(err) }
	assert proto.id == 12
	assert proto.kind == 'contact_request'
	assert proto.timestamp == 100
	assert proto.entity_id == ?u64(9)
	assert !proto.is_read
}

// Rank 985: the SQLite row adapter is checked without opening a database.
fn check_command_history() {
	row := sqlite.Row{vals: ['ignored', 'workspace::Open', '3', '100']}
	usage, next_column := commandpalettepersistence.column(&row, 1) or { panic(err) }
	assert usage.command_name == 'workspace::Open'
	assert usage.invocations == 3
	assert usage.last_invoked == 100
	assert next_column == 4
}

// Rank 986: a typed UI2 menu is built from a read-only host snapshot.
fn check_commit_menu() {
	mut host := MenuSnapshotHost{}
	menu := commitcontextmenu.commit_context_menu(
		commitcontextmenu.CommitContextMenuData{
			sha: 'abcdef123456789'.to_owned()
			tag_names: ['v1'.to_owned(), 'v2'.to_owned()]
		}, .git_panel, none, 1, none, commitcontextmenu.WeakEntity{}, mut host
	) or { panic(err) }
	assert menu.header == 'Commit abcdef1'
	assert menu.entries[2].kind == .submenu
	assert menu.entries[2].submenu_labels == ['v1', 'v2']
	assert menu.entries[4].action == .show_in_git_graph
	assert menu.entries.last().action == .learn_more
}

// Rank 987: modern/legacy service preference and profile mapping are pure.
fn check_linux_power() {
	services := linuxpower.power_profiles_services()
	assert services.len == 2
	assert services[0].name == 'org.freedesktop.UPower.PowerProfiles'
	assert services[1].name == 'net.hadess.PowerProfiles'
	profile := 'power-saver'
	unknown := 'unrecognized'
	assert linuxpower.power_mode(&profile) == .low_power
	assert linuxpower.power_mode(&unknown) == .unknown
}

// Rank 988: picking state remains local until a UI2 window is connected.
fn check_inspector() {
	mut inspector := gpuiinspector.new()
	assert inspector.is_picking()
	inspector.pick_depth = none
	assert !inspector.is_picking()
	inspector.start_picking()
	assert inspector.is_picking()
}

// Rank 989: consuming builders produce a UI2 drawing tree with owned content.
fn check_list_header() {
	settings := uilistheader.Settings{density: .compact}
	tree := uilistheader.new('Models'.to_owned()).toggle(true).inset(true)
		.focused(true).dock(.left).render(&settings)
	assert tree.group == 'list_header'
	assert tree.children[0].padding_x == 0.5
	assert tree.children[0].border_left == 2
	assert tree.children[0].border_color == 'border_focused'
	assert tree.children[0].children[0].children[0].kind == 'disclosure'
}

// Rank 990: tool names are unique and feature gates use the shared snapshot.
fn check_agent_tools() {
	agenttools.validate_tool_names() or { panic(err) }
	rename := 'rename'
	read_file := 'read_file'
	flags := agenttools.FeatureFlags{}
	assert !agenttools.tool_feature_flag_enabled(&rename, &flags)
	assert agenttools.tool_feature_flag_enabled(&read_file, &flags)
}

// Rank 991: crate naming borrows the repository while retaining owned output.
fn check_publish_plan() {
	repository := gpuipublishplan.workspace()
	macros := 'gpui_macros'
	utility := 'util'
	assert repository.target_name(&macros) == 'gpui-macros'
	assert repository.target_name(&utility) == 'gpui_util'
	info := repository.publish_info(&macros)
	assert info.repository.name() == 'zed-industries/zed'
	assert info.original_name == 'gpui_macros'
}

// Rank 992: the two extension download routes remain distinct.
fn check_extension_routes() {
	routes := collabextensionsapi.router()
	assert routes.len == 2
	assert routes[0].method == 'GET'
	assert routes[0].handler == .download_latest
	assert routes[1].handler == .download_version
	assert routes[1].path == '/extensions/:extension_id/:version/download'
}

// Rank 993: normalization removes top-level metadata and supplies properties.
fn check_tool_schema() {
	input := '{"title":"Input","type":"object"}'
	mut schema := toolschema.parse(&input) or { panic(err) }
	toolschema.normalize_tool_schema(mut schema)
	assert 'title' !in schema.object
	assert schema.object['properties'].kind == .object
	assert schema.object['properties'].object.len == 0
	missing := toolschema.MissingSchemaGenerator{}
	if _ := toolschema.root_schema_for(&missing) {
		panic('an unconnected schema generator must report its missing adapter')
	} else {
		assert err.msg() == 'schemars root-schema generator adapter is not connected'
	}
}

// Rank 994: HTTP errors keep their public status; internal errors map to 500.
fn check_collaboration_server() {
	http_error := collabserver.http(404, 'missing'.to_owned())
	internal := collabserver.from_anyhow('unavailable'.to_owned(), 'detail'.to_owned())
	assert http_error.code() == 404
	assert http_error.msg() == '404: missing'
	assert internal.code() == 500
	assert internal.fmt_debug() == 'detail'
	assert collabserver.ServiceMode.all.is_api()
	assert collabserver.ServiceMode.all.is_collab()
}

// Rank 995: selected/latest UI2 states survive consuming model-row builders.
fn check_model_selector() {
	header := modelselectorcomponents.new_header('Models'.to_owned(), true).render()
	assert header.border_top == 1
	assert header.label_color == .muted
	item := modelselectorcomponents.new_list_item(2, 'Example'.to_owned())
		.is_selected(true).is_focused(true).is_latest(true).render()
	assert item.toggle_state
	assert item.selected_check
	assert item.icon_color == .accent
	assert item.latest_chip != none
}

// Rank 996: the PCI parser preserves Rust's Unicode whitespace behavior.
fn check_system_specs() {
	pci := ' 0x8086　'
	assert systemspecs.parse_pci_id(&pci) or { panic(err) } == u16(0x8086)
	assert systemspecs.bundle_type('appimage', 'flatpak') == ?string('appimage')
}

// Rank 997: ignored qualified test names request exact matching.
fn check_cargo_locator() {
	name := 'module::test'
	args := cargolocator.build_test_binary_args(&name, true, true)
	assert args == ['module::test', '--nocapture', '--include-ignored', '--exact']
}

// Rank 998: edit grouping stops relative to the closest edit, not its neighbor.
fn check_prediction() {
	rows := [
		zedpredictiondelegate.RowRange{start: 5, end: 6},
		zedpredictiondelegate.RowRange{start: 7, end: 7},
		zedpredictiondelegate.RowRange{start: 8, end: 8},
	]
	starts := [u32(5), 7, 8]
	window := zedpredictiondelegate.closest_edit_window(&rows, &starts, 6) or {
		panic('expected an edit window')
	}
	assert window.start == 0 && window.end == 2
	counter := arc.new_atomic(0)
	weak := native_entity_scope(counter.clone())
	assert counter.load() == 1
	assert weak.upgrade() == none
}

fn native_entity_scope(counter arc.Atomic[int]) arc.Weak[zedpredictiondelegate.EntityIdentity] {
	release := fn [counter] (_ u64) { counter.add(1) }
	entity := zedpredictiondelegate.new_native_entity(42, release)
	retained := entity.clone()
	assert retained.id() == 42
	return entity.downgrade()
}

// Rank 999: the root banner and latency conversion are independent of a server.
fn check_collaboration_cli() {
	build := collabcli.BuildMetadata{version: '1.2.3'.to_owned()}
	assert collabcli.handle_root(.all, &build) == 'zed:all v1.2.3 (unknown)'
	trace := collabcli.trace_http_response(204, 1250)
	assert trace.status == 204
	assert trace.duration_ms == 1.25
}

// Rank 1000: semver and channel-specific documentation URLs retain their data.
fn check_release_channel() {
	input := '1.2.3-preview.1+build.7'
	version := releasechannel.parse_version(&input) or { panic(err) }
	assert version.str() == input
	slug := 'tasks'
	assert releasechannel.ReleaseChannel.preview.docs_url(&slug) == 'https://zed.dev/docs/preview/tasks'
	assert !releasechannel.ReleaseChannel.dev.poll_for_updates()
}

// Native effects are deliberately unavailable in this read-only smoke host.
// A real UI2 integration supplies these methods and consumes the menu tree.
struct MenuSnapshotHost {}

fn (_ &MenuSnapshotHost) display_short(sha &string) string {
	return (*sha)[..7].clone()
}

fn (_ &MenuSnapshotHost) upgrade_repository(_ commitcontextmenu.WeakEntity) ?commitcontextmenu.RepositorySnapshot {
	return none
}

fn (_ &MenuSnapshotHost) upgrade_workspace(_ commitcontextmenu.WeakEntity) bool { return false }
fn (_ &MenuSnapshotHost) task_inventory(_ commitcontextmenu.WeakEntity) ?u64 { return none }

fn (_ &MenuSnapshotHost) resolve_global_tasks_with_tag(_ u64, _ &string, _ &commitcontextmenu.TaskContext) ![]commitcontextmenu.ResolvedTask {
	return error('native task inventory is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) open_commit_view(_ string, _ commitcontextmenu.WeakEntity, _ commitcontextmenu.WeakEntity) ! {
	return error('native commit view is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) write_to_clipboard(_ string) ! {
	return error('native clipboard is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) create_tag_at_commit(_ &string, _ bool, _ commitcontextmenu.WeakEntity, _ commitcontextmenu.WeakEntity) ! {
	return error('native tag creation is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) open_at_commit(_ string) ! {
	return error('native git graph is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) docs_url(slug &string) !string {
	return releasechannel.ReleaseChannel.stable.docs_url(slug)
}

fn (_ &MenuSnapshotHost) open_url(_ &string) ! {
	return error('native browser is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) schedule_resolved_task(_ commitcontextmenu.WeakEntity, _ commitcontextmenu.ResolvedTask, _ bool) ! {
	return error('native task scheduling is not connected in the smoke example')
}

fn (_ &MenuSnapshotHost) log_error(message &string) { panic(*message) }

fn main() {
	check_scheduler()
	check_feature_flags()
	check_openai_batches()
	check_notifications()
	check_command_history()
	check_commit_menu()
	check_linux_power()
	check_inspector()
	check_list_header()
	check_agent_tools()
	check_publish_plan()
	check_extension_routes()
	check_tool_schema()
	check_collaboration_server()
	check_model_selector()
	check_system_specs()
	check_cargo_locator()
	check_prediction()
	check_collaboration_cli()
	check_release_channel()
	println('All 20 ranked translations passed the combined ownership smoke.')
}
