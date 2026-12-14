// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync.arc

pub enum CompletionKind {
	register_url
	open_panel
	save_panel
}

pub struct NativeCompletion implements IClone {
pub:
	modal_ok          bool
	error_description []string
}

struct CompletionCell implements Owned {
	kind   CompletionKind
	host   Host
	panels []arc.Arc[macosplatform.Resource]
mut:
	mutex   NativeMutex
	senders []Sender
}

struct CompletionGuard['a] implements Owned, Drop {
mut:
	cell   &'a CompletionCell
	locked bool = true
}

fn (cell &'a CompletionCell) borrow_mut['a]() CompletionGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return CompletionGuard{ cell: inner }
}

@[markused]
fn (mut guard CompletionGuard) drop() {
	if guard.locked {
		guard.cell.mutex.value.unlock()
		guard.locked = false
	}
}

// Each clone owns the actual callback block, including its captured panel and
// once-only oneshot sender. The native adapter retains this owner for the block.
pub struct CompletionHandler implements IClone, Drop {
mut:
	cell     arc.Arc[macosplatform.CompletionCell]
	released bool
}

fn (handler &CompletionHandler) clone() CompletionHandler {
	return CompletionHandler{ cell: handler.cell.clone() }
}

@[markused]
fn (mut handler CompletionHandler) drop() {
	if !handler.released {
		handler.released = true
		handler.cell.drop()
	}
}

fn new_handler(kind CompletionKind, host Host, panels []arc.Arc[macosplatform.Resource], sender Sender) CompletionHandler {
	cell := arc.new(CompletionCell{ kind: kind, host: host, panels: panels, senders: [sender] })
	mut inner := unsafe { cell.get() }
	inner.mutex.value.init()
	inner.mutex.initialized = true
	return CompletionHandler{ cell: cell }
}

pub fn (handler &CompletionHandler) complete(completion &NativeCompletion) {
	mut guard := handler.cell.get().borrow_mut()
	if guard.cell.senders.len == 0 {
		drop_owned(guard)
		return
	}
	sender := take_sender(mut guard.cell.senders)
	drop_owned(guard)
	result := completion_result(handler.cell.get(), completion)
	sender.send(result)
	drop_owned(sender)
}

fn completion_result(cell &CompletionCell, completion &NativeCompletion) TaskResult {
	if cell.kind == .register_url {
		if completion.error_description.len > 0 {
			return failure('Failed to register: ${completion.error_description[0]}')
		}
		return TaskResult{ done: true }
	}
	if !completion.modal_ok { return TaskResult{ done: true } }
	op := if cell.kind == .open_panel { NativeOp.panel_urls } else { NativeOp.panel_url }
	reply := cell.host.native(NativeCall{ op: op, objects: [cell.panels[0].clone()] })
	defer { drop_owned(reply) }
	mut paths := []string{}
	if cell.kind == .open_panel {
		for i := 0; i < reply.get().urls.len; i++ {
			url := &reply.get().urls[i]
			if url.is_file && url.file_path.len > 0 { paths << url.file_path[0].clone() }
		}
		return TaskResult{ done: true, paths_present: true, paths: paths }
	}
	if reply.get().urls.len == 0 || !reply.get().urls[0].is_file || reply.get().urls[0].file_path.len == 0 {
		return TaskResult{ done: true }
	}
	path := &reply.get().urls[0].file_path[0]
	return TaskResult{ done: true, paths_present: true, paths: [repair_sequoia_extension(path, os_version(&cell.host))] }
}

pub fn register_url_scheme(owner &Platform, scheme &string) Task {
	// API only available post Monterey.
	// https://developer.apple.com/documentation/appkit/nsworkspace/3753004-setdefaultapplicationaturl
	if !os_version(&owner.get().host).at_least(12, 0, 0) {
		return failed_task('macOS 12.0 or later is required to register URL schemes')
	}
	bundle := owner.get().host.native(NativeCall{ op: .bundle_identifier })
	defer { drop_owned(bundle) }
	if bundle.get().texts.len == 0 {
		return failed_task('Can only register URL scheme in bundled apps')
	}
	apps := owner.get().host.optional_object(NativeCall{ op: .application_for_bundle, texts: [bundle.get().texts[0].clone()] })
	defer { drop_owned(apps) }
	if apps.len == 0 { return failed_task('Cannot register URL scheme until app is installed') }
	signal := new_signal()
	handler := new_handler(.register_url, owner.get().host, []arc.Arc[macosplatform.Resource]{}, Sender{ signal: signal.clone() })
	owner.get().host.perform(NativeCall{ op: .register_url_scheme, objects: [apps[0].clone()], texts: [scheme.clone()], handlers: [handler] })
	return schedule(owner.downgrade(), JobData{ kind: .await_receiver, receivers: [Receiver{ signal: signal }] }, &owner.get().host, .background, []Sender{})
}

pub fn prompt_for_paths(owner &Platform, options PathPromptOptions) Receiver {
	signal := new_signal()
	owner.get().host.detach(schedule(owner.downgrade(), JobData{ kind: .open_panel, options: options }, &owner.get().host, .foreground, [Sender{ signal: signal.clone() }]))
	return Receiver{ signal: signal }
}

pub fn prompt_for_new_path(owner &Platform, directory &string, suggested_name ?&string) Receiver {
	// The directory NSURL and suggested NSString are created before spawning.
	urls := owner.get().host.optional_object(NativeCall{ op: .directory_url, texts: [directory.clone()] })
	mut names := []string{}
	if name := suggested_name { names << name.clone() }
	signal := new_signal()
	owner.get().host.detach(schedule(owner.downgrade(), JobData{ kind: .save_panel, objects: urls, texts: names }, &owner.get().host, .foreground, [Sender{ signal: signal.clone() }]))
	return Receiver{ signal: signal }
}

fn begin_panel(mut job Job) {
	data := job.data.get()
	open := data.kind == .open_panel
	op := if open { NativeOp.open_panel } else { NativeOp.save_panel }
	// AppKit can return nil despite the generated nonnull annotation. Both
	// factories run on the foreground executor, and nil completes the channel.
	panels := job.host.optional_object(NativeCall{ op: op })
	defer { drop_owned(panels) }
	if panels.len == 0 {
		sender := take_sender(mut job.senders)
		sender.send(failure(if open {
			'macOS could not create the open dialog'
		} else {
			'macOS could not create the save dialog'
		}))
		drop_owned(sender)
		return
	}
	panel := &panels[0]
	if open {
		job.host.perform(NativeCall{ op: .panel_can_choose_directories, objects: [panel.clone()], flag: data.options.directories })
		job.host.perform(NativeCall{ op: .panel_can_choose_files, objects: [panel.clone()], flag: data.options.files })
		job.host.perform(NativeCall{ op: .panel_multiple, objects: [panel.clone()], flag: data.options.multiple })
		job.host.perform(NativeCall{ op: .panel_create_directories, objects: [panel.clone()], flag: true })
		job.host.perform(NativeCall{ op: .panel_resolves_aliases, objects: [panel.clone()], flag: false })
	} else {
		mut objects := [panel.clone()]
		for i := 0; i < data.objects.len; i++ { objects << data.objects[i].clone() }
		job.host.perform(NativeCall{ op: .panel_directory, objects: objects })
		if data.texts.len > 0 {
			job.host.perform(NativeCall{ op: .panel_name, objects: [panel.clone()], texts: [data.texts[0].clone()] })
		}
	}
	kind := if open { CompletionKind.open_panel } else { CompletionKind.save_panel }
	handler := new_handler(kind, job.host, [panel.clone()], take_sender(mut job.senders))
	if open && data.options.prompt.len > 0 {
		job.host.perform(NativeCall{ op: .panel_prompt, objects: [panel.clone()], texts: [data.options.prompt[0].clone()] })
	}
	job.host.perform(NativeCall{ op: .panel_begin, objects: [panel.clone()], handlers: [handler] })
}

pub fn can_select_mixed_files_and_dirs() bool { return true }

pub fn repair_sequoia_extension(path &string, version Version) string {
	// https://github.com/zed-industries/zed/issues/16969
	// Sequoia sometimes changes a.sql to a.sql.s or a.txtx to a.txtx.txt.
	// Gate the workaround by OS version so an intentional a.sql.s remains
	// possible on older versions. Paths retain arbitrary Unix filename bytes.
	span := filename_span(path) or { return path.clone() }
	name := (*path)[span.start..span.end]
	chunks := name.split('.')
	defer { drop_owned(chunks) }
	if chunks.len == 3 && chunks[1].starts_with(chunks[2]) && version.at_least(15, 0, 0) {
		// PathBuf::set_extension removes trailing separators while replacing the
		// final filename extension; preserve the same component behavior.
		return (*path)[..span.end - chunks[2].len - 1].clone()
	}
	return path.clone()
}
