// SPDX-License-Identifier: Apache-2.0
module gpuientitymap

import os
import sync.arc

pub struct TraceSymbol implements IClone {
pub:
	name ?string
	path ?string
}

pub struct TraceFrame implements IClone {
pub:
	symbols []TraceSymbol
	label   string
}

pub struct Backtrace implements IClone {
pub:
	frames []TraceFrame
}

pub struct Runtime {
pub:
	panicking          fn () bool = not_panicking
	capture_backtraces bool
	capture            fn () Backtrace                          = missing_capture
	resolve            fn (&Backtrace) Backtrace                = missing_resolve
	format_context     fn (bool) string                         = empty_context
	format_frame       fn (&TraceFrame, bool, &[]string) string = missing_format_frame
	format_finish      fn () string  = empty_finish
	current_dir        fn () ?string = current_directory
}

fn missing_capture() Backtrace { panic('backtrace capture adapter is not installed') }

fn missing_resolve(_ &Backtrace) Backtrace {
	panic('backtrace symbol resolution adapter is not installed')
}

fn missing_format_frame(_ &TraceFrame, _ bool, _ &[]string) string {
	panic('backtrace frame formatter adapter is not installed')
}

fn empty_context(_ bool) string { return '' }

fn empty_finish() string { return '' }

fn current_directory() ?string {
	value := os.getwd()
	if value.len == 0 { return none }
	return value
}

struct BacktraceSetting {
mut:
	initialized bool
	enabled     bool
}

struct SharedBacktraceSetting {
mut:
	state shared BacktraceSetting
}

const backtrace_setting = arc.new(SharedBacktraceSetting{})

fn default_runtime() Runtime {
	state := backtrace_setting.get()
	mut enabled := false
	lock state.state {
		if !state.state.initialized {
			state.state.enabled = os.getenv('LEAK_BACKTRACE').len > 0
			state.state.initialized = true
		}
		enabled = state.state.enabled
	}
	return Runtime{ capture_backtraces: enabled }
}

pub struct LeakDetectorSnapshot implements IClone {
pub:
	entity_ids IdSet
}

struct HandleTrace implements IClone {
	id    HandleId
	trace ?Backtrace
}

struct EntityLeakData implements IClone {
	id        EntityId
	type_name string
mut:
	handles []HandleTrace
}

pub struct LeakDetector {
	enabled bool
	runtime Runtime
mut:
	next_handle_id u64
	entity_handles []EntityLeakData
}

pub fn new_leak_detector(enabled bool, runtime Runtime) LeakDetector {
	return LeakDetector{ enabled: enabled, runtime: runtime }
}

/// Controls whether backtraces are captured when entity handles are created.
///
/// Set the `LEAK_BACKTRACE` environment variable to any non-empty value to enable
/// backtrace capture. This helps identify where leaked handles were allocated.
/// Unique identifier for a specific entity handle instance.
///
/// This is distinct from `EntityId` - while multiple handles can point to the same
/// entity (same `EntityId`), each handle has its own unique `HandleId`.
/// Tracks entity handle allocations to detect leaks.
///
/// The leak detector is enabled in tests and when the `leak-detection` feature is active.
/// It tracks every `Entity<T>` and `AnyEntity` handle that is created and released,
/// allowing you to verify that all handles to an entity have been properly dropped.
///
/// # How do leaks happen?
///
/// Entities are reference-counted structures that can own other entities
/// allowing to form cycles. If such a strong-reference counted cycle is
/// created, all participating strong entities in this cycle will effectively
/// leak as they cannot be released anymore.
///
/// Cycles can also happen if an entity owns a task or subscription that it
/// itself owns a strong reference to the entity again.
///
/// # Usage
///
/// You can use `WeakEntity::assert_released` or `AnyWeakEntity::assert_released`
/// to verify that an entity has been fully released:
///
/// ```ignore
/// let entity = cx.new(|_| MyEntity::new());
/// let weak = entity.downgrade();
/// drop(entity);
///
/// // This will panic if any handles to the entity are still alive
/// weak.assert_released();
/// ```
///
/// # Debugging Leaks
///
/// When a leak is detected, the detector will panic with information about the leaked
/// handles. To see where the leaked handles were allocated, set the `LEAK_BACKTRACE`
/// environment variable:
///
/// ```bash
/// LEAK_BACKTRACE=1 cargo test my_test
/// ```
///
/// This will capture and display backtraces for each leaked handle, helping you
/// identify where leaked handles were created.
///
/// # How It Works
///
/// - When an entity handle is created (via `Entity::new`, `Entity::clone`, or
///   `WeakEntity::upgrade`), `handle_created` is called to register the handle.
/// - When a handle is dropped, `handle_released` removes it from tracking.
/// - `assert_released` verifies that no handles remain for a given entity.
/// A snapshot of the set of alive entities at a point in time.
///
/// Created by [`LeakDetector::snapshot`]. Can later be passed to
/// [`LeakDetector::assert_no_new_leaks`] to verify that no new entity
/// handles remain between the snapshot and the current state.
/// Records that a new handle has been created for the given entity.
///
/// Returns a unique `HandleId` that must be passed to `handle_released` when
/// the handle is dropped. If `LEAK_BACKTRACE` is set, captures a backtrace
/// at the allocation site.
pub fn (mut detector LeakDetector) handle_created(entity_id EntityId, type_name ?string) HandleId {
	if !detector.enabled { return HandleId{} }
	id := HandleId{ value: detector.next_handle_id }
	detector.next_handle_id++
	mut index := -1
	for i in 0 .. detector.entity_handles.len {
		if detector.entity_handles[i].id == entity_id {
			index = i
			break
		}
	}
	if index < 0 {
		name := type_name or { '<unknown>' }
		detector.entity_handles << EntityLeakData{ id: entity_id, type_name: name }
		index = detector.entity_handles.len - 1
	}
	trace := if detector.runtime.capture_backtraces {
		?Backtrace(detector.runtime.capture())
	} else {
		none
	}
	detector.entity_handles[index].handles << HandleTrace{ id: id, trace: trace }
	return id
}

/// Records that a handle has been released (dropped).
///
/// This removes the handle from tracking. The `handle_id` should be the same
/// one returned by `handle_created` when the handle was allocated.
pub fn (mut detector LeakDetector) handle_released(entity_id EntityId, handle_id HandleId) {
	if !detector.enabled { return }
	for i in 0 .. detector.entity_handles.len {
		if detector.entity_handles[i].id != entity_id { continue }
		for j in 0 .. detector.entity_handles[i].handles.len {
			if detector.entity_handles[i].handles[j].id == handle_id {
				detector.entity_handles[i].handles.delete(j)
				break
			}
		}
		if detector.entity_handles[i].handles.len == 0 { detector.entity_handles.delete(i) }
		return
	}
}

fn (mut detector LeakDetector) take_release_error(entity_id EntityId) ?string {
	if !detector.enabled { return none }
	for i in 0 .. detector.entity_handles.len {
		if detector.entity_handles[i].id != entity_id { continue }
		data := detector.entity_handles[i].clone()
		detector.entity_handles.delete(i)
		mut out := ''
		for handle in data.handles {
			if trace := handle.trace {
				resolved := detector.runtime.resolve(&trace)
				out += 'Leaked handle:\n${format_backtrace(&resolved, false, &detector.runtime)}\n'
			} else {
				out += 'Leaked handle: (export LEAK_BACKTRACE to find allocation site)\n'
			}
		}
		return 'Handles for ${data.type_name} leaked:\n${out}'
	}
	return none
}

/// Asserts that all handles to the given entity have been released.
///
/// # Panics
///
/// Panics if any handles to the entity are still alive. The panic message
/// includes backtraces for each leaked handle if `LEAK_BACKTRACE` is set,
/// otherwise it suggests setting the environment variable to get more info.
pub fn (mut detector LeakDetector) assert_released(entity_id EntityId) {
	if message := detector.take_release_error(entity_id) { panic(message) }
}

/// Captures a snapshot of all entity IDs that currently have alive handles.
///
/// The returned [`LeakDetectorSnapshot`] can later be passed to
/// [`assert_no_new_leaks`](Self::assert_no_new_leaks) to verify that no
/// entities created after the snapshot are still alive.
pub fn (detector &LeakDetector) snapshot() LeakDetectorSnapshot {
	mut ids := IdSet{}
	for data in detector.entity_handles { ids.insert(data.id) }
	return LeakDetectorSnapshot{ entity_ids: ids }
}

fn (detector &LeakDetector) describe_data(data &EntityLeakData) string {
	mut out := ''
	for handle in data.handles {
		if trace := handle.trace {
			resolved := detector.runtime.resolve(&trace)
			out += 'Leaked handle for entity ${data.type_name} (${data.id.value}):\n${format_backtrace(&resolved, false, &detector.runtime)}\n'
		} else {
			out += 'Leaked handle for entity ${data.type_name} (${data.id.value}): (export LEAK_BACKTRACE to find allocation site)\n'
		}
	}
	return out
}

pub fn (detector &LeakDetector) new_leaks_error(snapshot &LeakDetectorSnapshot) ?string {
	mut out := ''
	for data in detector.entity_handles {
		if !snapshot.entity_ids.contains(data.id) { out += detector.describe_data(&data) }
	}
	if out.len == 0 { return none }
	return 'New entity leaks detected since snapshot:\n${out}'
}

/// Asserts that no entities created after `snapshot` still have alive handles.
///
/// Entities that were already tracked at the time of the snapshot are ignored,
/// even if they still have handles. Only *new* entities (those whose
/// `EntityId` was not present in the snapshot) are considered leaks.
///
/// # Panics
///
/// Panics if any new entity handles exist. The panic message lists every
/// leaked entity with its type name, and includes allocation-site backtraces
/// when `LEAK_BACKTRACE` is set.
pub fn (detector &LeakDetector) assert_no_new_leaks(snapshot &LeakDetectorSnapshot) {
	if message := detector.new_leaks_error(snapshot) { panic(message) }
}

fn (detector &LeakDetector) check_drop() {
	if detector.entity_handles.len == 0 || detector.runtime.panicking() { return }
	mut out := ''
	for data in detector.entity_handles { out += detector.describe_data(&data) }
	panic('Exited with leaked handles:\n${out}')
}

fn (mut detector LeakDetector) clear() { detector.entity_handles = []EntityLeakData{} }

// When printing paths we try to strip the cwd if it exists, otherwise
// we just print the path as-is. Note that we also only do this for the
// short format, because if it's full we presumably want to print
// everything.
pub fn format_backtrace(trace &Backtrace, alternate bool, runtime &Runtime) string {
	mut out := runtime.format_context(alternate)
	cwd := runtime.current_dir()
	mut strip := true
	for index in 0 .. trace.frames.len {
		frame := &trace.frames[index]
		if frame.symbols.len > 0 {
			if name := first_symbol_name(frame) {
				match name {
					'test::run_test_in_process',
					'scheduler::executor::spawn_local_with_source_location::impl$1::poll<core::pin::Pin<alloc::boxed::Box<dyn$<core::future::future::Future<assoc$<Output,enum2$<core::result::Result<workspace::OpenResult,anyhow::Error> > > > >,alloc::alloc::Global> > >' {
						strip = true
					}
					'gpui::app::entity_map::LeakDetector::handle_created' {
						strip = false
						continue
					}
					'zed::main' {
						strip = true
						out += formatted_frame(frame, alternate, cwd, runtime)
					}
					else {}
				}
			}
		}
		if strip { continue }
		out += formatted_frame(frame, alternate, cwd, runtime)
	}
	out += runtime.format_finish()
	return out
}

fn first_symbol_name(frame &TraceFrame) ?string {
	if name := frame.symbols[0].name { return name.clone() }
	return none
}

fn symbol_path(symbol &TraceSymbol) string {
	if path := symbol.path { return path.clone() }
	return ''
}

fn formatted_frame(frame &TraceFrame, full bool, cwd ?string, runtime &Runtime) string {
	mut paths := []string{}
	for index in 0 .. frame.symbols.len {
		mut path := symbol_path(&frame.symbols[index])
		if !full {
			if directory := cwd {
				prefix := directory.trim_string_right('/') + '/'
				if path == directory {
					path = ''
				} else if path.starts_with(prefix) {
					path = path[prefix.len..]
				}
			}
		}
		paths << path
	}
	return runtime.format_frame(frame, full, &paths)
}
