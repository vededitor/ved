module themecontent

import json2
import math
import strconv
import log

pub struct FontFeature implements IClone {
pub:
	tag   string
	value u32
}

// An ordered vector preserves IndexMap insertion order, including replacement
// of an existing tag without changing its position.
pub struct FontFeaturesContent implements IClone {
pub mut:
	features []FontFeature
}

pub fn new_font_features() FontFeaturesContent { return FontFeaturesContent{} }

pub fn is_valid_feature_tag(tag &string) bool {
	if tag.len != 4 { return false }
	for byte in tag.bytes() { if !byte.is_alnum() || byte > 127 { return false } }
	return true
}

pub fn font_features_expected() string { return 'a map of font features' }

pub fn font_features_from_json(source &string) !FontFeaturesContent {
	json_validate(source)!
	return font_features_visit_map(source)
}

pub fn font_features_visit_map(source &string) !FontFeaturesContent {
	mut result := new_font_features()
	for member in json_members(source, json_root_span(source)!)! {
		raw := (*source)[member.value.start..member.value.end]
		// next_entry decodes Option<FeatureValue> before checking the tag.
		if raw != 'null' && raw != 'true' && raw != 'false' {
			_ = number_from_json(&raw) or { return error('expected boolean or number font feature') }
		}
		if !is_valid_feature_tag(&member.name) {
			log.error('Incorrect font feature tag: ${member.name}')
			continue
		}
		if raw == 'null' { continue }
		mut value := u32(0)
		if raw == 'true' {
			value = 1
		} else if raw != 'false' {
			// serde_json::Number::is_u64 excludes negatives and float tokens.
			if raw.starts_with('-') || raw.contains_any('.eE') {
				log.error('Incorrect font feature value ${raw} for feature tag ${member.name}')
				continue
			}
			integer := strconv.parse_uint(raw, 10, 64) or {
				log.error('Incorrect font feature value ${raw} for feature tag ${member.name}')
				continue
			}
			value = u32(integer)
		}
		result.set(member.name.clone(), value)
	}
	return result
}

pub fn (mut features FontFeaturesContent) set(tag string, value u32) {
	for index in 0 .. features.features.len {
		if features.features[index].tag == tag {
			features.features[index] = FontFeature{ tag: tag, value: value }
			return
		}
	}
	features.features << FontFeature{ tag: tag, value: value }
}

pub fn (features &FontFeaturesContent) to_json() string {
	mut parts := []string{}
	for feature in features.features {
		parts << json2.encode(feature.tag) + ':' + feature.value.str()
	}
	return '{' + parts.join(',') + '}'
}

pub fn (mut value FontFeaturesContent) merge_from(other &FontFeaturesContent) {
	for feature in other.features { value.set(feature.tag.clone(), feature.value) }
}

pub fn font_features_schema_name() string { return 'FontFeaturesContent' }

pub fn font_features_json_schema() string {
	return '{"type":"object","patternProperties":{"[0-9a-zA-Z]{4}$":{"type":["boolean","integer"],"minimum":0,"multipleOf":1}},"additionalProperties":false}'
}

pub struct ThemeColor implements IClone, Drop {
mut:
	value string
}

pub fn theme_color(value string) ThemeColor { return ThemeColor{ value: value } }

pub fn theme_color_from_str(value &string) ThemeColor { return ThemeColor{ value: value.clone() } }

pub fn theme_color_from_json(source &string) !ThemeColor {
	return theme_color(json2.decode[string](*source, strict: true)!)
}

pub fn (value &'a ThemeColor) deref['a]() &'a string { return &value.value }

pub fn (value ThemeColor) into_string() string { return value.value }

pub fn (value &ThemeColor) str() string { return value.value.clone() }

pub fn (value &ThemeColor) to_json() string { return json2.encode(value.value) }

@[markused]
pub fn (mut value ThemeColor) drop() { value.value = '' }

pub fn (mut value ThemeColor) merge_from(other &ThemeColor) { value.value = other.value.clone() }

pub fn color_schema_name() string { return 'Color' }

pub fn color_json_schema() string {
	return '{"type":"string","pattern":"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$","format":"color"}'
}

// gpui::Rgba::try_from is external to this source. The required typed adapter
// keeps its errors and borrowing behavior; it never fabricates a parsed color.
pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub interface ColorParser {
	parse_rgba(text &string) !Rgba
}

pub fn (value &ThemeColor) try_rgba(parser &ColorParser) !Rgba {
	return parser.parse_rgba(&value.value)
}

pub struct FontSize implements Copy {
pub:
	value f32
}

pub fn font_size(value f32) FontSize { return FontSize{ value: value } }

pub fn (value FontSize) str() string { return display_two(value.value) }

pub fn (value FontSize) to_json() string { return fixed_two_json(value.value) }

pub fn (mut value FontSize) merge_from(other &FontSize) { value = *other }

pub fn font_size_from_json(source &string) !FontSize { return font_size(f32_from_json(source)!) }

pub fn parse_font_size(source &string) !FontSize {
	return font_size(f32(strconv.atof64(*source, allow_extra_chars: false)!))
}

pub struct CodeFade implements Copy {
pub:
	value f32
}

pub fn code_fade(value f32) CodeFade { return CodeFade{ value: value } }

pub fn (value CodeFade) str() string { return display_two(value.value) }

pub fn (value CodeFade) to_json() string { return fixed_two_json(value.value) }

pub fn (mut value CodeFade) merge_from(other &CodeFade) { value = *other }

pub fn code_fade_from_json(source &string) !CodeFade { return code_fade(f32_from_json(source)!) }

pub fn parse_code_fade(source &string) !CodeFade {
	return code_fade(f32(strconv.atof64(*source, allow_extra_chars: false)!))
}

pub struct FontWeightContent implements Copy {
pub:
	value f32
}

pub const font_weight_thin = FontWeightContent{ value: 100 }
pub const font_weight_extra_light = FontWeightContent{ value: 200 }
pub const font_weight_light = FontWeightContent{ value: 300 }
pub const font_weight_normal = FontWeightContent{ value: 400 }
pub const font_weight_medium = FontWeightContent{ value: 500 }
pub const font_weight_semibold = FontWeightContent{ value: 600 }
pub const font_weight_bold = FontWeightContent{ value: 700 }
pub const font_weight_extra_bold = FontWeightContent{ value: 800 }
pub const font_weight_black = FontWeightContent{ value: 900 }

pub fn font_weight(value f32) FontWeightContent { return FontWeightContent{ value: value } }

pub fn default_font_weight() FontWeightContent { return font_weight_normal }

pub fn (value FontWeightContent) str() string {
	text := value.value.str()
	return if text.ends_with('.0') { text[..text.len - 2] } else { text }
}

pub fn (value FontWeightContent) to_json() string {
	return if math.is_inf(value.value, 0) || math.is_nan(value.value) {
		'null'
	} else {
		value.str()
	}
}

pub fn (mut value FontWeightContent) merge_from(other &FontWeightContent) { value = *other }

pub fn font_weight_from_json(source &string) !FontWeightContent {
	return font_weight(f32_from_json(source)!)
}

pub fn parse_font_weight(source &string) !FontWeightContent {
	return font_weight(f32(strconv.atof64(*source, allow_extra_chars: false)!))
}

pub fn font_weight_schema_name() string { return 'FontWeightContent' }

pub fn font_weight_json_schema() string {
	return '{"type":"number","minimum":100,"maximum":900,"default":400,"description":"Font weight value between 100 (thin) and 900 (black)"}'
}

pub fn default_font_features() ?FontFeaturesContent { return new_font_features() }

pub fn default_font_fallbacks() ?[]FontFamilyName { return []FontFamilyName{} }

pub fn default_buffer_font_weight() ?FontWeightContent { return font_weight_normal }

struct NameStorage implements Drop {
mut:
	text string
}

@[markused]
fn (mut value NameStorage) drop() { value.text = '' }

pub enum ThemeAppearanceMode {
	system
	light
	dark
}

pub enum UiDensity {
	default_
	compact
	comfortable
}

pub fn (value UiDensity) spacing_ratio() f32 {
	return match value {
		.compact { f32(0.75) }
		.default_ { f32(1.0) }
		.comfortable { f32(1.25) }
	}
}

pub enum WindowBackgroundContent {
	opaque
	transparent
	blurred
	mica_backdrop
	mica_alt_backdrop
}

pub enum FontStyleContent {
	normal
	italic
	oblique
}

pub enum LineHeightKind {
	comfortable
	standard
	custom
}

pub struct BufferLineHeight implements Copy {
pub:
	kind  LineHeightKind
	value f32
}

pub fn deserialize_line_height(source &string) !f32 {
	value := f32_from_json(source)!
	if value < 1.0 { return error('buffer_line_height.custom must be at least 1.0') }
	return value
}

pub fn buffer_line_height_from_json(source &string) !BufferLineHeight {
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		name := json2.decode[string](*source, strict: true)!
		return match name {
			'comfortable' { BufferLineHeight{} }
			'standard' { BufferLineHeight{ kind: .standard } }
			else { return error('unknown buffer line height') }
		}
	}
	members := json_members(source, root)!
	if members.len != 1 || members[0].name != 'custom' {
		return error('expected custom line height')
	}
	return BufferLineHeight{ kind: .custom, value: deserialize_line_height(&(*source)[members[0].value.start..members[0].value.end])! }
}

pub fn (value BufferLineHeight) to_json() string {
	return match value.kind {
		.comfortable { '"comfortable"' }
		.standard { '"standard"' }
		.custom { '{"custom":' + value.value.str() + '}' }
	}
}

pub fn (mut value BufferLineHeight) merge_from(other &BufferLineHeight) { value = *other }

// serde's treat_error_as_none is applied only after a JSON Value was parsed.
// The surrounding decoder validates syntax before swallowing type errors.
pub fn treat_error_as_none[T](source &string, decode fn (&string) !T) ?T {
	return decode(source) or { return none }
}

fn number_from_json(source &string) !f64 {
	text := source.trim_space()
	_ = json2.decode[JsonNumber](text, strict: true)!
	return strconv.atof64(text, allow_extra_chars: false)!
}

fn f32_from_json(source &string) !f32 { return f32(number_from_json(source)!) }

struct JsonNumber {
mut:
	text string
}

fn (mut value JsonNumber) from_json_number(raw string) ! {
	number := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(number, 0) || math.is_nan(number) {
		return error('JSON number exceeds finite range')
	}
	value.text = raw
}

fn json_validate(source &string) ! { json_validate_span(source, json_root_span(source)!, 0)! }

fn json_validate_span(source &string, span JsonSpan, depth int) ! {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	first := (*source)[span.start]
	if first == `{` {
		for member in json_members(source, span)! {
			json_validate_span(source, member.value, depth + 1)!
		}
		return
	}
	if first == `[` {
		for child in json_array_spans(source, span)! {
			json_validate_span(source, child, depth + 1)!
		}
		return
	}
	raw := &(*source)[span.start..span.end]
	if first == `"` {
		_ = json2.decode[string](*raw, strict: true)!
		return
	}
	if *raw in ['null', 'true', 'false'] { return }
	_ = json2.decode[JsonNumber](*raw, strict: true)!
}

fn fixed_two_json(value f32) string {
	if math.is_inf(value, 0) || math.is_nan(value) { return 'null' }
	rounded := f32(math.round(f64(f32(value * 100.0)))) / f32(100.0)
	// The source serializer rounds in f32: a finite input may overflow here.
	// serde_json serializes the resulting non-finite f64 as null.
	if math.is_inf(rounded, 0) || math.is_nan(rounded) { return 'null' }
	formatted := display_two(rounded)
	clean := strconv.atof64(formatted) or { f64(rounded) }
	return clean.str()
}

pub fn (value FontSize) < (other FontSize) bool {
	return value.value < other.value
}

pub fn (value CodeFade) < (other CodeFade) bool {
	return value.value < other.value
}

pub fn (value FontWeightContent) < (other FontWeightContent) bool {
	return value.value < other.value
}

fn display_two(value f32) string {
	rounded := math.round_to_even(f64(value) * 100.0) / 100.0
	return '${rounded:.2f}'
}
