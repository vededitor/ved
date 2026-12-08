module settingsnumberfield

import math
import strconv

// NumericKind specializes Rust's NumberFieldType implementations without losing
// integer precision through a common floating-point representation.
pub enum NumericKind {
	f32
	f64
	isize
	usize
	i32
	u32
	i64
	u64
	nonzero_u32
	nonzero_u64
	nonzero_usize
	font_weight
	font_weight_content
	code_fade
	font_size
	inactive_opacity
	minimum_contrast
	pixel_setting
	delay_ms
	centered_padding
}

pub struct Number {
pub:
	kind     NumericKind
	signed   i64
	unsigned u64
	floating f64
}

pub struct NumberSpec {
pub:
	step    Number
	large   Number
	small   Number
	minimum Number
	maximum Number
}

pub fn signed_number(kind NumericKind, value i64) Number {
	return Number{ kind: kind, signed: value }
}

pub fn unsigned_number(kind NumericKind, value u64) Number {
	return Number{ kind: kind, unsigned: value }
}

pub fn float_number(kind NumericKind, value f64) Number {
	return Number{ kind: kind, floating: if kind == .f64 { value } else { f64(f32(value)) } }
}

pub fn (number Number) is_float() bool {
	return number.kind in [.f32, .f64, .font_weight, .font_weight_content, .code_fade, .font_size,
		.inactive_opacity, .minimum_contrast, .pixel_setting, .centered_padding]
}

pub fn (number Number) is_signed() bool { return number.kind in [.isize, .i32, .i64] }

pub fn numeric_spec(kind NumericKind) NumberSpec {
	if kind in [.isize, .i32, .i64] {
		low := if kind == .i32 { i64(-2147483648) } else { i64(-9223372036854775807) - 1 }
		high := if kind == .i32 { i64(2147483647) } else { i64(9223372036854775807) }
		return NumberSpec{ step: signed_number(kind, 1), large: signed_number(kind, 10), small: signed_number(kind, 1), minimum: signed_number(kind, low), maximum: signed_number(kind, high) }
	}
	if kind in [.usize, .u32, .u64, .nonzero_u32, .nonzero_u64, .nonzero_usize, .delay_ms] {
		low := if kind in [.nonzero_u32, .nonzero_u64, .nonzero_usize] { u64(1) } else { u64(0) }
		high := if kind in [.u32, .nonzero_u32] {
			u64(4294967295)
		} else if kind == .delay_ms {
			u64(2000)
		} else {
			~u64(0)
		}
		return NumberSpec{
			step:    unsigned_number(kind, if kind == .delay_ms { 100 } else { 1 })
			large:   unsigned_number(kind, if kind == .delay_ms {
				500
			} else {
				10
			})
			small:   unsigned_number(kind, if kind == .delay_ms { 10 } else { 1 })
			minimum: unsigned_number(kind, low)
			maximum: unsigned_number(kind, high)
		}
	}
	mut step := f64(1)
	mut large := f64(10)
	mut small := f64(0.1)
	mut low := if kind == .f64 { -1.7976931348623157e308 } else { -3.4028234663852886e38 }
	mut high := -low
	match kind {
		.font_weight, .font_weight_content {
			step = 50
			large = 100
			small = 10
			low = 100
			high = 900
		}
		.code_fade {
			step = 0.1
			large = 0.2
			small = 0.05
			low = 0
			high = 0.9
		}
		.font_size {
			step = 1
			large = 4
			small = 0.5
			low = 6
			high = 72
		}
		.inactive_opacity {
			step = 0.1
			large = 0.2
			small = 0.05
			low = 0
			high = 1
		}
		.minimum_contrast {
			step = 1
			large = 10
			small = 0.5
			low = 0
			high = 106
		}
		.pixel_setting {
			step = 1
			large = 10
			small = 0.5
			low = 0
			high = 3.4028234663852886e38
		}
		.centered_padding {
			step = 0.05
			large = 0.2
			small = 0.1
			low = 0
			high = 0.4
		}
		else {}
	}
	return NumberSpec{ step: float_number(kind, step), large: float_number(kind, large), small: float_number(kind, small), minimum: float_number(kind, low), maximum: float_number(kind, high) }
}

pub fn default_step(kind NumericKind) Number { return numeric_spec(kind).step }

pub fn large_step(kind NumericKind) Number { return numeric_spec(kind).large }

pub fn small_step(kind NumericKind) Number { return numeric_spec(kind).small }

pub fn min_value(kind NumericKind) Number { return numeric_spec(kind).minimum }

pub fn max_value(kind NumericKind) Number { return numeric_spec(kind).maximum }

pub fn (number Number) less(other Number) bool {
	assert number.kind == other.kind
	return if number.is_float() {
		number.floating < other.floating
	} else if number.is_signed() {
		number.signed < other.signed
	} else {
		number.unsigned < other.unsigned
	}
}

pub fn (number Number) saturating_add(rhs Number) Number {
	assert number.kind == rhs.kind
	spec := numeric_spec(number.kind)
	if number.is_float() {
		mut result := float_number(number.kind, number.floating + rhs.floating).floating
		if result > spec.maximum.floating || (number.kind !in [.f32, .f64] && math.is_nan(result)) {
			result = spec.maximum.floating
		}
		if number.kind in [.f32, .f64] && result < spec.minimum.floating {
			result = spec.minimum.floating
		}
		return float_number(number.kind, result)
	}
	if number.is_signed() {
		a := number.signed
		b := rhs.signed
		low := spec.minimum.signed
		high := spec.maximum.signed
		result := if b > 0 && a > high - b {
			high
		} else if b < 0 && a < low - b {
			low
		} else {
			a + b
		}
		return signed_number(number.kind, result)
	}
	result := if rhs.unsigned > spec.maximum.unsigned || number.unsigned > spec.maximum.unsigned - rhs.unsigned {
		spec.maximum.unsigned
	} else {
		number.unsigned + rhs.unsigned
	}
	return unsigned_number(number.kind, if result < spec.minimum.unsigned {
		spec.minimum.unsigned
	} else {
		result
	})
}

pub fn (number Number) saturating_sub(rhs Number) Number {
	assert number.kind == rhs.kind
	spec := numeric_spec(number.kind)
	if number.is_float() {
		mut result := float_number(number.kind, number.floating - rhs.floating).floating
		if result < spec.minimum.floating || (number.kind !in [.f32, .f64] && math.is_nan(result)) {
			result = spec.minimum.floating
		}
		if number.kind in [.f32, .f64] && result > spec.maximum.floating {
			result = spec.maximum.floating
		}
		return float_number(number.kind, result)
	}
	if number.is_signed() {
		a := number.signed
		b := rhs.signed
		low := spec.minimum.signed
		high := spec.maximum.signed
		result := if b > 0 && a < low + b {
			low
		} else if b < 0 && a > high + b {
			high
		} else {
			a - b
		}
		return signed_number(number.kind, result)
	}
	result := if number.unsigned < rhs.unsigned { u64(0) } else { number.unsigned - rhs.unsigned }
	return unsigned_number(number.kind, if result < spec.minimum.unsigned {
		spec.minimum.unsigned
	} else {
		result
	})
}

pub fn (number Number) display() string {
	if number.is_float() {
		if number.floating == math.inf(1) { return 'inf' }
		if number.floating == math.inf(-1) { return '-inf' }
		if math.is_nan(number.floating) { return 'NaN' }
		text := if number.kind == .f64 { number.floating.str() } else { f32(number.floating).str() }
		return if text.ends_with('.0') { text[..text.len - 2] } else { text }
	}
	return if number.is_signed() { number.signed.str() } else { number.unsigned.str() }
}

pub fn default_format(value &Number) string {
	if value.kind in [.f32, .f64] { return '${value.floating:.2f}' }
	return value.display()
}

pub fn parse_number(text &string, kind NumericKind) ?Number {
	if text.len == 0 || text.trim_space() != *text { return none }
	probe := Number{ kind: kind }
	if probe.is_float() {
		value := strconv.atof64(*text) or { return none }
		return float_number(kind, value)
	}
	// Rust integer FromStr permits an optional leading plus, but no decimals or whitespace.
	digits := if text.starts_with('+') || text.starts_with('-') { text[1..] } else { text.clone() }
	if digits.len == 0 || !digits.bytes().all(it >= `0` && it <= `9`) { return none }
	spec := numeric_spec(kind)
	if probe.is_signed() {
		value := strconv.parse_int(*text, 10, 64) or { return none }
		if value < spec.minimum.signed || value > spec.maximum.signed { return none }
		return signed_number(kind, value)
	}
	value := strconv.parse_uint(*text, 10, 64) or { return none }
	// DelayMs has a larger underlying u64 domain than its UI stepper limit.
	high := if kind == .delay_ms { ~u64(0) } else { spec.maximum.unsigned }
	if value < spec.minimum.unsigned || value > high { return none }
	return unsigned_number(kind, value)
}

pub fn a11y_numeric_value(value &Number) ?f64 {
	text := value.display()
	return strconv.atof64(text) or { none }
}

pub fn a11y_value_to_field_value(value f64, kind NumericKind) ?Number {
	text := Number{ kind: .f64, floating: value }.display()
	if parsed := parse_number(&text, kind) { return parsed }
	rounded := '${math.round(value):.0f}'
	return parse_number(&rounded, kind)
}
