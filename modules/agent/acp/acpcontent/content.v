module acpcontent

pub fn validate_prompt_content_for_v1(content &[]ContentBlockV2) ! {
	for index in 0 .. content.len {
		if !can_convert_to_v1(&(*content)[index]) { return error('This prompt contains content not supported by ACP v1') }
	}
}

pub fn prompt_to_v1(request PromptRequestV2) !PromptRequestV1 {
	mut prompt := []ContentBlockV1{cap: request.prompt.len}
	for index in 0 .. request.prompt.len { prompt << to_v1_borrowed(&request.prompt[index])! }
	return PromptRequestV1{session_id: request.session_id.clone(), prompt: prompt, meta: clone_meta(request.meta)}
}

fn from_v1_borrowed(block &ContentBlockV1) !ContentBlockV2 {
	match block {
		TextV1 {
			return TextV2{text: block.text.clone(), annotations: annotations_from_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		ImageV1 {
			return ImageV2{data: block.data.clone(), mime_type: new_media_type(block.mime_type.clone()), uri: clone_optional_string(block.uri), annotations: annotations_from_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		AudioV1 {
			return AudioV2{data: block.data.clone(), mime_type: new_media_type(block.mime_type.clone()), annotations: annotations_from_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		ResourceLinkV1 {
			// v2 sizes are byte counts, so a negative v1 size is unknown.
			mut size := ?u64(none)
			if value := block.size { if value >= 0 { size = u64(value) } }
			return ResourceLinkV2{name: block.name.clone(), uri: block.uri.clone(), title: clone_optional_string(block.title), description: clone_optional_string(block.description), mime_type: media_from_v1(block.mime_type), size: size, annotations: annotations_from_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		ResourceV1 {
			if block.resource.kind == .unsupported { return error('unsupported v1 embedded resource variant') }
			resource := EmbeddedResourceV2{kind: block.resource.kind, text: block.resource.text.clone(), blob: block.resource.blob.clone(), uri: block.resource.uri.clone(), mime_type: media_from_v1(block.resource.mime_type), meta: clone_meta(block.resource.meta)}
			return ResourceV2{resource: resource, annotations: annotations_from_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		UnsupportedV1 { return error('unsupported v1 content block variant') }
	}
}

// An empty icon list normalizes to absence; other unrepresentable fields are rejected.

fn to_v1_borrowed(block &ContentBlockV2) !ContentBlockV1 {
	match block {
		TextV2 {
			return TextV1{text: block.text.clone(), annotations: annotations_to_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		ImageV2 {
			return ImageV1{data: block.data.clone(), mime_type: block.mime_type.as_string(), uri: clone_optional_string(block.uri), annotations: annotations_to_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		AudioV2 {
			return AudioV1{data: block.data.clone(), mime_type: block.mime_type.as_string(), annotations: annotations_to_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		ResourceLinkV2 {
			if !icons_empty(block.icons) { return error('v2 resource link icons cannot be represented in v1') }
			mut size := ?i64(none)
			if value := block.size { if value <= u64(9223372036854775807) { size = i64(value) } }
			return ResourceLinkV1{name: block.name.clone(), uri: block.uri.clone(), title: clone_optional_string(block.title), description: clone_optional_string(block.description), mime_type: media_to_v1(&block.mime_type), size: size, annotations: annotations_to_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		ResourceV2 {
			if block.resource.kind == .unsupported { return error('unsupported v2 embedded resource variant') }
			resource := EmbeddedResourceV1{kind: block.resource.kind, text: block.resource.text.clone(), blob: block.resource.blob.clone(), uri: block.resource.uri.clone(), mime_type: media_to_v1(&block.resource.mime_type), meta: clone_meta(block.resource.meta)}
			return ResourceV1{resource: resource, annotations: annotations_to_v1(block.annotations)!.value, meta: clone_meta(block.meta)}
		}
		OtherV2 { return error('v2 custom content block cannot be represented in v1') }
		UnsupportedV2 { return error('unsupported v2 content block variant') }
	}
}

pub fn can_convert_to_v1(block &ContentBlockV2) bool {
	match block {
		TextV2 { return representable_annotations(block.annotations) }
		ImageV2 { return representable_annotations(block.annotations) }
		AudioV2 { return representable_annotations(block.annotations) }
		ResourceLinkV2 {
			if !icons_empty(block.icons) { return false }
			return representable_annotations(block.annotations)
		}
		ResourceV2 {
			if block.resource.kind == .unsupported { return false }
			return representable_annotations(block.annotations)
		}
		else { return false }
	}
}

fn icons_empty(icons ?[]Icon) bool {
	if value := icons { return value.len == 0 }
	return true
}
fn representable_audience(audience ?[]RoleV2) bool {
	if value := audience {
		for index in 0 .. value.len { if value[index].kind !in [.assistant, .user] { return false } }
	}
	return true
}
fn representable_annotations(annotations ?AnnotationsV2) bool {
	if value := annotations { return representable_audience(value.audience) }
	return true
}
fn clone_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}
fn clone_meta(value ?JsonValue) ?JsonValue {
	if meta := value { return JsonValue{text: meta.text.clone()} }
	return none
}
fn media_from_v1(value ?string) OptionalMediaType {
	if text := value { return some_media_type(new_media_type(text.clone())) }
	return OptionalMediaType{}
}
fn media_to_v1(value &OptionalMediaType) ?string {
	return value.as_string()
}
struct OptionalAudienceV1 { value ?[]RoleV1 }
struct OptionalAudienceV2 { value ?[]RoleV2 }
fn audience_from_v1(audience ?[]RoleV1) !OptionalAudienceV2 {
	if value := audience {
		mut roles := []RoleV2{cap: value.len}
		for index in 0 .. value.len {
			kind := value[index].kind
			if kind !in [.assistant, .user] { return error('unsupported v1 annotation role') }
			roles << RoleV2{kind: kind}
		}
		return OptionalAudienceV2{value: roles}
	}
	return OptionalAudienceV2{}
}
fn audience_to_v1(audience ?[]RoleV2) !OptionalAudienceV1 {
	if value := audience {
		mut roles := []RoleV1{cap: value.len}
		for index in 0 .. value.len {
			kind := value[index].kind
			if kind == .other { return error('v2 annotation role cannot be represented in v1') }
			if kind !in [.assistant, .user] { return error('unsupported v2 annotation role') }
			roles << RoleV1{kind: kind}
		}
		return OptionalAudienceV1{value: roles}
	}
	return OptionalAudienceV1{}
}
fn annotations_from_v1(annotations ?AnnotationsV1) !OptionalAnnotationsV2 {
	if value := annotations {
		return OptionalAnnotationsV2{value: AnnotationsV2{audience: audience_from_v1(value.audience)!.value,
			last_modified: clone_optional_string(value.last_modified), priority: value.priority, meta: clone_meta(value.meta)}}
	}
	return OptionalAnnotationsV2{}
}
fn annotations_to_v1(annotations ?AnnotationsV2) !OptionalAnnotationsV1 {
	if value := annotations {
		return OptionalAnnotationsV1{value: AnnotationsV1{audience: audience_to_v1(value.audience)!.value,
			last_modified: clone_optional_string(value.last_modified), priority: value.priority, meta: clone_meta(value.meta)}}
	}
	return OptionalAnnotationsV1{}
}

pub fn clone_v1(block &ContentBlockV1) ContentBlockV1 {
	return match block {
		TextV1 { clone_text_v1(block) }
		ImageV1 { clone_image_v1(block) }
		AudioV1 { clone_audio_v1(block) }
		ResourceLinkV1 { clone_resource_link_v1(block) }
		ResourceV1 { clone_resource_v1(block) }
		UnsupportedV1 { clone_unsupported_v1(block) }
	}
}

pub fn clone_v2(block &ContentBlockV2) ContentBlockV2 {
	return match block {
		TextV2 { clone_text_v2(block) }
		ImageV2 { clone_image_v2(block) }
		AudioV2 { clone_audio_v2(block) }
		ResourceLinkV2 { clone_resource_link_v2(block) }
		ResourceV2 { clone_resource_v2(block) }
		UnsupportedV2 { clone_unsupported_v2(block) }
		OtherV2 { clone_other_v2(block) }
	}
}

fn clone_text_v1(value &TextV1) TextV1 { return value.clone() }

fn clone_image_v1(value &ImageV1) ImageV1 { return value.clone() }

fn clone_audio_v1(value &AudioV1) AudioV1 { return value.clone() }

fn clone_resource_link_v1(value &ResourceLinkV1) ResourceLinkV1 { return value.clone() }

fn clone_resource_v1(value &ResourceV1) ResourceV1 { return value.clone() }

fn clone_unsupported_v1(value &UnsupportedV1) UnsupportedV1 { return value.clone() }

fn clone_text_v2(value &TextV2) TextV2 { return value.clone() }

fn clone_image_v2(value &ImageV2) ImageV2 { return value.clone() }

fn clone_audio_v2(value &AudioV2) AudioV2 { return value.clone() }

fn clone_resource_link_v2(value &ResourceLinkV2) ResourceLinkV2 { return value.clone() }

fn clone_resource_v2(value &ResourceV2) ResourceV2 { return value.clone() }

fn clone_unsupported_v2(value &UnsupportedV2) UnsupportedV2 { return value.clone() }

fn clone_other_v2(value &OtherV2) OtherV2 { return value.clone() }

// Consume public Rust-owned inputs, but borrow internally and explicitly clone
// retained fields so returned sums never alias a dropped input allocation.
pub fn from_v1(block ContentBlockV1) !ContentBlockV2 { return from_v1_borrowed(&block) }
pub fn to_v1(block ContentBlockV2) !ContentBlockV1 { return to_v1_borrowed(&block) }
