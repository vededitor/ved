// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit continuations preserve await points and own each outstanding query.
module editornavigation

import sync.arc

fn (task &NavigationTask) owner() !arc.Arc[Editor] {
	if task.editor.len == 0 { return error('editor owner missing') }
	if value := task.editor[0].upgrade() { return value }
	return error('editor released')
}

fn (mut task NavigationTask) finish() ! {
	task.completed = true
	task.stage = .done
	for i in 0 .. task.cleanup.len { task.cleanup[i].get().run()! }
	task.tasks.clear()
	task.children.clear()
	task.editor.clear()
	task.buffer.clear()
	task.project.clear()
	task.workspace.clear()
	task.origin.clear()
	task.links.clear()
	task.first_link.clear()
	task.locations.clear()
	task.groups.clear()
	task.lsp.clear()
	task.files.clear()
	task.cleanup.clear()
	task.host.drop()
}

pub fn (mut task NavigationTask) poll() !bool {
	if task.completed { return true }
	done := task.step() or {
		task.finish() or {}
		return error(err.msg())
	}
	if done { task.finish()! }
	return done
}

fn (mut task NavigationTask) step() !bool {
	return match task.kind {
		.ready { true }
		.definition_fallback { task.poll_fallback()! }
		.definitions, .definition_locations, .reference_locations { task.poll_query()! }
		.reference_cycle, .references { task.poll_references()! }
		.hover { task.poll_hover()! }
		.compute_location { task.poll_compute_location()! }
		.url { task.poll_url()! }
		.file { task.poll_file()! }
		.symbol { task.poll_symbol()! }
	}
}

fn (mut task NavigationTask) poll_fallback() !bool {
	if !task.children[0].poll()! { return false }
	task.navigated = task.children[0].navigated
	if task.navigated || task.stage == .navigating || task.fallback == .none { return true }
	mut owner := task.owner()!
	defer { owner.drop() }
	mut references := find_all_references(&owner, true)!
	defer { references.drop() }
	if references.values.len == 0 { return true }
	task.children = references.values.clone()
	task.stage = .navigating
	return false
}

fn (mut task NavigationTask) poll_query() !bool {
	if task.stage == .navigating {
		if !task.children[0].poll()! { return false }
		task.navigated = task.children[0].navigated
		return true
	}
	if task.tasks.len == 0 { return error('native query task missing') }
	mut reply := task.host.get().poll(task.host.get().resource.resource(), &task.tasks[0])!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	if reply.status == .failed { return error(reply.error_message.clone()) }
	task.tasks.clear()
	if task.kind == .reference_locations {
		if reply.present { task.result_locations = reply.locations.clone() }
		return true
	}
	if !reply.present { return true }
	mut owner := task.owner()!
	defer { owner.drop() }
	mut links := LinkBatch{}
	defer { links.drop() }
	for i in 0 .. reply.links.len {
		keep := task.host.get().flag(Call{ kind: .exclude_link, objects: [task.buffer[0].clone()], anchors: [task.head], links: [reply.links[i].clone()] })!
		if keep {
			if task.kind == .definition_locations {
				task.result_locations << reply.links[i].target.clone()
			} else {
				links.values << HoverLink{ kind: .text, text: [reply.links[i].clone()] }
			}
		}
	}
	if task.kind == .definition_locations { return true }
	task.children = [navigate_to_hover_links(&owner, task.definition_kind, links.values.clone(), task.origin.clone(), task.split)!]
	task.stage = .navigating
	return false
}

fn (mut task NavigationTask) poll_compute_location() !bool {
	if task.tasks.len == 0 {
		mut owner := task.owner()!
		defer { owner.drop() }
		mut reply := task.host.get().invoke(Call{ kind: .open_local_buffer_via_lsp, objects: [task.project[0].clone()], text: task.lsp[0].uri.clone(), count: task.lsp[0].server_id })!
		defer { reply.drop() }
		task.tasks = reply.native.clone()
	}
	if task.tasks.len == 0 { return error('open local buffer task missing') }
	mut reply := task.host.get().poll(task.host.get().resource.resource(), &task.tasks[0])!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	if reply.status == .failed { return error('open local buffer: ${reply.error_message}') }
	if reply.native.len == 0 { return error('open local buffer returned no buffer') }
	start := task.host.get().point(Call{ kind: .clip_utf16, objects: [reply.native[0].clone()], points: [task.lsp[0].range.start], bias: .left })!
	end := task.host.get().point(Call{ kind: .clip_utf16, objects: [reply.native[0].clone()], points: [task.lsp[0].range.end], bias: .left })!
	anchor_start := task.host.get().anchor(Call{ kind: .anchor_after_utf16, objects: [reply.native[0].clone()], points: [start] })!
	anchor_end := task.host.get().anchor(Call{ kind: .anchor_before_utf16, objects: [reply.native[0].clone()], points: [end] })!
	task.result_locations = [Location{ buffer: reply.native[0].clone(), range: AnchorRange{ start: anchor_start, end: anchor_end } }]
	return true
}

fn (mut task NavigationTask) poll_url() !bool {
	mut reply := task.host.get().invoke(Call{
		kind:    if task.query_present {
			CallKind.find_url_range
		} else {
			CallKind.find_url
		}
		objects: [task.buffer[0].clone()]
		anchors: if task.query_present {
			[task.head, task.source_anchor]
		} else {
			[task.head]
		}
	})!
	defer { reply.drop() }
	if reply.present {
		open_native_url(task.host.get(), &reply.text, task.window_id)!
		task.navigated = true
	}
	return true
}

fn open_native_url(host &Backend, url &string, window_id u64) ! {
	if !host.flag(Call{ kind: .window_available, window_id: window_id })! {
		return error('window released')
	}
	zed := host.flag(Call{ kind: .parse_zed_link, text: url.clone() })!
	host.perform(Call{ kind: if zed { CallKind.dispatch_zed_url } else { CallKind.open_url }, window_id: window_id, text: url.clone() })!
}

fn (mut task NavigationTask) poll_file() !bool {
	if task.tasks.len == 0 {
		if task.files.len > 0 {
			task.start_file_open()!
		} else {
			mut objects := NativeBatch{ values: task.buffer.clone() }
			defer { objects.drop() }
			objects.values << task.project.clone()
			mut reply := task.host.get().invoke(Call{ kind: .find_file, objects: objects.values.clone(), anchors: [task.head], window_id: task.window_id })!
			defer { reply.drop() }
			task.tasks = reply.native.clone()
		}
	}
	if task.tasks.len == 0 { return error('file navigation task missing') }
	mut reply := task.host.get().poll(task.host.get().resource.resource(), &task.tasks[0])!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	if reply.status == .failed { return error(reply.error_message.clone()) }
	task.tasks.clear()
	if task.stage != .opening {
		if reply.files.len == 0 { return true }
		task.files = reply.files.clone()
		task.start_file_open()!
		return false
	}
	if reply.native.len == 0 { return error('open path returned no item') }
	task.host.get().perform(Call{
		kind:      .navigate_file_target
		objects:   [
			task.files[0].native.clone(),
			reply.native[0].clone(),
		]
		window_id: task.window_id
	})!
	task.navigated = true
	return true
}

fn (mut task NavigationTask) start_file_open() ! {
	if task.workspace.len == 0 { return error('file navigation workspace missing') }
	mut reply := task.host.get().invoke(Call{
		kind:      .open_resolved_path
		objects:   [
			task.workspace[0].clone(),
			task.files[0].path.clone(),
		]
		window_id: task.window_id
	})!
	defer { reply.drop() }
	task.tasks = reply.native.clone()
	task.stage = .opening
}

fn (mut task NavigationTask) poll_symbol() !bool {
	if task.tasks.len == 0 {
		mut owner := task.owner() or { return true }
		defer { owner.drop() }
		mut snapshot := owner.get().snapshot()!
		defer { snapshot.drop() }
		if snapshot.singleton.len == 0 { return true }
		remote := task.host.get().scalar(Call{ kind: .buffer_remote_id, objects: [snapshot.singleton[0].clone()] })!
		mut reply := task.host.get().invoke(Call{ kind: .buffer_outline_items, objects: [owner.get().native.clone()], count: remote })!
		defer { reply.drop() }
		task.tasks = reply.native.clone()
	}
	if task.tasks.len == 0 { return error('outline query task missing') }
	mut reply := task.host.get().poll(task.host.get().resource.resource(), &task.tasks[0])!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	if reply.status == .failed { return error(reply.error_message.clone()) }
	mut owner := task.owner()!
	defer { owner.drop() }
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	cursor := task.host.get().scalar(Call{ kind: .offset_for_anchor, objects: [snapshot.native.clone()], anchors: [task.head] })!
	if !task.host.get().flag(Call{ kind: .window_available, window_id: task.window_id })! {
		return error('window released')
	}
	mut best := []int{}
	mut distance := i64(0)
	for i in 0 .. reply.outlines.len {
		mut converted := task.host.get().invoke(Call{ kind: .offset_range_for_anchors, objects: [snapshot.native.clone()], anchor_ranges: [reply.outlines[i].source_range] })!
		defer { converted.drop() }
		if !converted.present { continue }
		range := converted.offset_range
		a := i64(range.start) - i64(cursor)
		b := i64(range.end) - i64(cursor)
		abs_a := if a < 0 { -a } else { a }
		abs_b := if b < 0 { -b } else { b }
		nearest := if abs_a < abs_b { abs_a } else { abs_b }
		toward := sign_i64(a) == sign_i64(i64(task.symbol_offset))
		contains := range.start <= cursor && cursor < range.end
		if toward && !contains && (best.len == 0 || nearest < distance) {
			best = [i]
			distance = nearest
		}
	}
	if best.len == 0 { return true }
	mut range := task.host.get().invoke(Call{ kind: .offset_range_for_anchors, objects: [snapshot.native.clone()], anchor_ranges: [reply.outlines[best[0]].source_range] })!
	defer { range.drop() }
	if !range.present { return true }
	task.host.get().perform(Call{
		kind:      .change_selections
		objects:   [owner.get().native.clone()]
		window_id: task.window_id
		space:     .offset
		offsets:   [
			range.offset_range.start,
			range.offset_range.start,
		]
		effects:   SelectionEffects{ scroll: .newest, unfold: true }
	}) or { task.host.get().perform(Call{ kind: .log_error, text: err.msg() })! }
	return true
}

fn sign_i64(value i64) i64 {
	return if value < 0 {
		-1
	} else if value > 0 {
		1
	} else {
		0
	}
}
