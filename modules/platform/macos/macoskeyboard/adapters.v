// SPDX-License-Identifier: Apache-2.0
module macoskeyboard

// GPUI value adapters preserve the macOS representation, including key_char.
pub struct Modifiers implements Copy {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Keystroke implements Owned, IClone {
pub mut:
	modifiers Modifiers
	key       string
	key_char  ?string
}

pub struct KeybindingKeystroke implements Owned, IClone {
pub:
	inner Keystroke
}

fn from_keystroke(keystroke Keystroke) KeybindingKeystroke {
	return KeybindingKeystroke{ inner: keystroke }
}

// A successful TISCopyCurrentKeyboardLayoutInputSource transfers one native
// retain. A zero token is the source's null result and owns no native retain.
pub struct NativeInputSource implements Owned {
pub:
	token uint
}

pub enum NativeProperty {
	input_source_id
	localized_name
}

// The macOS integration supplies TIS/NSString/Objective-C operations. Property
// reads return owned UTF-8 copies; release consumes the copied native retain.
pub interface NativeKeyboardApi {
mut:
	copy_current_layout() NativeInputSource
	read_string_property(source &NativeInputSource, property NativeProperty) string
	release(source NativeInputSource)
}

// Explicit missing-platform adapter for builds without the macOS native module.
pub struct UnboundNativeKeyboardApi {}

pub fn (mut api UnboundNativeKeyboardApi) copy_current_layout() NativeInputSource {
	return NativeInputSource{}
}

pub fn (mut api UnboundNativeKeyboardApi) read_string_property(source &NativeInputSource, property NativeProperty) string {
	return ''
}

pub fn (mut api UnboundNativeKeyboardApi) release(source NativeInputSource) {
	drop_owned(source)
}
