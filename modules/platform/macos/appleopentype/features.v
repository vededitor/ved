// Zed crates/gpui_apple/src/open_type.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1171.
module appleopentype

import modules.gpui.fontfeatures

// A Core Foundation create-rule owner releases exactly once. The V UI native
// font bridge supplies retain/release and dictionary/descriptor constructors.
pub struct NativeOwner implements Drop {
pub:
	handle u64
	release fn (u64) @[required]
}
pub fn (mut owner NativeOwner) drop() {
	if owner.handle != 0 { owner.release(owner.handle) }
}
pub struct FontTraits { pub: normalized_weight f64; italic bool }
pub struct DictionaryEntry { pub: key string; handle u64 }
pub interface CoreTextHost {
mut:
	make_array() !NativeOwner
	make_string(text &string) !NativeOwner
	make_number(value f64) !NativeOwner
	make_dictionary(entries &[]DictionaryEntry) !NativeOwner
	append_retained(array u64, value u64)
	font_traits(font u64) FontTraits
	font_descriptor(attributes u64) !NativeOwner
	copy_font_with_attributes(font u64, descriptor u64) !NativeOwner
	preferred_languages() !NativeOwner
	cascade_list(font u64, languages u64) ![]NativeOwner
	descriptor_has_font_path(descriptor u64) bool
}
pub fn apply_features_and_fallbacks(mut font NativeOwner, features &fontfeatures.FontFeatures, fallbacks ?&[]string, mut host CoreTextHost) ! {
	feature_array := generate_feature_array(features, mut host)!
	mut entries := [DictionaryEntry{key: 'CTFontFeatureSettings', handle: feature_array.handle}]
	// Keep both arrays alive until the dictionary has retained their values.
	mut fallback_owners := []NativeOwner{}
	if list := fallbacks {
		if list.len > 0 {
			fallback_array := generate_fallback_array(list, font.handle, mut host)!
			entries << DictionaryEntry{key: 'CTFontCascadeList', handle: fallback_array.handle}
			fallback_owners << fallback_array
		}
	}
	attrs := host.make_dictionary(&entries)!
	new_descriptor := host.font_descriptor(attrs.handle)!
	// font-kit uses the older core-text wrappers. Borrow the same CF objects
	// for the generated API, then transfer its create-rule ownership back.
	new_font := host.copy_font_with_attributes(font.handle, new_descriptor.handle)!
	font = new_font
}
pub fn generate_feature_array(features &fontfeatures.FontFeatures, mut host CoreTextHost) !NativeOwner {
	array := host.make_array()!
	for feature in *features.tag_value_list() {
		tag := host.make_string(&feature.tag)!
		value := host.make_number(f64(i32(feature.value)))!
		entries := [DictionaryEntry{key: 'CTFontOpenTypeFeatureTag', handle: tag.handle}, DictionaryEntry{key: 'CTFontOpenTypeFeatureValue', handle: value.handle}]
		dict := host.make_dictionary(&entries)!
		host.append_retained(array.handle, dict.handle)
	}
	return array
}
pub fn generate_fallback_array(fallbacks &[]string, font u64, mut host CoreTextHost) !NativeOwner {
	traits := host.font_traits(font)
	array := host.make_array()!
	for i in 0 .. fallbacks.len {
		name := host.make_string(&(*fallbacks)[i])!
		weight := host.make_number(traits.normalized_weight)!
		slant := host.make_number(if traits.italic { 1.0 } else { 0.0 })!
		trait_entries := [DictionaryEntry{key: 'CTFontWeight', handle: weight.handle}, DictionaryEntry{key: 'CTFontSlant', handle: slant.handle}]
		trait_dict := host.make_dictionary(&trait_entries)!
		attr_entries := [DictionaryEntry{key: 'CTFontFamilyName', handle: name.handle}, DictionaryEntry{key: 'CTFontTraits', handle: trait_dict.handle}]
		attrs := host.make_dictionary(&attr_entries)!
		descriptor := host.font_descriptor(attrs.handle)!
		host.append_retained(array.handle, descriptor.handle)
	}
	append_system_fallbacks(array.handle, font, mut host)!
	return array
}
pub fn append_system_fallbacks(array u64, font u64, mut host CoreTextHost) ! {
	languages := host.preferred_languages()!
	descriptors := host.cascade_list(font, languages.handle)!
	for i in 0 .. descriptors.len {
		id := descriptors[i].handle
		if host.descriptor_has_font_path(id) { host.append_retained(array, id) }
	}
}
