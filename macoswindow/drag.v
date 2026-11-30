// SPDX-License-Identifier: Apache-2.0
module macoswindow

import encoding.utf8

fn extension_for_path(path &ExternalPath) []string {
	text := path.bytes.bytestr()
	components := text.split('/')
	mut end := components.len
	for end > 0 && (components[end - 1] == '' || components[end - 1] == '.') { end-- }
	if end == 0 { return []string{} }
	name := components[end - 1]
	index := name.last_index('.') or { return []string{} }
	if index == 0 || name == '..' { return []string{} }
	extension := name[index + 1..]
	if !utf8.validate_str(extension) { return []string{} }
	return [extension]
}

pub fn drag_image_provider(runtime &Runtime, provider &DragImageProvider) !NativeHandle {
	component := required_object(runtime, NativeCall{ name: 'NSDraggingImageComponent.draggingImageComponentWithKey:', strings: ['NSDraggingImageComponentIconKey'] })!
	mut content_types := []NativeHandle{}
	if provider.directory {
		content_types = native_objects(runtime, 0, 'UTTypeFolder.retain')!
	} else if provider.extension.len > 0 {
		reply := host_call(runtime, NativeCall{ name: 'UTType.typeWithFilenameExtension:', strings: provider.extension.clone() })!
		content_types = reply.objects.clone()
	}
	if content_types.len == 0 { content_types = native_objects(runtime, 0, 'UTTypeData.retain')! }
	icon := required_object(runtime, NativeCall{ name: 'NSWorkspace.iconForContentType:', objects: content_types })!
	host_call(runtime, NativeCall{ target: component.id, name: 'setContents:', objects: [icon] })!
	host_call(runtime, NativeCall{ target: component.id, name: 'setFrame:', rect: Rect{ size: Size{ width: 32, height: 32 } } })!
	return required_object(runtime, NativeCall{ name: 'NSArray.from_slice.autorelease_return', objects: [component] })
}

pub fn start_external_drag(window &WindowRef, paths &[]ExternalPath) !bool {
	if paths.len == 0 {
		log_window(window, 'warning', 'start_external_drag declined: no paths')
		return false
	}
	core := window.core.get()
	mut events := []NativeHandle{}
	rlock core.state {
		events = core.state.last_left_mouse_down_event.clone()
	}
	if events.len == 0 {
		log_window(window, 'warning', 'start_external_drag declined: no retained left mouse down event')
		return false
	}
	dragging_items := required_object(&core.runtime, NativeCall{ name: 'NSMutableArray.array' })!
	location := invoke(window, NativeCall{ target: events[0].id, name: 'locationInWindow' })!
	frame := Rect{ origin: Point{ x: location.point.x - 16, y: location.point.y - 16 }, size: Size{ width: 32, height: 32 } }
	for path in paths {
		if u8(0) in path.bytes {
			log_window(window, 'warning', 'start_external_drag skipped path containing an interior nul byte')
			continue
		}
		url := required_object(&core.runtime, NativeCall{ name: 'NSURL.fileURLWithFileSystemRepresentation:isDirectory:relativeToURL:', bytes: path.bytes.clone(), booleans: [path.is_directory] })!
		item := required_object(&core.runtime, NativeCall{ name: 'NSDraggingItem.alloc_initWithPasteboardWriter:', objects: [url] })!
		provider := DragImageProvider{ directory: path.is_directory, extension: extension_for_path(path) }
		invoke(window, NativeCall{ target: item.id, name: 'setDraggingFrame:', rect: frame })!
		invoke(window, NativeCall{ target: item.id, name: 'setImageComponentsProvider:', drag_images: [provider] })!
		invoke(window, NativeCall{ target: dragging_items.id, name: 'addObject:', objects: [item] })!
	}
	count := native_integer(&core.runtime, dragging_items.id, 'count')!
	if count == 0 {
		log_window(window, 'warning', 'start_external_drag declined: no dragging items')
		return false
	}
	mut targets := [dragging_items, events[0].clone()]
	targets << native_window_owners(window)
	session := invoke(window, NativeCall{ target: view_id(window), name: 'beginDraggingSessionWithItems:event:source:', objects: targets })!
	started := session.objects.len > 0
	if started {
		lock core.state {
			core.state.synthetic_drag_counter++
		}
	}
	log_window(window, 'debug', 'start_external_drag completed: started=${started}, item_count=${count}')
	return started
}

pub fn is_drag_from_this_window(window &WindowRef, info &NativeHandle) !bool {
	source := invoke(window, NativeCall{ target: info.id, name: 'draggingSource' })!
	return source.objects.len > 0 && source.objects[0].id == window_id(window)
}

pub fn drag_event_position(window &WindowRef, info &NativeHandle) !Point {
	location := invoke(window, NativeCall{ target: info.id, name: 'draggingLocation' })!
	size := content_size(window)!
	return convert_mouse_position(location.point, size.height)
}

pub fn external_paths_from_event(window &WindowRef, info &NativeHandle) ![][]string {
	return external_paths_from_boards(window,
		native_objects(&window.core.get().runtime, info.id, 'draggingPasteboard')!)
}

fn external_paths_from_boards(window &WindowRef, boards []NativeHandle) ![][]string {
	defer { drop_owned(boards) }
	if boards.len == 0 { return [][]string{} }
	filenames := invoke(window, NativeCall{ target: boards[0].id, name: 'propertyListForType:', strings: ['NSFilenamesPboardType'] })!
	if !filenames.present { return [][]string{} }
	return [filenames.strings.clone()]
}

pub fn send_file_drop_event(window &WindowRef, event InputEvent) !bool {
	replies := call_callback(window, CallbackEvent{ kind: .input, input: event.clone() }, true)!
	if replies.len == 0 { return false }
	core := window.core.get()
	lock core.state {
		if event.file_drop == .entered { core.state.external_files_dragged = true }
		if event.file_drop in [.exited, .ended] { core.state.external_files_dragged = false }
	}
	return true
}

pub fn dragging_entered(window &WindowRef, info &NativeHandle) !DragOperation {
	from_self := is_drag_from_this_window(window, info)!
	position := drag_event_position(window, info)!
	paths := external_paths_from_event(window, info)!
	if paths.len > 0 && send_file_drop_event(window, InputEvent{ kind: .file_drop, file_drop: .entered, position: position, paths: paths[0].clone() })! {
		return if from_self { DragOperation.move } else { DragOperation.copy }
	}
	return DragOperation.zero()
}

pub fn dragging_updated(window &WindowRef, info &NativeHandle) !DragOperation {
	from_self := is_drag_from_this_window(window, info)!
	position := drag_event_position(window, info)!
	if send_file_drop_event(window, InputEvent{ kind: .file_drop, file_drop: .pending, position: position })! {
		return if from_self { DragOperation.move } else { DragOperation.copy }
	}
	return DragOperation.zero()
}

pub fn dragging_exited(window &WindowRef) ! {
	send_file_drop_event(window, InputEvent{ kind: .file_drop, file_drop: .exited })!
}

pub fn perform_drag_operation(window &WindowRef, info &NativeHandle) !bool {
	position := drag_event_position(window, info)!
	return send_file_drop_event(window, InputEvent{ kind: .file_drop, file_drop: .submit, position: position })
}

pub fn conclude_drag_operation(window &WindowRef) ! {
	send_file_drop_event(window, InputEvent{ kind: .file_drop, file_drop: .exited })!
}

pub fn dragging_session_source_operation_mask(runtime &Runtime, context DragContext) DragOperation {
	operation := if context == .outside_application {
		DragOperation.copy
	} else {
		DragOperation.copy | .move
	}
	log_runtime(runtime, 'debug', 'dragging_session_source_operation_mask: context=${context}, operation=${operation}')
	return operation
}

pub fn dragging_session_ended(window &WindowRef, operation DragOperation) ! {
	log_window(window, 'debug', 'dragging_session_ended operation=${operation}')
	core := window.core.get()
	lock core.state {
		core.state.synthetic_drag_counter++
		core.state.last_left_mouse_down_event.clear()
	}
	send_file_drop_event(window, InputEvent{ kind: .file_drop, file_drop: .ended })!
}
