// SPDX-License-Identifier: GPL-3.0-or-later
// Link all ten ports and check source-local policy plus actual retained owners.
module main

import modules.telemetry.benchmetrics
import modules.collaboration.collabclient
import modules.editor.editornavigation
import modules.editor.foldmap
import modules.platform.linux.linuxplatform
import modules.workspace.multiworkspace
import modules.remote.remoteclient
import modules.language.syntaxmap
import modules.text.textrope
import modules.workspace.workspacenotifications

// This fixture allocates real native handles, checks use/release validity, and
// counts their final destruction. It is shared with the Linux behavior tests.
#flag -I @VMODROOT/modules/platform/linux/linuxplatform
#include "test_counters.h"

fn C.lp_native_new(int) u64
fn C.lp_native_release(u64)
fn C.lp_native_call(u64)
fn C.lp_open_count(int) int
fn C.lp_close_count(int) int
fn C.lp_outstanding() int

fn release_id(id u64) { C.lp_native_release(id) }

fn release_editor(resource &editornavigation.NativeResource) {
	C.lp_native_release(resource.id)
}

fn release_workspace(resource &multiworkspace.NativeResource) {
	C.lp_native_release(resource.id)
}

fn release_remote(resource &remoteclient.NativeResource) {
	C.lp_native_release(resource.id)
}

fn release_notification(resource &workspacenotifications.NativeResource) {
	C.lp_native_release(resource.id)
}

fn release_metric(resource &benchmetrics.NativeResource) {
	C.lp_native_release(u64(resource.id))
}

fn check_rope_and_fold_owners() {
	text := 'aé🙂\nnext'
	mut original := textrope.rope_from_str(&text)
	mut retained := original.clone()
	assert original.strong_count() == 2
	replacement := 'b'
	original.replace(textrope.ByteRange{ start: 0, end: 1 }, &replacement)
	assert *original.text() == 'bé🙂\nnext'
	original.drop()
	assert *retained.text() == text
	assert retained.strong_count() == 1
	assert retained.max_point() == textrope.Point{ row: 1, column: 4 }
	assert retained.offset_to_point(8) == textrope.Point{ row: 1, column: 0 }
	assert retained.clip_offset(4, .left) == 3
	assert retained.clip_offset(4, .right) == 7
	clusters := 'a\u0301🙂'
	assert textrope.grapheme_boundaries(&clusters) == [0, 3, 7]
	retained.drop()

	mut capture := foldmap.new_resource(C.lp_native_new(0), release_id)
	mut renderer := foldmap.new_fold_renderer(foldmap.FoldRenderData{ resource: capture.clone() })
	mut first := foldmap.new_placeholder(renderer.clone(), foldmap.PlaceholderOptions{
		collapsed_texts: ['…'.to_owned()]
		type_tag:        1
	})
	mut second := foldmap.new_placeholder(renderer.clone(), foldmap.PlaceholderOptions{
		collapsed_texts: ['…'.to_owned()]
		merge_adjacent:  false
		type_tag:        2
	})
	// Rust placeholder equality compares the callback, width constraint and text.
	assert first.eq(&second)
	assert capture.strong_count() == 2
	renderer.drop()
	first.drop()
	capture.drop()
	assert C.lp_close_count(0) == 0
	assert second.collapsed_text_clone() or { panic('collapsed text disappeared') } == '…'
	second.drop()
	assert C.lp_close_count(0) == 1
}

fn check_editor_owner_and_selection() {
	mut native := editornavigation.native(editornavigation.NativeResource{
		id:      C.lp_native_new(1)
		kind:    'editor'.to_owned()
		release: release_editor
	})
	mut weak := native.downgrade()
	mut editor := editornavigation.editor(native.clone(), editornavigation.backend(editornavigation.Backend{}),
		1, editornavigation.NavigationState{})
	assert native.strong_count() == 2
	native.drop()
	assert C.lp_close_count(1) == 0
	if mut snapshot := editor.get().snapshot() {
		snapshot.drop()
		panic('unconnected editor snapshot service unexpectedly succeeded')
	} else {
		assert err.msg() == 'editor sibling adapter unavailable: snapshot'
	}
	editor.drop()
	assert C.lp_close_count(1) == 1
	assert weak.upgrade() == none
	weak.drop()

	mut selection := editornavigation.Selection{
		start: editornavigation.Point{ column: 3 }
		end:   editornavigation.Point{ column: 8 }
	}
	selection.set_head(editornavigation.Point{ column: 1 }, editornavigation.SelectionGoal{})
	assert selection.reversed
	assert selection.head().column == 1 && selection.tail().column == 3
	selection.collapse_to(editornavigation.Point{ row: 2, column: 4 }, editornavigation.SelectionGoal{})
	assert selection.is_empty() && !selection.reversed
}

fn check_workspace_path_owners() {
	mut native := multiworkspace.native(multiworkspace.NativeResource{
		id:      C.lp_native_new(2)
		kind:    'native path'.to_owned()
		release: release_workspace
	})
	// A native path adapter supplies sorted equality keys and input-order indices.
	mut paths := multiworkspace.PathList{
		paths: [
			multiworkspace.Path{ identity: '/a'.to_owned(), display: '/a'.to_owned(), native: [native.clone()] },
			multiworkspace.Path{ identity: '/b'.to_owned(), display: '/b'.to_owned() },
		]
		order: [1, 0]
	}
	mut reordered := paths.clone()
	reordered.order = [0, 1]
	assert paths.equal(&reordered)
	reordered.drop()
	mut ordered := multiworkspace.PathBatch{ values: paths.ordered_paths() }
	assert ordered.values[0].identity == '/b' && ordered.values[1].identity == '/a'
	paths.drop()
	assert native.strong_count() == 2
	native.drop()
	assert C.lp_close_count(2) == 0
	C.lp_native_call(ordered.values[1].native[0].resource().id)
	ordered.drop()
	assert C.lp_close_count(2) == 1
}

fn check_parser_owner_and_highlights() {
	mut native := syntaxmap.native_handle(syntaxmap.NativeResource{
		id:      C.lp_native_new(3)
		release: release_id
	})
	mut request := syntaxmap.ParseRequest{ parser: native.clone(), text: 'aé🙂'.bytes(), start_byte: 1 }
	mut retained := request.clone()
	request.drop()
	assert native.strong_count() == 2
	native.drop()
	assert C.lp_close_count(3) == 0
	C.lp_native_call(retained.parser.id())
	// Tree-sitter's byte callback permits the middle of a UTF-8 scalar.
	assert retained.bytes_at(1) == [u8(0xa9), 0xf0, 0x9f, 0x99, 0x82]
	retained.drop()
	assert C.lp_close_count(3) == 1

	captures := [
		syntaxmap.CaptureRange{
			range:     syntaxmap.ByteRange{ start: 0, end: 6 }
			reference: syntaxmap.HighlightCaptureRef{ grammar_index: 0, capture_id: 1 }
		},
		syntaxmap.CaptureRange{
			range:     syntaxmap.ByteRange{ start: 2, end: 4 }
			reference: syntaxmap.HighlightCaptureRef{ grammar_index: 1, capture_id: 2 }
		},
	]
	regions := syntaxmap.flatten_capture_regions(syntaxmap.ByteRange{ start: 0, end: 6 }, &captures)
	assert regions.len == 3
	assert regions[0].range == syntaxmap.ByteRange{ start: 0, end: 2 }
	assert regions[1].range == syntaxmap.ByteRange{ start: 2, end: 4 }
	assert regions[1].stack.len == 2 && regions[1].stack[1].capture_id == 2
	assert regions[2].range == syntaxmap.ByteRange{ start: 4, end: 6 }
	assert regions[2].stack.len == 1
}

fn check_remote_and_collaboration_owners() {
	mut native := remoteclient.native_handle(remoteclient.NativeResource{
		id:      C.lp_native_new(4)
		name:    'remote entity'.to_owned()
		release: release_remote
	})
	mut entity := collabclient.entity(collabclient.EntityData{
		type_name: 'retained project'.to_owned()
		resource:  native.clone()
	})
	mut weak := entity.downgrade()
	mut retained := entity.clone()
	assert native.strong_count() == 2
	native.drop()
	entity.drop()
	assert C.lp_close_count(4) == 0
	if mut upgraded := weak.upgrade() {
		upgraded.drop()
	} else {
		panic('retained collaboration entity expired')
	}
	retained.drop()
	assert weak.upgrade() == none
	weak.drop()
	assert C.lp_close_count(4) == 1

	mut state := remoteclient.State{ kind: .connected }
	state.heartbeat_missed()
	state.heartbeat_missed()
	assert state.missed_heartbeats == 2 && state.can_reconnect()
	assert remoteclient.connection_state_from(&state) == .heartbeat_missed
	state.heartbeat_recovered()
	assert state.kind == .connected && state.missed_heartbeats == 0
	state.drop()
	status := collabclient.Status{ kind: .reconnecting }
	assert status.was_connected() && status.is_signing_in() && !status.is_connected()
	assert collabclient.Status{ kind: .upgrade_required }.is_signed_out()
}

fn check_linux_callback_and_missing_runtime() {
	mut native := linuxplatform.new_resource(C.lp_native_new(5), release_id)
	mut callback := linuxplatform.Callback{ resource: native.clone() }
	mut retained := callback.clone()
	callback.drop()
	if mut platform := linuxplatform.new_platform(linuxplatform.Host{ resource: native.clone() },
		linuxplatform.Features{}, linuxplatform.WindowingModes{ headless: true }) {
		platform.drop()
		panic('unconnected Linux event-loop service unexpectedly succeeded')
	} else {
		assert err.msg().contains('event_loop_new is unavailable')
	}
	assert native.strong_count() == 2
	native.drop()
	assert C.lp_close_count(5) == 0
	C.lp_native_call(retained.resource.get().id)
	retained.drop()
	assert C.lp_close_count(5) == 1

	mut input := linuxplatform.XkbKey{ utf32: u32(`<`), utf8: '<'.to_owned(), symbol: 'less'.to_owned() }
	mut key := linuxplatform.keystroke_from_key(&input, linuxplatform.Modifiers{ shift: true }, 59)
	input.drop()
	assert key.key == '<' && !key.modifiers.shift
	assert key.key_char_clone() or { panic('printable key lost its text') } == '<'
	key.drop()
}

fn check_notification_callback_and_timing() {
	mut native := workspacenotifications.native(workspacenotifications.NativeResource{
		id:      C.lp_native_new(6)
		kind:    'notification capture'.to_owned()
		release: release_notification
	})
	mut callback := workspacenotifications.Callback{ capture: [native.clone()] }
	mut retained := callback.clone()
	callback.drop()
	native.drop()
	assert C.lp_close_count(6) == 0
	mut host := workspacenotifications.Backend{}
	mut unavailable := false
	retained.call(&host, 1, 1) or {
		assert err.msg() == 'caller notification callback unavailable'
		unavailable = true
	}
	assert unavailable
	host.drop()
	retained.drop()
	assert C.lp_close_count(6) == 1
	assert workspacenotifications.severity_delay(.critical) == none
	assert workspacenotifications.severity_delay(.error) or { panic('error timeout missing') } == u64(30_000_000_000)
	assert workspacenotifications.severity_delay(.warning) or { panic('warning timeout missing') } == u64(20_000_000_000)
}

fn check_metric_formatter_owner() {
	mut native := benchmetrics.native_handle(benchmetrics.NativeResource{
		id:      i64(C.lp_native_new(7))
		name:    'formatter context'.to_owned()
		release: release_metric
	})
	mut formatter := benchmetrics.CountFormatter{ unit: 'events'.to_owned(), native: [native.clone()] }
	mut retained := formatter.clone()
	formatter.drop()
	assert native.strong_count() == 2
	native.drop()
	assert C.lp_close_count(7) == 0
	mut values := [1000.0, 3000.0]
	assert retained.scale_values(2000, mut values) == 'K events'
	assert values == [1.0, 3.0]
	assert *retained.unit_name() == 'events'
	retained.drop()
	assert C.lp_close_count(7) == 1
	assert benchmetrics.MetricScope.calling_thread.label() == 'the calling thread'
}

fn main() {
	check_rope_and_fold_owners()
	check_editor_owner_and_selection()
	check_workspace_path_owners()
	check_parser_owner_and_highlights()
	check_remote_and_collaboration_owners()
	check_linux_callback_and_missing_runtime()
	check_notification_callback_and_timing()
	check_metric_formatter_owner()
	for kind in 0 .. 8 {
		assert C.lp_open_count(kind) == 1 && C.lp_close_count(kind) == 1
	}
	assert C.lp_outstanding() == 0
	println('All ten ownership translations linked; retained native owners, source-local policies and explicit missing-service errors passed.')
}
