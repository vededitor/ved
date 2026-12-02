// SPDX-License-Identifier: GPL-3.0-or-later
module actionlog

import sync.arc

// Explicit contracts for sibling modules: buffer/CRDT, GPUI, project, diff,
// filesystem and telemetry. The compiler never links these to invented success.
// Native callbacks returning ! fail until installed. Save/delete callbacks start
// real asynchronous work and return owned task tickets; await_task joins it.
pub struct NativeApi {
pub:
	retain_entity              fn (u64, EntityKind, u64) !    = missing_entity
	release_entity             fn (u64, EntityKind, u64)      = ignore_entity
	downgrade_entity           fn (u64, EntityKind, u64) !u64 = missing_downgrade
	upgrade_entity             fn (u64, u64) ?EntityIdentity  = absent_upgrade
	release_weak               fn (u64, u64)                  = ignore_id
	read_buffer                fn (u64, u64) !SnapshotData    = missing_read
	retain_snapshot            fn (u64, u64) !                = missing_snapshot
	release_snapshot           fn (u64, u64)                  = ignore_id
	register_lsp               fn (u64, u64, u64) !u64        = missing_register
	create_diff                fn (u64, &SnapshotData) !u64   = missing_diff
	install_restore_operations fn (u64, u64) !                = missing_restore
	subscribe_buffer           fn (u64, u64, u64) !u64        = missing_register
	start_maintainer           fn (u64, u64, u64) !u64        = missing_register
	subscribe_git              fn (u64, u64, u64) !u64        = missing_register
	release_resource           fn (u64, ResourceKind, u64)    = ignore_resource
	wake_maintainer            fn (u64, u64, u64)             = ignore_wake
	open_git_diff              fn (u64, u64, u64) !u64        = missing_git
	git_base                   fn (u64, u64) !string          = missing_git_base
	// Resolves the Rust await, then returns the actual diff snapshot's hunks.
	set_diff_base       fn (u64, u64, &string, &SnapshotData) ![]DiffHunk = missing_set_diff
	has_diff_hunks      fn (u64, u64, u64) !bool = missing_has_hunks
	diff_counts         fn (u64, u64) !DiffStats = missing_counts
	edits_since         fn (u64, &SnapshotData, &SnapshotData) ![]PointEdit = missing_edits
	line_diff           fn (u64, &string, &string) ![]RowEdit               = missing_line_diff
	make_anchor         fn (u64, &SnapshotData, Point, Bias) !Anchor        = missing_anchor
	resolve_anchor      fn (u64, u64, Anchor) !int              = missing_resolve
	edit_buffer         fn (u64, u64, &[]AnchorEdit) !          = missing_edit
	set_text            fn (u64, u64, &string) !                = missing_text
	restore_transaction fn (u64, u64, &string) !                = missing_restore_transaction
	save_buffer         fn (u64, u64, u64) !u64                 = missing_save
	delete_entry        fn (u64, u64, u64) !OptionalTicket      = missing_delete
	await_task          fn (u64, u64) !                         = missing_task
	cancel_task         fn (u64, u64)                           = ignore_id
	release_task        fn (u64, u64)                           = ignore_id
	forward_buffer      fn (u64, u64, ForwardKind, u64, bool) ! = missing_forward
	notify              fn (u64, u64)             = ignore_id
	telemetry           fn (u64, &TelemetryEvent) = ignore_telemetry
	log_error           fn (u64, &string)         = ignore_error
	release             fn (u64)                  = ignore_host
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('actionlog requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() { core.api.release(core.id) }

pub fn new_entity(host &Host, kind EntityKind, id u64) !Entity {
	core := host.core.get()
	core.api.retain_entity(core.id, kind, id)!
	return Entity{ core: arc.new(EntityCore{ host: host.clone(), kind: kind, id: id }) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ core: entity.core.clone() } }

pub fn (entity &Entity) id() u64 { return entity.core.get().id }

pub fn (entity &Entity) kind() EntityKind { return entity.core.get().kind }

pub fn (entity &Entity) strong_count() u64 { return entity.core.strong_count() }

// Native weak tokens follow the GPUI entity allocation/generation, even when
// several independently acquired V wrappers retain the same native entity.
pub fn (entity &Entity) downgrade() !WeakEntity {
	host := entity.host()
	core := host.core.get()
	token := core.api.downgrade_entity(core.id, entity.kind(), entity.id())!
	return WeakEntity{ core: arc.new(WeakEntityCore{ host: host.clone(), kind: entity.kind(), token: token }) }
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ core: weak.core.clone() } }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	lease := weak.core.get()
	core := lease.host.core.get()
	if identity := core.api.upgrade_entity(core.id, lease.token) {
		assert identity.kind == lease.kind
		// upgrade_entity already retained the native entity atomically. Do not
		// call retain_entity a second time when adopting that strong reference.
		return Entity{ core: arc.new(EntityCore{ host: lease.host.clone(), kind: identity.kind, id: identity.id }) }
	}
	return none
}

@[markused]
fn (mut core WeakEntityCore) drop() {
	host := core.host.core.get()
	host.api.release_weak(host.id, core.token)
	core.host.drop()
}

@[markused]
pub fn (mut entity Entity) drop() { entity.core.drop() }

@[markused]
pub fn (mut weak WeakEntity) drop() { weak.core.drop() }

@[markused]
fn (mut core EntityCore) drop() {
	host := core.host.core.get()
	host.api.release_entity(host.id, core.kind, core.id)
	core.host.drop()
}

fn (entity &'a Entity) host['a]() &'a Host { return &entity.core.get().host }

fn (entity &Entity) snapshot() !Snapshot {
	host := entity.host()
	core := host.core.get()
	data := core.api.read_buffer(core.id, entity.id())!
	core.api.retain_snapshot(core.id, data.native_snapshot)!
	return Snapshot{ core: arc.new(SnapshotCore{ host: host.clone(), data: data }) }
}

pub fn new_snapshot(host &Host, data SnapshotData) !Snapshot {
	core := host.core.get()
	core.api.retain_snapshot(core.id, data.native_snapshot)!
	return Snapshot{ core: arc.new(SnapshotCore{ host: host.clone(), data: data }) }
}

pub fn (snapshot &Snapshot) clone() Snapshot { return Snapshot{ core: snapshot.core.clone() } }

fn (snapshot &'a Snapshot) data_ref['a]() &'a SnapshotData { return &snapshot.core.get().data }

// An exported data snapshot owns its strings/collections independently.
pub fn (snapshot &Snapshot) data() SnapshotData { return snapshot.core.get().data.clone() }

@[markused]
pub fn (mut snapshot Snapshot) drop() { snapshot.core.drop() }

@[markused]
fn (mut core SnapshotCore) drop() {
	host := core.host.core.get()
	host.api.release_snapshot(host.id, core.data.native_snapshot)
	core.data = SnapshotData{}
	core.host.drop()
}

fn new_resource(host &Host, kind ResourceKind, id u64) Resource {
	return Resource{ host: host.clone(), kind: kind, id: id }
}

@[markused]
fn (mut resource Resource) drop() {
	core := resource.host.core.get()
	core.api.release_resource(core.id, resource.kind, resource.id)
	resource.host.drop()
}

fn ready_task(host &Host) Task { return Task{ host: host.clone() } }

fn failed_task(host &Host, failure string) Task {
	return Task{ host: host.clone(), failure: failure }
}

fn ticket_task(host &Host, ticket u64) Task { return Task{ host: host.clone(), tickets: [ticket] } }

// All tickets have already started. Joining them sequentially still waits for
// the same concurrently executing set; no ticket is discarded after an error.
pub fn (mut task Task) wait() ! {
	core := task.host.core.get()
	mut failure := task.failure.clone()
	if task.log_errors && failure.len > 0 { core.api.log_error(core.id, &failure) }
	for ticket in task.tickets {
		core.api.await_task(core.id, ticket) or {
			if task.log_errors {
				message := err.msg()
				core.api.log_error(core.id, &message)
			}
			if failure.len == 0 { failure = err.msg() }
		}
	}
	task.complete = true
	if !task.ignore_errors && failure.len > 0 { return error(failure) }
}

@[markused]
pub fn (mut task Task) drop() {
	core := task.host.core.get()
	for ticket in task.tickets {
		if !task.complete { core.api.cancel_task(core.id, ticket) }
		core.api.release_task(core.id, ticket)
	}
	task.tickets = []u64{}
	task.failure = ''
	task.host.drop()
}

fn join_tasks(host &Host, mut tasks []Task, log_errors bool) Task {
	mut tickets := []u64{}
	mut failures := []string{}
	for mut task in tasks {
		if task.failure.len > 0 { failures << task.failure.clone() }
		tickets << task.tickets
		task.tickets.clear()
		task.complete = true
	}
	return Task{ host: host.clone(), tickets: tickets, failure: failures.join('\n'), ignore_errors: true, log_errors: log_errors }
}

fn missing_entity(_ u64, _ EntityKind, _ u64) ! {
	return error('missing GPUI entity retention adapter')
}

fn missing_read(_ u64, _ u64) !SnapshotData { return error('missing Buffer snapshot adapter') }

fn missing_snapshot(_ u64, _ u64) ! { return error('missing CRDT snapshot retention adapter') }

fn missing_register(_ u64, _ u64, _ u64) !u64 {
	return error('missing GPUI/LSP registration adapter')
}

fn missing_diff(_ u64, _ &SnapshotData) !u64 {
	return error('missing BufferDiff constructor adapter')
}

fn missing_restore(_ u64, _ u64) ! { return error('missing RestoreDiffOperations adapter') }

fn missing_git(_ u64, _ u64, _ u64) !u64 {
	return error('missing Project::open_uncommitted_diff adapter')
}

fn missing_git_base(_ u64, _ u64) !string { return error('missing BufferDiff::base_text adapter') }

fn missing_set_diff(_ u64, _ u64, _ &string, _ &SnapshotData) ![]DiffHunk {
	return error('missing BufferDiff::set_base_text adapter')
}

fn missing_has_hunks(_ u64, _ u64, _ u64) !bool {
	return error('missing BufferDiff::hunks adapter')
}

fn missing_counts(_ u64, _ u64) !DiffStats {
	return error('missing BufferDiff::changed_row_counts adapter')
}

fn missing_edits(_ u64, _ &SnapshotData, _ &SnapshotData) ![]PointEdit {
	return error('missing text::BufferSnapshot::edits_since adapter')
}

fn missing_line_diff(_ u64, _ &string, _ &string) ![]RowEdit {
	return error('missing language::line_diff adapter')
}

fn missing_anchor(_ u64, _ &SnapshotData, _ Point, _ Bias) !Anchor {
	return error('missing CRDT anchor creation adapter')
}

fn missing_resolve(_ u64, _ u64, _ Anchor) !int {
	return error('missing CRDT anchor resolution adapter')
}

fn missing_edit(_ u64, _ u64, _ &[]AnchorEdit) ! { return error('missing Buffer::edit adapter') }

fn missing_text(_ u64, _ u64, _ &string) ! { return error('missing Buffer::set_text adapter') }

fn missing_restore_transaction(_ u64, _ u64, _ &string) ! {
	return error('missing Buffer transaction/set_text/append/end adapter')
}

fn missing_save(_ u64, _ u64, _ u64) !u64 { return error('missing Project::save_buffer adapter') }

fn missing_delete(_ u64, _ u64, _ u64) !OptionalTicket {
	return error('missing Project::delete_entry adapter')
}

fn missing_task(_ u64, _ u64) ! { return error('missing Task await adapter') }

fn missing_forward(_ u64, _ u64, _ ForwardKind, _ u64, _ bool) ! {
	return error('missing linked ActionLog GPUI routing adapter')
}

fn ignore_entity(_ u64, _ EntityKind, _ u64) {}

fn ignore_resource(_ u64, _ ResourceKind, _ u64) {}

fn ignore_wake(_ u64, _ u64, _ u64) {}

fn ignore_id(_ u64, _ u64) {}

fn ignore_host(_ u64) {}

fn ignore_telemetry(_ u64, _ &TelemetryEvent) {}

fn ignore_error(_ u64, _ &string) {}

fn missing_downgrade(_ u64, _ EntityKind, _ u64) !u64 {
	return error('missing generation-safe GPUI WeakEntity adapter')
}

fn absent_upgrade(_ u64, _ u64) ?EntityIdentity { return none }
