module acpcontent

import sync.arc

// Typed schema adapters for external agent_client_protocol versions. JSON
// metadata stays opaque and is forwarded without parsing or normalization.
pub struct JsonValue implements IClone { pub: text string }
pub enum RoleKind { assistant user other unsupported }
pub enum ResourceKind { text blob unsupported }
pub struct Icon implements IClone { pub: source string }

pub struct RoleV1 implements IClone {
pub:
	kind RoleKind
	name string
}
pub struct AnnotationsV1 implements IClone {
pub mut:
	audience ?[]RoleV1
	last_modified ?string
	priority ?f64
	meta ?JsonValue
}
pub struct EmbeddedResourceV1 implements IClone {
pub:
	kind ResourceKind
	text string
	blob string
	uri string
	mime_type ?string
	meta ?JsonValue
}

pub struct TextV1 implements IClone {
pub:
	text string
	annotations ?AnnotationsV1
	meta ?JsonValue
}

pub struct ImageV1 implements IClone {
pub:
	data string
	mime_type string
	uri ?string
	annotations ?AnnotationsV1
	meta ?JsonValue
}

pub struct AudioV1 implements IClone {
pub:
	data string
	mime_type string
	annotations ?AnnotationsV1
	meta ?JsonValue
}

pub struct ResourceLinkV1 implements IClone {
pub:
	name string
	uri string
	title ?string
	description ?string
	mime_type ?string
	size ?i64
	annotations ?AnnotationsV1
	meta ?JsonValue
}

pub struct ResourceV1 implements IClone {
pub:
	resource EmbeddedResourceV1
	annotations ?AnnotationsV1
	meta ?JsonValue
}

pub struct UnsupportedV1 implements IClone { pub: name string }

pub type ContentBlockV1 = TextV1 | ImageV1 | AudioV1 | ResourceLinkV1 | ResourceV1 | UnsupportedV1

pub struct PromptRequestV1 {
pub:
	session_id SessionId
	prompt []ContentBlockV1
	meta ?JsonValue
}
struct OptionalAnnotationsV1 { pub: value ?AnnotationsV1 }

pub struct RoleV2 implements IClone {
pub:
	kind RoleKind
	name string
}
pub struct AnnotationsV2 implements IClone {
pub mut:
	audience ?[]RoleV2
	last_modified ?string
	priority ?f64
	meta ?JsonValue
}
pub struct EmbeddedResourceV2 implements IClone {
pub:
	kind ResourceKind
	text string
	blob string
	uri string
	mime_type OptionalMediaType
	meta ?JsonValue
}

pub struct TextV2 implements IClone {
pub:
	text string
	annotations ?AnnotationsV2
	meta ?JsonValue
}

pub struct ImageV2 implements IClone {
pub:
	data string
	mime_type MediaType
	uri ?string
	annotations ?AnnotationsV2
	meta ?JsonValue
}

pub struct AudioV2 implements IClone {
pub:
	data string
	mime_type MediaType
	annotations ?AnnotationsV2
	meta ?JsonValue
}

pub struct ResourceLinkV2 implements IClone {
pub:
	name string
	uri string
	title ?string
	description ?string
	mime_type OptionalMediaType
	size ?u64
	icons ?[]Icon
	annotations ?AnnotationsV2
	meta ?JsonValue
}

pub struct ResourceV2 implements IClone {
pub:
	resource EmbeddedResourceV2
	annotations ?AnnotationsV2
	meta ?JsonValue
}

pub struct UnsupportedV2 implements IClone { pub: name string }

pub struct OtherV2 implements IClone { pub: data JsonValue }

pub type ContentBlockV2 = TextV2 | ImageV2 | AudioV2 | ResourceLinkV2 | ResourceV2 | UnsupportedV2 | OtherV2

pub struct PromptRequestV2 {
pub:
	session_id SessionId
	prompt []ContentBlockV2
	meta ?JsonValue
}
struct OptionalAnnotationsV2 { pub: value ?AnnotationsV2 }

// SDK SessionId wrappers share their Arc<str> allocation across protocol versions.
pub struct SessionId implements Owned, Drop { pub: value arc.Arc[string] }
pub fn new_session_id(text string) SessionId { return SessionId{value: arc.new(text)} }
pub fn (id &SessionId) clone() SessionId { return SessionId{value: id.value.clone()} }
pub fn (id &SessionId) as_string() string { return id.value.get().clone() }
fn (mut id SessionId) drop() { id.value.drop() }

// V2 MediaType wraps shared text; V1's MIME fields remain owned Strings.
pub struct MediaType implements Owned, Drop { pub: value arc.Arc[string] }
pub fn new_media_type(text string) MediaType { return MediaType{value: arc.new(text)} }
pub fn (mime &MediaType) clone() MediaType { return MediaType{value: mime.value.clone()} }
pub fn (mime &MediaType) as_string() string { return mime.value.get().clone() }
fn (mut mime MediaType) drop() { mime.value.drop() }

// Option<MediaType> keeps zero or one owned Arc wrapper. An owned array avoids
// the compiler's Option<Drop> temporary destruction issue without raw aliases.
pub struct OptionalMediaType implements Owned, Drop {
mut:
	values []MediaType
}
pub fn some_media_type(value MediaType) OptionalMediaType {
	return OptionalMediaType{values: [value]}
}
pub fn (mime &OptionalMediaType) is_some() bool { return mime.values.len != 0 }
pub fn (mime &OptionalMediaType) clone() OptionalMediaType {
	if mime.values.len == 0 { return OptionalMediaType{} }
	return some_media_type(mime.values[0].clone())
}
pub fn (mime &OptionalMediaType) as_string() ?string {
	if mime.values.len == 0 { return none }
	return mime.values[0].as_string()
}
fn (mut mime OptionalMediaType) drop() {
	for mut value in mime.values { value.drop() }
	unsafe { mime.values.free() }
}
