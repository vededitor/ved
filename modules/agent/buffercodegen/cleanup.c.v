// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

import sync

#include "@VMODROOT/modules/agent/buffercodegen/shared_cleanup.h"

fn C.zed_buffercodegen_release_state(voidptr)

@[markused]
fn destroy_shared_lock(mut mutex sync.RwMutex) { mutex.destroy() }

@[markused]
fn (mut state AlternativeState) drop() {
	// Replace owned fields so ownership cleanup destroys their original storage.
	// drop_owned on a borrowed field would instead acquire and destroy a copy.
	state.generation = []Generation{}
	state.subscriptions = []Resource{}
	state.buffer.drop()
	state.old_buffer.drop()
	state.builder.drop()
	state.snapshot.drop()
	state.last_equal_ranges = []AnchorRange{}
	state.status = CodegenStatus{}
	state.diff = Diff{}
	state.edits = []Edit{}
	state.line_operations = []LineOperation{}
	state.completion = Text{}
	state.selected_text = Text{}
	state.message_id = Text{}
	state.session_id = ''
	state.description = Text{}
	state.failure = Text{}
	state.events = []CodegenEvent{}
}

@[markused]
pub fn (mut value Snapshot) drop() {
	value.lease.drop()
	// The unique owned string belongs to this snapshot; its public view remains
	// immutable. Custom Drop replaces automatic field cleanup in this compiler.
	unsafe { value.content.free() }
}

@[markused]
fn (mut core AlternativeCore) drop() {
	mut allocation := voidptr(0)
	lock core.data {
		core.data.drop()
		allocation = voidptr(&core.data)
	}
	// SAFETY: only the last Arc owner invokes this destructor. All strong polls
	// have finished; WeakAlternative cannot resurrect it. The private payload
	// is destroyed and the lock is unlocked before its wrapper is released.
	unsafe { C.zed_buffercodegen_release_state(allocation) }
	core.host.drop()
}
