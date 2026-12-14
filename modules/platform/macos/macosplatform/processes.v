// SPDX-License-Identifier: Apache-2.0
module macosplatform

import encoding.utf8
import sync.arc

pub const restart_script = r'
            while kill -0 $0 2> /dev/null; do
                sleep 0.1
            done
            app_path="$1"
            shift
            if (($# > 0)); then
                open "$app_path" --args "$@"
            else
                open "$app_path"
            fi
        '

pub fn restart(owner &Platform, binary_path ?string, arguments []string) {
	pid := owner.get().host.number(NativeCall{ op: .process_id }).str()
	path := restart_path(owner, binary_path)
	mut command := ['/bin/bash', '-c', restart_script, pid, path]
	for i := 0; i < arguments.len; i++ { command << arguments[i].clone() }
	drop_owned(arguments)
	// The native command adapter uses process_group(0), so the waiting shell
	// survives the parent process exiting. It receives every argument separately.
	reply := owner.get().host.native_result(NativeCall{ op: .spawn_process, texts: command, number: 0 }) or {
		owner.get().host.log_message('failed to spawn restart script: ${err.msg()}')
		return
	}
	drop_owned(reply)
	quit(owner)
}

fn restart_path(owner &Platform, binary_path ?string) string {
	if path := binary_path { return path }
	path := app_path(owner) or { return owner.get().host.text(NativeCall{ op: .current_exe }) }
	// An unbundled bundlePath is the containing directory; in that case use
	// the executable itself. Only a UTF-8 extension exactly equal to app counts.
	if path_has_app_extension(&path) { return path }
	drop_owned(path)
	return owner.get().host.text(NativeCall{ op: .current_exe })
}

pub fn path_has_app_extension(path &string) bool {
	span := filename_span(path) or { return false }
	name := (*path)[span.start..span.end]
	index := name.last_index('.') or { return false }
	if index == 0 { return false }
	extension := name[index + 1..]
	return utf8.validate_str(extension) && extension == 'app'
}

struct FilenameSpan implements Copy {
	start int
	end   int
}

fn filename_span(path &string) ?FilenameSpan {
	mut end := path.len
	for {
		for end > 0 && (*path)[end - 1] == `/` { end-- }
		if end == 0 { return none }
		mut start := end
		for start > 0 && (*path)[start - 1] != `/` { start-- }
		name := (*path)[start..end]
		if name == '.' {
			end = start
			continue
		}
		if name == '..' { return none }
		return FilenameSpan{ start: start, end: end }
	}
	return none
}

// CStr::to_string_lossy replaces each invalid UTF-8 subsequence, including
// truncated subsequences, once. The bytes in actual filesystem paths are kept.
fn lossy_utf8(input &string) string {
	mut output := []u8{cap: input.len}
	mut i := 0
	for i < input.len && (*input)[i] != 0 {
		first := (*input)[i]
		if first < 0x80 {
			output << first
			i++
			continue
		}
		need := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		mut valid := need > 0
		mut consumed := 1
		for j := 1; valid && j < need; j++ {
			if i + j >= input.len {
				valid = false
				break
			}
			byte := (*input)[i + j]
			if byte < 0x80 || byte > 0xbf || (j == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte >= 0xa0) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f))) {
				valid = false
				break
			}
			consumed++
		}
		if valid {
			for j := 0; j < need; j++ { output << (*input)[i + j] }
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
		}
		i += consumed
	}
	return output.bytestr()
}

// These five declarations are the imported Carbon ABI, represented as typed
// calls so a native adapter can attach ownership to retained CF/Objective-C refs.
pub fn tis_copy_current_keyboard_layout_input_source(host &Host) arc.Arc[macosplatform.Resource] {
	return host.object(NativeCall{ op: .tis_copy_layout })
}

pub fn tis_copy_current_keyboard_input_source(host &Host) arc.Arc[macosplatform.Resource] {
	return host.object(NativeCall{ op: .tis_copy_source })
}

pub fn tis_get_input_source_property(host &Host, source &arc.Arc[macosplatform.Resource], property &arc.Arc[macosplatform.Resource]) []arc.Arc[macosplatform.Resource] {
	return host.optional_object(NativeCall{ op: .tis_input_property, objects: [
		source.clone(),
		property.clone(),
	] })
}

pub fn uc_key_translate(host &Host, request &TranslationRequest) TranslationReply {
	reply := host.native(NativeCall{ op: .uc_key_translate, translation: request.clone() })
	defer { drop_owned(reply) }
	return reply.get().translation.clone()
}

pub fn lm_get_kbd_type(host &Host) u16 { return u16(host.number(NativeCall{ op: .keyboard_type })) }

pub enum CarbonConstant {
	unicode_key_layout_data
	input_source_id
	localized_name
	input_source_is_ascii_capable
	input_source_type
	keyboard_input_mode
}

pub fn carbon_constant(host &Host, constant CarbonConstant) arc.Arc[macosplatform.Resource] {
	name := match constant {
		.unicode_key_layout_data { 'kTISPropertyUnicodeKeyLayoutData' }
		.input_source_id { 'kTISPropertyInputSourceID' }
		.localized_name { 'kTISPropertyLocalizedName' }
		.input_source_is_ascii_capable { 'kTISPropertyInputSourceIsASCIICapable' }
		.input_source_type { 'kTISPropertyInputSourceType' }
		.keyboard_input_mode { 'kTISTypeKeyboardInputMode' }
	}
	return host.object(NativeCall{ op: .carbon_constant, texts: [name] })
}
