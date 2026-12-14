module watcherdiagnostics

import sync
import sync.arc
import math.unsigned

// These two private cells implement Mutex interior mutability. Their pointers
// have exactly one owning Drop wrapper, shared through Arc. Mutable access is
// confined to the corresponding mutex; no references to their contents escape.
@[heap]
struct RecordingCell {
mut:
	mutex &sync.Mutex
	started_at_unix_millis unsigned.Uint128
	dropped_events u64
	events []arc.Arc[WatchDiagnosticEvent]
	head int
}

struct RecordingStorage implements Owned, Drop {
	cell &RecordingCell
}
fn (mut storage RecordingStorage) drop() {
	mut cell := unsafe { storage.cell }
	for mut event in cell.events { event.drop() }
	unsafe { cell.events.free() }
	cell.mutex.destroy()
	unsafe { free(cell.mutex); free(cell) }
}

@[heap]
struct RecorderCell {
mut:
	mutex &sync.Mutex
	recordings []arc.Weak[RecordingStorage]
}
pub struct DiagnosticRecorder implements Owned, Drop {
	cell &RecorderCell
}
pub fn new_recorder() DiagnosticRecorder {
	return DiagnosticRecorder{cell: &RecorderCell{mutex: sync.new_mutex()}}
}
fn (mut recorder DiagnosticRecorder) drop() {
	mut cell := unsafe { recorder.cell }
	for mut recording in cell.recordings { recording.drop() }
	unsafe { cell.recordings.free() }
	cell.mutex.destroy()
	unsafe { free(cell.mutex); free(cell) }
}

pub fn (recorder &DiagnosticRecorder) record(event EventBuilder) {
	mut cell := unsafe { recorder.cell }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	mut builder := event
	mut shared_event := []arc.Arc[WatchDiagnosticEvent]{}
	mut index := 0
	for index < cell.recordings.len {
		if mut recording := cell.recordings[index].upgrade() {
			append_event(&recording, mut builder, mut shared_event)
			recording.drop()
			index++
		} else {
			cell.recordings[index].drop()
			cell.recordings.delete(index)
		}
	}
	for mut shared in shared_event { shared.drop() }
	shared_event.clear()
	drop_owned(builder)
}

fn append_event(recording &arc.Arc[RecordingStorage], mut builder EventBuilder, mut shared_event []arc.Arc[WatchDiagnosticEvent]) {
	mut cell := unsafe { recording.get().cell }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	if shared_event.len == 0 { shared_event << arc.new(builder.build()) }
	mut event := shared_event[0].clone()
	defer { event.drop() }
	if cell.events.len == event_capacity {
		cell.events[cell.head].drop()
		cell.events[cell.head] = event.clone()
		cell.head = (cell.head + 1) % event_capacity
		cell.dropped_events++
	} else { cell.events << event.clone() }
}

fn register(recorder &DiagnosticRecorder, state &arc.Arc[RecordingStorage]) {
	mut cell := unsafe { recorder.cell }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	mut index := 0
	for index < cell.recordings.len {
		if mut live := cell.recordings[index].upgrade() {
			live.drop()
			index++
		} else {
			cell.recordings[index].drop()
			cell.recordings.delete(index)
		}
	}
	cell.recordings << state.downgrade()
}
