// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import math
import math.bits
import time
import sync.arc

pub fn (value WindowVisibility) is_visible() bool { return value == .visible }

pub fn refresh_interval_from_hz(hertz f64) ?Duration {
	if math.is_nan(hertz) || math.is_inf(hertz, 0) || hertz <= 0 { return none }
	seconds := 1.0 / hertz
	if math.is_inf(seconds, 0) || seconds >= 18446744073709551616.0 {
		panic('refresh interval exceeds Duration range')
	}
	return duration_from_secs_f64(seconds)
}

pub fn display_id(id u64) DisplayId { return DisplayId{ value: id } }

pub fn (id DisplayId) raw() u64 { return id.value }

pub fn (id DisplayId) str() string { return 'DisplayId(${id.value})' }

pub fn default_window_controls() WindowControls { return WindowControls{} }

pub fn (button WindowButton) id() string {
	return match button {
		.minimize { 'minimize' }
		.maximize { 'maximize' }
		.close { 'close' }
	}
}

pub fn (button WindowButton) index() int {
	return match button {
		.minimize { 0 }
		.maximize { 1 }
		.close { 2 }
	}
}

pub fn linux_default_button_layout() WindowButtonLayout {
	return WindowButtonLayout{
		right: [
			OptionalWindowButton{ present: true, button: .minimize },
			OptionalWindowButton{ present: true, button: .maximize },
			OptionalWindowButton{ present: true, button: .close },
		]!
	}
}

pub fn parse_button_layout(layout &string) !WindowButtonLayout {
	colon := layout.index(':') or { -1 }
	left_text := if colon < 0 { '' } else { layout[..colon] }
	right_text := if colon < 0 { layout.clone() } else { layout[colon + 1..] }
	mut seen := [false, false, false]!
	mut unrecognized := []string{}
	left := parse_button_side(&left_text, mut seen, mut unrecognized)
	right := parse_button_side(&right_text, mut seen, mut unrecognized)
	if unrecognized.len > 0 && !left[0].present && !right[0].present {
		return error('button layout string ${rust_debug_string(layout)} contains no valid buttons (unrecognized: ${unrecognized.join(', ')})')
	}
	return WindowButtonLayout{ left: left, right: right }
}

fn parse_button_side(text &string, mut seen [3]bool, mut unrecognized []string) [3]OptionalWindowButton {
	mut result := [3]OptionalWindowButton{}
	mut index := 0
	for name in text.split(',') {
		trimmed := name.trim_space()
		if trimmed.len == 0 { continue }
		button := match trimmed {
			'minimize' { WindowButton.minimize }
			'maximize' { WindowButton.maximize }
			'close' { WindowButton.close }
			else {
				unrecognized << trimmed.clone()
				continue
			}
		}
		if seen[button.index()] { continue }
		if index < max_buttons_per_side {
			result[index] = OptionalWindowButton{ present: true, button: button }
			seen[button.index()] = true
			index++
		}
	}
	return result
}

pub fn tiled() Tiling { return Tiling{ top: true, left: true, right: true, bottom: true } }

pub fn (value Tiling) is_tiled() bool {
	return value.top || value.left || value.right || value.bottom
}

pub fn (value WindowInsets) effective() Edges {
	return Edges{ top: f32(math.max(value.safe_area.top, value.ime.top)), right: f32(math.max(value.safe_area.right, value.ime.right)), bottom: f32(math.max(value.safe_area.bottom, value.ime.bottom)), left: f32(math.max(value.safe_area.left, value.ime.left)) }
}

// One atomic word keeps the earliest timestamp and its source together.
pub struct PlatformFrameSignal implements Drop {
	origin       Instant
	first_signal arc.Atomic[u64]
}

pub fn new_frame_signal() PlatformFrameSignal {
	return new_frame_signal_at(Instant{ nanoseconds: u64(time.sys_mono_now()) })
}

pub fn new_frame_signal_at(origin Instant) PlatformFrameSignal {
	return PlatformFrameSignal{ origin: origin, first_signal: arc.new_atomic(~u64(0)) }
}

pub fn capture_frame_signal(capture OwnedCallback[Unit, Instant]) ?Instant {
	$if profiler ? {
		mut owner := capture
		return call_callback(mut owner, Unit{})
	} $else {
		// Disabled profiling still destroys the FnOnce capture, without invoking it.
		cancel_callback(capture)
		return none
	}
}

pub fn record_frame_signal(signal &PlatformFrameSignal, at Instant, source FrameRequestSource) {
	$if profiler ? {
		max_nanos := (~u64(0) >> 1) - 1
		elapsed := if at.nanoseconds >= signal.origin.nanoseconds {
			at.nanoseconds - signal.origin.nanoseconds
		} else {
			u64(0)
		}
		nanos := if elapsed < max_nanos { elapsed } else { max_nanos }
		source_bit := if source == .native_callback { u64(0) } else { u64(1) }
		packed := (nanos << 1) | source_bit
		mut current := signal.first_signal.load()
		for packed < current {
			if signal.first_signal.compare_and_swap(current, packed) { break }
			current = signal.first_signal.load()
		}
	}
}

pub fn take_frame_signal(signal &PlatformFrameSignal) ?FrameSignal {
	$if profiler ? {
		packed := signal.first_signal.swap(~u64(0))
		if packed == ~u64(0) { return none }
		return FrameSignal{
			at:     Instant{ nanoseconds: signal.origin.nanoseconds + (packed >> 1) }
			source: if packed & 1 == 0 {
				.native_callback
			} else {
				.local_schedule
			}
		}
	} $else {
		return none
	}
}

@[markused]
pub fn (mut signal PlatformFrameSignal) drop() { signal.first_signal.drop() }

pub fn default_window_bounds() WindowBounds { return WindowBounds{} }

pub fn (value WindowBounds) get_bounds() Bounds { return value.bounds }

pub fn default_window_options() WindowOptions { return WindowOptions{} }

pub fn prompt_button(label string) PromptButton {
	return PromptButton{ kind: .other, label_text: label }
}

pub fn ok_button(label string) PromptButton { return PromptButton{ kind: .ok, label_text: label } }

pub fn cancel_button(label string) PromptButton {
	return PromptButton{ kind: .cancel, label_text: label }
}

pub fn (value &PromptButton) is_cancel() bool { return value.kind == .cancel }

pub fn (value &PromptButton) label() string { return value.label_text.clone() }

pub fn prompt_button_from_string(value &string) PromptButton {
	match value.to_lower() {
		'ok' { return ok_button('OK') }
		'cancel' { return cancel_button('Cancel') }
		else { return prompt_button(value.clone()) }
	}
}

pub fn (value &ClipboardReadError) msg() string {
	return match value.kind {
		.unavailable { 'the clipboard is unavailable' }
		.denied { 'clipboard access was denied: ${value.detail}' }
		.unsupported_content { 'the clipboard contents are unsupported' }
	}
}

pub fn (value &ClipboardReadError) code() int { return int(value.kind) + 1 }

pub fn tile_id_from_alloc(id AllocId) TileId { return TileId{ value: id.serialized } }

pub fn tile_id_to_alloc(id TileId) AllocId { return AllocId{ serialized: id.value } }

// Convert a finite positive f64 using exact mantissa arithmetic. This preserves
// Rust Duration's full u64-second range and rounds nanosecond ties to even.
fn duration_from_secs_f64(value f64) Duration {
	mut seconds := u64(math.floor(value))
	fraction := value - math.floor(value)
	mut nanos := u64(0)
	if fraction != 0 {
		raw := math.f64_bits(fraction)
		exponent := int((raw >> 52) & 0x7ff)
		mantissa := (raw & u64(0x000fffffffffffff)) | if exponent == 0 {
			u64(0)
		} else {
			u64(1) << 52
		}
		shift := if exponent == 0 { 1074 } else { 1075 - exponent }
		high, low := bits.mul_64(mantissa, u64(1000000000))
		if shift < 64 {
			nanos = (low >> shift) | (high << (64 - shift))
			remainder := low & ((u64(1) << shift) - 1)
			half := u64(1) << (shift - 1)
			if remainder > half || (remainder == half && nanos & 1 != 0) { nanos++ }
		} else if shift == 64 {
			nanos = high
			half := u64(1) << 63
			if low > half || (low == half && nanos & 1 != 0) { nanos++ }
		} else if shift < 128 {
			upper_shift := shift - 64
			nanos = high >> upper_shift
			remainder := high & ((u64(1) << upper_shift) - 1)
			half := u64(1) << (upper_shift - 1)
			if remainder > half || (remainder == half && (low != 0 || nanos & 1 != 0)) { nanos++ }
		}
	}
	if nanos >= 1000000000 {
		if seconds == ~u64(0) { panic('refresh interval exceeds Duration range') }
		seconds++
		nanos -= 1000000000
	}
	return Duration{ seconds: seconds, nanoseconds: u32(nanos) }
}

fn rust_debug_string(value &string) string {
	mut out := '"'
	for ch in value.runes() {
		out += match ch {
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			`\0` { '\\0' }
			`\\` { '\\\\' }
			`"` { '\\"' }
			else {
				if ch < 32 || (ch >= 127 && ch <= 159) || ch in [rune(0x2028), 0x2029] {
					'\\u{${u32(ch).hex()}}'
				} else {
					ch.str()
				}
			}
		}
	}
	return out + '"'
}

pub fn display_changes_contains(changes DisplayChanges, property DisplayChanges) bool {
	return changes.has(property)
}

pub fn windowing_modes_contains(modes WindowingModes, mode WindowingModes) bool {
	return modes.has(mode)
}
