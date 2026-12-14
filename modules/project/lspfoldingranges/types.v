// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/lsp_store/folding_ranges.rs.
module lspfoldingranges

import sync.arc

#include "@VMODROOT/modules/project/lspfoldingranges/native.h"
fn C.zed_folding_next_fetch_id() u64

pub struct Version implements IClone {
pub:
	clocks map[u64]u64
}

pub fn (version &Version) changed_since(other &Version) bool {
	for replica, counter in version.clocks {
		if counter > (other.clocks[replica] or { u64(0) }) { return true }
	}
	return false
}

pub fn (version &Version) equal(other &Version) bool {
	return !version.changed_since(other) && !other.changed_since(version)
}

pub struct Anchor {
pub:
	id u64
}

pub struct AnchorRange {
pub:
	start Anchor
	end Anchor
}

pub struct LspFoldingRange implements IClone {
pub:
	range AnchorRange
	collapsed_text ?string
}

// The text-module adapter supplies the snapshot's total anchor ordering,
// including CRDT positions and bias when visible offsets coincide.
pub struct Snapshot implements IClone {
pub:
	anchor_order map[u64]u64
}

pub fn (snapshot &Snapshot) compare(left Anchor, right Anchor) int {
	l := snapshot.anchor_order[left.id] or { panic('missing anchor ordering') }
	r := snapshot.anchor_order[right.id] or { panic('missing anchor ordering') }
	return if l < r { -1 } else if l > r { 1 } else { 0 }
}

pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub fn buffer(id u64, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{id, release})
}

pub struct FetchJob implements Owned, Drop {
pub:
	buffer arc.Arc[NativeLease]
	fetch_id u64
	query_version Version
	queried_servers map[u64]bool
	// Zero or one set is Option<HashSet<LanguageServerId>>.
	for_servers []map[u64]bool
}

@[markused]
pub fn (mut job FetchJob) drop() { job.buffer.drop() }

// Shared future state is confined to the GPUI/context executor. The scheduler
// retains a Weak reference; cancellation of the last owning task/cache entry
// destroys its still-pending job and native scheduler token.
pub struct FetchState implements Drop {
	handle NativeLease
mut:
	jobs []FetchJob
	completed bool
	started bool
	failed bool
	error_message string
	values []LspFoldingRange
}

@[markused]
pub fn (mut state FetchState) drop() {
	state.jobs.clear()
	state.values.clear()
	state.error_message = ''
	state.handle.drop()
}

pub struct FoldingRangeTask implements Owned {
	ready bool
	values []LspFoldingRange
	shared []arc.Arc[FetchState]
}

pub fn (task &FoldingRangeTask) task_id() ?u64 {
	if task.ready { return none }
	return task.shared[0].get().handle.id
}

pub fn (task &FoldingRangeTask) same_work(other &FoldingRangeTask) bool {
	return !task.ready && !other.ready && arc.ptr_eq(&task.shared[0], &other.shared[0])
}

pub struct RunningFetch implements IClone {
pub:
	id u64
	version Version
	servers map[u64]bool
	task arc.Arc[FetchState]
}

pub struct FoldingRangeData implements IClone {
pub mut:
	ranges map[u64][]LspFoldingRange
	fetched_servers map[u64]bool
	ranges_update []RunningFetch
}

pub struct LspData implements IClone {
pub mut:
	buffer_version Version
	folding_ranges []FoldingRangeData
}

pub struct LspStore {
pub mut:
	lsp_data map[u64]LspData
}

pub struct Ack {}

pub struct RemoteResponse implements IClone {
pub:
	server_id u64
	payload string
}

pub struct RemoteBatch {
pub:
	available bool
pub mut:
	responses []RemoteResponse
}

pub struct ServerRanges implements IClone {
pub:
	server_id u64
	ranges []LspFoldingRange
}

pub struct Fetched {
pub:
	available bool
	ranges map[u64][]LspFoldingRange
}

struct DecodeRequest {
	server_id u64
	request NativeLease
}
