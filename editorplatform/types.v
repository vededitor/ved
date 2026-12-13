// SPDX-License-Identifier: GPL-3.0-or-later
// New concrete V desktop integration; not a claim of complete GPUI parity.
module editorplatform

pub struct Color implements Copy {
pub:
	r f64
	g f64
	b f64
	a f64 = 1.0
}

// A half-open UTF-8 byte range with an opaque 0xRRGGBB foreground color.
pub struct TextColor implements Copy {
pub:
	start  int
	end    int
	rgb    u32
	bold   bool
	italic bool
}

// style_bits encodes the font style for the native renderers.
fn (color TextColor) style_bits() int {
	return (if color.bold { 1 } else { 0 }) | (if color.italic { 2 } else { 0 })
}

pub struct Rect implements Copy {
pub:
	x      f64
	y      f64
	width  f64
	height f64
}

// Metrics of the editor font's digit zero, which size Zed's gutter.
pub struct DigitMetrics implements Copy {
pub:
	width    f64 // bounding-box width
	advance  f64
	descent  f64
	// The bounding-box width of 'm', GPUI's em_width.
	em_width f64
}

pub struct Metrics implements Copy {
pub:
	width  f64
	height f64
	ascent f64
}

pub enum ConfirmationChoice {
	cancel
	primary
	alternate
}

pub enum EventKind {
	none
	close
	resize
	focus
	key_down
	mouse_down
	mouse_up
	mouse_move
	scroll
	clipboard
	expose
	// A rejected clipboard or IME input is recoverable; text owns the message.
	input_error
	mouse_leave
	// A modifier key's release, with the modifiers still held.
	key_up
}

// Events own committed text; they never borrow a reused native input buffer.
pub struct Event implements IClone {
pub:
	kind        EventKind
	text        string
	key         u64
	modifiers   u32
	x           f64
	y           f64
	width       int
	height      int
	button      int
	click_count int
	wheel_x     f64
	wheel_y     f64
	focused     bool
	// True only when a clipboard read completed or failed. IME errors leave
	// outstanding clipboard reads alone.
	clipboard_reply bool
	// The text matches a direct keystroke from the active keyboard layout.
	direct_text bool
	// Monotonic pointer time in milliseconds. Zero uses the time of dispatch.
	timestamp_ms i64
}

pub const mod_shift = u32(1)
pub const mod_control = u32(4)
pub const mod_alt = u32(8)
pub const mod_super = u32(64)
pub const key_backspace = u64(0xff08)
pub const key_tab = u64(0xff09)
pub const key_enter = u64(0xff0d)
pub const key_escape = u64(0xff1b)
pub const key_home = u64(0xff50)
pub const key_left = u64(0xff51)
pub const key_up = u64(0xff52)
pub const key_right = u64(0xff53)
pub const key_down = u64(0xff54)
pub const key_page_up = u64(0xff55)
pub const key_page_down = u64(0xff56)
pub const key_end = u64(0xff57)
pub const key_menu = u64(0xff67)
pub const key_f2 = u64(0xffbf)
pub const key_f5 = u64(0xffc2)
pub const key_f10 = u64(0xffc7)
pub const key_control_left = u64(0xffe3)
pub const key_control_right = u64(0xffe4)
pub const key_delete = u64(0xffff)

pub fn shortcut_modifier() string {
	$if macos {
		return 'Cmd'
	} $else {
		return 'Ctrl'
	}
}

// HostServices are the OS window operations of a UI2-hosted raster. UI2 owns
// the window, so the title and clipboard go through it.
pub struct HostServices {
pub:
	set_title      fn (string)      = unsafe { nil }
	set_clipboard  fn (string) bool = unsafe { nil }
	clipboard_text fn () ?string    = unsafe { nil }
	// Optional: the editor draws its own title bar.
	start_window_drag      fn () bool = unsafe { nil }
	toggle_maximize_window fn () bool = unsafe { nil }
}

// A scalar native handle still owns resources. Owned prevents two destructors
// from acquiring the same window merely by copying its pointer or identity.
pub struct Window implements Owned, Drop {
mut:
	handle    voidptr = unsafe { nil }
	offscreen bool
	// A hosted raster draws for a window, input queue and clipboard owned by UI2.
	hosted      bool
	scale       f64 = 1
	queue       []Event
	services    HostServices
	frame_ready bool
pub mut:
	width  int
	height int
}

// An image surface has no OS title, input connection, or clipboard selection.
pub fn (window &Window) is_headless() bool { return window.offscreen }
