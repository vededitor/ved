module windowsevents

fn (window &Window) get_ime_context(handle u64) ![]ImeContext {
	reply := window.call(NativeCall{ op: .ime_get_context, target: handle })!
	if reply.count == 0 { return []ImeContext{} }
	return [ImeContext{ hwnd: handle, himc: reply.count, backend: window.owner.get().backend.clone() }]
}

fn (context &'a ImeContext) deref['a]() &'a u64 { return &context.himc }

@[markused]
fn (mut context ImeContext) drop() {
	if context.released { return }
	context.released = true
	_ := native_call(&context.backend, NativeCall{ op: .ime_release_context, target: context.hwnd, other: context.himc }) or {
		message := err.msg()
		context.backend.get().log(&context.backend.get().resource, .error, &message)
		NativeReply{}
	}
	context.backend.drop()
}

fn (window &Window) retrieve_caret_position() !OptionalPoint {
	return window.with_input_handler_and_scale_factor()
}

fn (window &Window) handle_ime_position(handle u64) !Handled {
	caret := window.retrieve_caret_position()!
	if position := caret.value { window.update_ime_position(handle, position)! }
	return done(0)
}

pub fn (window &Window) update_ime_position(handle u64, position DevicePoint) ! {
	contexts := window.get_ime_context(handle)!
	defer { drop_owned(contexts) }
	if contexts.len == 0 { return }
	window.log_call(NativeCall{ op: .ime_composition_window, target: *contexts[0].deref(), point: position, flags: cfs_point })
	window.log_call(NativeCall{ op: .ime_candidate_window, target: *contexts[0].deref(), point: position, flags: cfs_candidatepos })
}

fn (window &Window) update_ime_enabled(handle u64) ! {
	reply := window.with_input_handler(InputRequest{ kind: .query_accepts_text_input })!
	enabled := reply.present && reply.accepted
	{
		mut guard := window.owner.get().borrow_mut()
		if guard.data.value.ime_enabled == enabled {
			drop_owned(guard)
			return
		}
		guard.data.value.ime_enabled = enabled
		drop_owned(guard)
	}
	if enabled {
		window.log_call(NativeCall{ op: .ime_associate_context, target: handle, flags: iace_default })
	} else {
		if window.call(NativeCall{ op: .get_focus })!.count == handle {
			window.complete_focused_ime(handle)!
		}
		window.log_call(NativeCall{ op: .ime_associate_context, target: handle })
	}
}

fn (window &Window) complete_focused_ime(handle u64) ! {
	contexts := window.get_ime_context(handle)!
	defer { drop_owned(contexts) }
	if contexts.len == 0 { return }
	window.log_call(NativeCall{ op: .ime_notify, target: *contexts[0].deref(), flags: ni_compositionstr, index: cps_complete })
}

fn (window &Window) handle_ime_composition(handle u64, lparam i64) !Handled {
	contexts := window.get_ime_context(handle)!
	defer { drop_owned(contexts) }
	if contexts.len == 0 { return unhandled() }
	return window.handle_ime_composition_inner(*contexts[0].deref(), lparam)
}

fn (window &Window) handle_ime_composition_inner(context u64, lparam i64) !Handled {
	flags := u32(lparam)
	if flags == 0 {
		result := window.with_input_handler(InputRequest{ kind: .replace_text })!
		return if result.present { done(0) } else { unhandled() }
	}
	if flags & gcs_resultstr != 0 {
		composition := window.parse_ime_composition_string(context, gcs_resultstr)!
		if !composition.present { return unhandled() }
		text := decode_utf16(&composition.wide, true) or { '' }
		reply := window.with_input_handler(InputRequest{ kind: .replace_text, text: text })!
		if !reply.present { return unhandled() }
	}
	if flags & gcs_compstr != 0 {
		composition := window.parse_ime_composition_string(context, gcs_compstr)!
		if !composition.present { return unhandled() }
		mut caret := ?TextRange(none)
		if composition.wide.len > 0 && flags & gcs_cursorpos != 0 {
			cursor := window.retrieve_composition_cursor_position(context)!
			pos := if window.should_use_ime_cursor_position(context, cursor)! {
				cursor
			} else {
				u64(composition.wide.len)
			}
			caret = TextRange{ start: pos, end: pos }
		}
		text := decode_utf16(&composition.wide, true) or { '' }
		reply := window.with_input_handler(InputRequest{ kind: .replace_and_mark_text, text: text, selected_range: caret })!
		if !reply.present { return unhandled() }
	}
	return if flags & (gcs_resultstr | gcs_compstr) != 0 { done(0) } else { unhandled() }
}

fn (window &Window) parse_ime_composition_string(context u64, kind u32) !WideString {
	length := window.call(NativeCall{ op: .ime_composition_query, target: context, index: kind })!.integer
	if length < 0 { return WideString{} }
	if length > max_int - 2 {
		return error('IME composition string length exceeds addressable storage')
	}
	reply := window.call(NativeCall{ op: .ime_composition_query, target: context, index: kind, count: u64(length), boolean: true, bytes: []u8{len: int(length) + 2} })!
	if reply.bytes.len < length {
		return error('IME composition dependency returned a short byte buffer')
	}
	mut wide := []u16{cap: int(length) / 2}
	for index := 0; index + 1 < int(length); index += 2 {
		wide << u16(reply.bytes[index]) | (u16(reply.bytes[index + 1]) << 8)
	}
	return WideString{ present: true, wide: wide }
}

fn (window &Window) retrieve_composition_cursor_position(context u64) !u64 {
	return u64(window.call(NativeCall{ op: .ime_composition_query, target: context, index: gcs_cursorpos })!.integer)
}

fn (window &Window) should_use_ime_cursor_position(context u64, cursor u64) !bool {
	length := window.call(NativeCall{ op: .ime_composition_query, target: context, index: gcs_compattr })!.integer
	if length == 0 { return false }
	if length < 0 || length > max_int {
		return error('IME composition attribute length exceeds addressable storage')
	}
	reply := window.call(NativeCall{ op: .ime_composition_query, target: context, index: gcs_compattr, count: u64(length), boolean: true, bytes: []u8{len: int(length)} })!
	if reply.integer <= 0 { return false }
	if reply.bytes.len < length {
		return error('IME composition dependency returned a short attribute buffer')
	}
	at_input := cursor < u64(length) && reply.bytes[int(cursor)] == attr_input
	before_input := cursor > 0 && cursor - 1 < u64(length) && reply.bytes[int(cursor - 1)] == attr_input
	return at_input || before_input
}
