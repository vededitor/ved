// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import sync.arc

pub enum JournalKind {
	begin_foreground
	end_foreground
	task_poll
	input
	action
	frame_pending
	draw
	present
	view
	window_closed
}

pub struct JournalEntry implements IClone {
	task ?TaskTiming
pub:
	kind                JournalKind
	window_id           u64
	name                string
	start               Instant
	end                 Instant
	caused_invalidation bool
	frame               ?FrameTiming
	present             ?PresentTiming
	phase               ViewPhase
	self_duration       Duration
}

pub fn (entry &JournalEntry) task_clone() ?TaskTiming {
	if value := entry.task { return value.clone() }
	return none
}

pub struct Journal implements IClone {
pub:
	resource          arc.Arc[NativeResource]
	record            fn (&NativeResource, &JournalEntry) !    = unavailable_journal_record
	power_interrupted fn (&NativeResource, Instant) !bool      = unavailable_power_check
	frame_valid       fn (&NativeResource, u64, Instant) !bool = unavailable_frame_check
}

fn unavailable_journal_record(_ &NativeResource, _ &JournalEntry) ! {
	return error('gpuiprofiler: connect journal recorder')
}

fn unavailable_power_check(_ &NativeResource, _ Instant) !bool {
	return error('gpuiprofiler: connect journal power history')
}

fn unavailable_frame_check(_ &NativeResource, _ u64, _ Instant) !bool {
	return error('gpuiprofiler: connect journal frame validity')
}

pub fn placeholder_journal() Journal { return Journal{ resource: empty_resource() } }

fn (journal &Journal) emit(entry JournalEntry) ! {
	defer { drop_owned(entry) }
	journal.record(journal.resource.get(), &entry)!
}

fn (journal &Journal) power_interrupted_since(start Instant) !bool {
	return journal.power_interrupted(journal.resource.get(), start)
}

fn (journal &Journal) frame_sample_is_valid(window u64, start Instant) !bool {
	return journal.frame_valid(journal.resource.get(), window, start)
}

pub struct ActionService implements IClone {
pub:
	resource arc.Arc[NativeResource]
	begin    fn (&NativeResource, u64) !string = unavailable_begin_action
	save     fn (&NativeResource) !            = unavailable_save_action
}

fn unavailable_begin_action(_ &NativeResource, _ u64) !string {
	return error('gpuiprofiler: connect actions.update_running_action and GPUI App')
}

fn unavailable_save_action(_ &NativeResource) ! {
	return error('gpuiprofiler: connect actions.save_action_timing')
}

pub fn placeholder_actions() ActionService { return ActionService{ resource: empty_resource() } }
