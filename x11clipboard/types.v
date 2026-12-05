// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

import sync.arc

pub const long_timeout_ms = i64(4000)
pub const short_timeout_ms = i64(10)

pub enum ClipboardKind {
	clipboard
	primary
	secondary
}

pub enum WaitKind {
	none
	forever
	until
}

pub struct WaitConfig implements Copy {
pub:
	kind        WaitKind
	deadline_ms i64
}

pub enum ErrorKind {
	content_not_available
	clipboard_occupied
	conversion_failure
	unknown
}

pub struct ClipboardError implements IError {
pub:
	kind        ErrorKind
	description string
}

pub fn (e &ClipboardError) msg() string {
	return match e.kind {
		.content_not_available {
			'The clipboard contents were not available in the requested format or the clipboard is empty.'
		}
		.clipboard_occupied {
			'The native clipboard is not accessible due to being held by an other party.'
		}
		.conversion_failure {
			'The image or the text that was about the be transferred to/from the clipboard could not be converted to the appropriate format.'
		}
		.unknown { 'Unknown error while interacting with the clipboard: ${e.description}' }
	}
}

pub fn (e &ClipboardError) code() int { return int(e.kind) }

pub fn (e &ClipboardError) debug() string {
	name := match e.kind {
		.content_not_available { 'ContentNotAvailable' }
		.clipboard_occupied { 'ClipboardOccupied' }
		.conversion_failure { 'ConversionFailure' }
		.unknown { 'Unknown { .. }' }
	}
	return '${name} - "${e.msg()}"'
}

pub fn unknown(message string) ClipboardError {
	return ClipboardError{ kind: .unknown, description: message }
}

fn into_unknown(e IError) ClipboardError { return unknown(e.msg()) }

fn content_unavailable() ClipboardError { return ClipboardError{ kind: .content_not_available } }

fn conversion_failure() ClipboardError { return ClipboardError{ kind: .conversion_failure } }

pub struct ClipboardData implements Owned, IClone {
pub:
	bytes  []u8
	format u32
}

pub fn (data &ClipboardData) clone() ClipboardData {
	return ClipboardData{ bytes: data.bytes.clone(), format: data.format }
}

pub enum ImageFormat {
	png
	jpeg
	webp
	gif
	svg
	bmp
	tiff
	ico
	pnm
}

pub struct Image implements Owned {
pub:
	id     u64
	format ImageFormat
	bytes  []u8
}

pub enum ItemKind {
	text
	image
}

pub struct ClipboardItem implements Owned {
pub:
	kind   ItemKind
	text   string
	images []Image
}

pub struct Atoms implements Copy {
pub:
	clipboard         u32
	primary           u32
	secondary         u32
	clipboard_manager u32
	save_targets      u32
	targets           u32
	atom              u32
	incr              u32
	utf8_string       u32
	utf8_mime_0       u32
	utf8_mime_1       u32
	string_atom       u32
	text              u32
	text_mime_unknown u32
	png_mime          u32
	jpeg_mime         u32
	webp_mime         u32
	gif_mime          u32
	svg_mime          u32
	bmp_mime          u32
	tiff_mime         u32
	ico_mime          u32
	pnm_mime          u32
	arboard_clipboard u32
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.release(lease.id)
}

pub struct NativeHandle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: handle.owner.clone() }
}

pub fn (handle &NativeHandle) id() u64 { return handle.owner.get().id }

pub fn (handle &'a NativeHandle) lease['a]() &'a NativeLease { return handle.owner.get() }

pub fn (mut handle NativeHandle) drop() { handle.owner.drop() }

pub fn (handle &NativeHandle) downgrade() NativeWeak {
	return NativeWeak{ owner: handle.owner.downgrade() }
}

pub struct NativeWeak implements Owned, IClone, Drop {
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (weak &NativeWeak) clone() NativeWeak { return NativeWeak{ owner: weak.owner.clone() } }

pub fn (weak &NativeWeak) upgrade() ?NativeHandle {
	return NativeHandle{ owner: weak.owner.upgrade() or { return none } }
}

pub fn (mut weak NativeWeak) drop() { weak.owner.drop() }

pub enum EventKind {
	selection_notify
	property_notify
	selection_request
	selection_clear
	destroy_notify
	other
}

pub enum PropertyState {
	new_value
	deleted
}

pub struct Event implements Owned, IClone {
pub:
	kind      EventKind
	requestor u32
	selection u32
	target    u32
	property  u32
	sequence  u16
	time      u32
	window    u32
	atom      u32
	state     PropertyState
	// The native x11rb Event Debug value includes fields outside this local
	// protocol carrier. Keep its owned rendering intact for unexpected events.
	debug_text string
}

pub struct PropertyReply implements Owned {
pub:
	format    u8 = 32
	type_atom u32
	value_len u32
	value     []u8
}

pub struct PropertyQuery implements Copy {
pub:
	delete    bool = true
	window    u32
	property  u32
	type_atom u32
	offset    u32
	length    u32 = u32(0xffffffff) / 4
}

pub struct WindowCreate implements Copy {
pub:
	id                      u32
	root                    u32
	width                   u16 = 1
	height                  u16 = 1
	depth                   u8
	border_width            u16
	class_copy_from_parent  bool = true
	visual_copy_from_parent bool = true
	property_change         bool = true
	structure_notify        bool = true
}

pub struct ConnectResult implements Owned {
pub mut:
	connections []NativeHandle
pub:
	screen_index int
	roots        []u32
}

pub enum WaitWake {
	notified
	timed_out
	unexpected
}

pub struct JoinResult implements Owned {
pub:
	panicked bool
	message  ?string
}

pub enum LogLevel {
	trace
	info
	warning
	error
}

pub struct EventPoll implements Owned {
pub:
	present bool
	event   Event
}
