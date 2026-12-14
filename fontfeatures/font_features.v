// Zed crates/gpui/src/text_system/font_features.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module fontfeatures

import sync.arc
import log
import strings

pub struct FontFeature implements IClone {
pub:
	tag string
	value u32
}

// The OpenType features that can be configured for a given font.
pub struct FontFeatures {
	features arc.Arc[[]FontFeature]
}

// Application-owned default cache replaces Rust's process-global LazyLock.
pub struct FontFeatureDefaults {
	empty arc.Arc[[]FontFeature]
}

pub fn new_defaults() FontFeatureDefaults {
	return FontFeatureDefaults{empty: arc.new([]FontFeature{})}
}

// Shares one empty list, since a default TextStyle is built many times per frame.
pub fn (defaults &FontFeatureDefaults) default_features() FontFeatures {
	return FontFeatures{features: defaults.empty.clone()}
}

pub fn (features &FontFeatures) clone() FontFeatures {
	return FontFeatures{features: features.features.clone()}
}

// Disables calt.
pub fn disable_ligatures() FontFeatures {
	return FontFeatures{features: arc.new([FontFeature{tag: 'calt', value: 0}])}
}

// Get the tag name list of the font OpenType features
// only enabled or disabled features are returned
pub fn (features &'a FontFeatures) tag_value_list['a]() &'a []FontFeature {
	return features.features.get()
}

// Returns whether the calt feature is enabled.
//
// Returns none if the feature is not present.
pub fn (features &FontFeatures) is_calt_enabled() ?bool {
	for item in *features.features.get() {
		if item.tag == 'calt' {
			return item.value == 1
		}
	}
	return none
}

pub fn (features &FontFeatures) str() string {
	mut result := strings.new_builder(32)
	result.write_string('FontFeatures {')
	for i, item in *features.features.get() {
		if i > 0 { result.write_string(', ') }
		result.write_string(' ${item.tag}: ${item.value}')
	}
	result.write_string(' }')
	return result.str()
}

// Sibling JSON adapter: keep map entry ordering and distinguish invalid JSON
// numbers from unsigned integers (as in serde_json::Number::is_u64).
pub struct FeatureNumber {
pub:
	unsigned ?u64
	display string
}
pub type FeatureValue = bool | FeatureNumber

pub struct FeatureEntry {
pub:
	key string
	value ?FeatureValue
}

pub struct FeatureRead {
pub:
	entry ?FeatureEntry
}

pub interface FeatureMapReader {
mut:
	next_entry() !FeatureRead
}

pub fn expecting() string { return 'a map of font features' }

pub fn deserialize(mut reader FeatureMapReader) !FontFeatures {
	mut result := []FontFeature{}
	for {
		next := reader.next_entry()!
		entry := next.entry or { break }
		if !is_valid_feature_tag(&entry.key) {
			log.error('Incorrect font feature tag: ${entry.key}')
			continue
		}
		value := entry.value or { continue }
		match value {
			bool {
				result << FontFeature{tag: entry.key.clone(), value: if value { u32(1) } else { u32(0) }}
			}
			FeatureNumber {
				if number := value.unsigned {
					result << FontFeature{tag: entry.key.clone(), value: u32(number)}
				} else {
					log.error('Incorrect font feature value ${value.display} for feature tag ${entry.key}')
				}
			}
		}
	}
	return FontFeatures{features: arc.new(result)}
}

pub fn (features &FontFeatures) serialize() string {
	mut result := strings.new_builder(32)
	result.write_string('{')
	for i, item in *features.features.get() {
		if i > 0 { result.write_string(',') }
		result.write_string('"${item.tag}":${item.value}')
	}
	result.write_string('}')
	return result.str()
}

pub fn schema_name() string { return 'FontFeatures' }

pub fn json_schema() string {
	return '{"type":"object","patternProperties":{"[0-9a-zA-Z]{4}$":{"type":["boolean","integer"],"minimum":0,"multipleOf":1}},"additionalProperties":false}'
}

pub fn is_valid_feature_tag(tag &string) bool {
	if tag.len != 4 { return false }
	for c in *tag {
		if !((c >= `0` && c <= `9`) || (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`)) {
			return false
		}
	}
	return true
}
