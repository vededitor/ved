// SPDX-License-Identifier: GPL-3.0-or-later
module elicitation

import math
import strconv
import encoding.utf8

// Rust str::trim uses Unicode White_Space rather than only ASCII spaces.
// Copy the selected slice so the numeric input has an independent owner.
fn trim_unicode(value &string) string {
	mut first := value.len
	mut last := 0
	mut offset := 0
	for ch in value.runes() {
		width := if ch < 0x80 {
			1
		} else if ch < 0x800 {
			2
		} else if ch < 0x10000 {
			3
		} else {
			4
		}
		if !utf8.is_space(ch) {
			if offset < first { first = offset }
			last = offset + width
		}
		offset += width
	}
	if last == 0 { return ''.to_owned() }
	return (*value)[first..last]
}

// Rust Display uses the shortest decimal digits without an unnecessary .0.
// Expand V's shortest scientific form so defaults and numeric-bound messages
// retain that presentation even for large and very small finite numbers.
pub fn number_text(value f64) string {
	if math.is_nan(value) { return 'NaN' }
	if math.is_inf(value, 1) { return 'inf' }
	if math.is_inf(value, -1) { return '-inf' }
	if value == 0 { return if math.signbit(value) { '-0' } else { '0' } }
	raw := strconv.ftoa_64(value)
	parts := raw.split('e')
	mut mantissa := parts[0].clone()
	mut sign := ''
	if mantissa.starts_with('-') {
		sign = '-'
		mantissa = mantissa[1..]
	}
	dot := mantissa.index('.') or { mantissa.len }
	digits := mantissa.replace('.', '')
	exponent := if parts.len > 1 { parts[1].int() } else { 0 }
	position := dot + exponent
	mut result := if position <= 0 {
		sign + '0.' + '0'.repeat(-position) + digits
	} else if position >= digits.len {
		sign + digits + '0'.repeat(position - digits.len)
	} else {
		sign + digits[..position] + '.' + digits[position..]
	}
	if result.contains('.') { result = result.trim_right('0').trim_right('.') }
	return result
}

pub fn single_select_options(schema &PropertySchema) []ElicitationOption {
	if options := schema.one_of { return options.clone() }
	mut result := []ElicitationOption{}
	for value in schema.enum_values {
		result << ElicitationOption{ value: value.clone(), label: value.clone() }
	}
	return result
}

pub fn single_select_default_value(schema &PropertySchema, options &[]ElicitationOption) ?string {
	if value := schema.string_default {
		for option in options { if option.value == value { return value.clone() } }
	}
	return none
}

// A default with an unknown value or the wrong number of selections does not
// match its schema and is ignored. Count before deduplicating into the set.
pub fn multi_select_default_value(schema &PropertySchema) ?[]string {
	values := schema.array_default or { return none }
	options := multi_select_options(schema)
	for value in values {
		mut offered := false
		for option in options {
			if option.value == value {
				offered = true
				break
			}
		}
		if !offered { return none }
	}
	if minimum := schema.min_items {
		if u64(values.len) < minimum { return none }
	}
	if maximum := schema.max_items {
		if u64(values.len) > maximum { return none }
	}
	return values.clone()
}

pub fn multi_select_options(schema &PropertySchema) []ElicitationOption {
	if schema.items_kind == .unknown { return []ElicitationOption{} }
	if schema.items_kind == .titled { return schema.items.clone() }
	mut result := []ElicitationOption{}
	for item in schema.items {
		result << ElicitationOption{ value: item.value.clone(), label: item.value.clone() }
	}
	return result
}

pub fn validate_number_value(title &string, schema &PropertySchema, value &string) !f64 {
	if value.len == 0 || *value != value.trim_space() || value.contains('_') {
		return error('${*title} must be a number')
	}
	if value.to_lower() in ['nan', '+nan', '-nan', 'inf', '+inf', '-inf', 'infinity', '+infinity',
		'-infinity'] {
		return error('${*title} must be a finite number')
	}
	parsed := strconv.atof64(*value, allow_overflow: true) or { return error('${*title} must be a number') }
	if math.is_inf(parsed, 0) || math.is_nan(parsed) {
		return error('${*title} must be a finite number')
	}
	if minimum := schema.minimum {
		if parsed < minimum { return error('${*title} must be at least ${number_text(minimum)}') }
	}
	if maximum := schema.maximum {
		if parsed > maximum { return error('${*title} must be at most ${number_text(maximum)}') }
	}
	return parsed
}

pub fn validate_integer_value(title &string, schema &PropertySchema, value &string) !i64 {
	if value.len == 0 { return error('${*title} must be an integer') }
	start := if (*value)[0] == `+` || (*value)[0] == `-` { 1 } else { 0 }
	if start == value.len { return error('${*title} must be an integer') }
	for i in start .. value.len {
		if (*value)[i] < `0` || (*value)[i] > `9` { return error('${*title} must be an integer') }
	}
	parsed := strconv.common_parse_int(*value, 10, 64, true, true) or { return error('${*title} must be an integer') }
	if minimum := schema.integer_minimum {
		if parsed < minimum { return error('${*title} must be at least ${minimum}') }
	}
	if maximum := schema.integer_maximum {
		if parsed > maximum { return error('${*title} must be at most ${maximum}') }
	}
	return parsed
}

pub fn validate_string_value(title &string, schema &PropertySchema, pattern ?string, value &string, validator &PatternValidator) ! {
	length := value.runes().len
	if minimum := schema.min_length {
		if u64(length) < minimum { return error('${*title} is too short') }
	}
	if maximum := schema.max_length {
		if u64(length) > maximum { return error('${*title} is too long') }
	}
	validate_string_pattern_and_format(title, schema, pattern, value, validator)!
}

pub fn validate_single_select_value(title &string, schema &PropertySchema, value &string) ! {
	options := single_select_options(schema)
	for option in options { if option.value == *value { return } }
	return error('${*title} must be one of the provided options')
}

pub fn validate_string_pattern_and_format(title &string, schema &PropertySchema, pattern ?string, value &string, validator &PatternValidator) ! {
	format := string_format_json_name(schema.format) or { '' }
	has_pattern := pattern != none
	if !has_pattern && format.len == 0 { return }
	pattern_text := pattern or { '' }
	if has_pattern && pattern_text.len > 16 * 1024 {
		return error('${*title} has an invalid validation pattern')
	}
	if has_pattern && value.len > 1024 * 1024 {
		return error('${*title} is too long to validate safely')
	}
	outcome := validator.validate(&pattern_text, has_pattern, &format, value, PatternOptions{})
	match outcome {
		.valid { return }
		.build_error {
			if has_pattern { return error('${*title} has an invalid validation pattern') }
			return error('${*title} has an invalid validation format')
		}
		.backtrack_limit { return error('${*title} has a validation pattern that is too complex') }
		.invalid {}
	}
	format_label := string_format_label(schema.format) or { '' }
	if has_pattern && format_label.len > 0 {
		return error('${*title} does not match the requested constraints')
	}
	if has_pattern { return error('${*title} does not match the requested pattern') }
	if format_label.len > 0 { return error('${*title} must be ${format_label}') }
}

pub fn string_format_json_name(format StringFormat) ?string {
	return match format {
		.email { 'email' }
		.uri { 'uri' }
		.date { 'date' }
		.date_time { 'date-time' }
		.unknown { none }
	}
}

pub fn string_format_label(format StringFormat) ?string {
	return match format {
		.email { 'an email address' }
		.uri { 'a URI' }
		.date { 'a date' }
		.date_time { 'a date and time' }
		.unknown { none }
	}
}

pub fn property_title(name &string, property &PropertySchema) string {
	if property.kind != .unknown {
		if title := property.title { return title.clone() }
	}
	return name.clone()
}

pub fn property_description(property &PropertySchema) ?string {
	if property.kind != .unknown {
		if value := property.description { return value.clone() }
	}
	return none
}
