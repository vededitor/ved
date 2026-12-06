module acpcontent

import sync.arc

fn test_text_annotations_and_metadata_roundtrip_preserve_values() {
	original := ContentBlockV1(TextV1{text: 'hello'.to_owned(), annotations: AnnotationsV1{audience: [RoleV1{kind: .assistant}, RoleV1{kind: .user}], last_modified: '2026-01-02T03:04:05Z', priority: 0.625, meta: JsonValue{text: '{"annotation": [1, null]}'}}, meta: JsonValue{text: '{"block":true}'}})
	converted := from_v1(clone_v1(&original)) or { panic(err) }
	assert can_convert_to_v1(&converted)
	roundtrip := to_v1(converted) or { panic(err) }
	if roundtrip is TextV1 {
		assert roundtrip.text == 'hello'
		annotation := roundtrip.annotations or { panic('missing annotations') }
		audience := annotation.audience or { panic('missing audience') }
		assert audience.len == 2 && audience[0].kind == .assistant && audience[1].kind == .user
		assert annotation.last_modified or { panic('missing date') } == '2026-01-02T03:04:05Z'
		assert annotation.priority or { panic('missing priority') } == 0.625
		assert annotation.meta or { panic('missing annotation meta') }.text == '{"annotation": [1, null]}'
		assert roundtrip.meta or { panic('missing block meta') }.text == '{"block":true}'
	} else { assert false }
}

fn test_image_audio_and_embedded_resource_payloads_roundtrip() {
	values := [ContentBlockV1(ImageV1{data:'aW1hZ2U=',mime_type:'image/png',uri:'file:///image.png'}), AudioV1{data:'YXVkaW8=',mime_type:'audio/wav'}, ResourceV1{resource:EmbeddedResourceV1{kind:.text,text:'resource text',uri:'file:///text',mime_type:'text/plain',meta:JsonValue{text:'{"embedded":1}'}}}, ResourceV1{resource:EmbeddedResourceV1{kind:.blob,blob:'AAAB',uri:'file:///bytes',mime_type:'application/octet-stream'}}]
	for index in 0 .. values.len {
		converted := from_v1(clone_v1(&values[index])) or { panic(err) }
		assert can_convert_to_v1(&converted)
		result := to_v1(converted) or { panic(err) }
		match result {
			ImageV1 { assert result.data == 'aW1hZ2U=' && result.mime_type == 'image/png'; assert result.uri or { panic('missing uri') } == 'file:///image.png' }
			AudioV1 { assert result.data == 'YXVkaW8=' && result.mime_type == 'audio/wav' }
			ResourceV1 {
				if index == 2 { assert result.resource.kind == .text && result.resource.text == 'resource text'; assert result.resource.meta or { panic('missing resource meta') }.text == '{"embedded":1}' }
				else { assert result.resource.kind == .blob && result.resource.blob == 'AAAB' }
			}
			else { assert false }
		}
	}
}

fn test_resource_link_sizes_bounds_and_optional_fields() {
	for size in [i64(-1), 0, 9223372036854775807] {
		original := ContentBlockV1(ResourceLinkV1{name:'link',uri:'https://example.test',title:'title',description:'description',mime_type:'text/plain',size:size})
		converted := from_v1(original) or { panic(err) }
		if converted is ResourceLinkV2 {
			if size < 0 { assert converted.size == none } else { assert converted.size or { panic('missing size') } == u64(size) }
			assert converted.icons == none
			assert converted.title or { panic('missing title') } == 'title'
			assert converted.description or { panic('missing description') } == 'description'
		} else { assert false }
	}
	too_large := ContentBlockV2(ResourceLinkV2{name:'huge',uri:'file:///huge',size:u64(9223372036854775808)})
	result := to_v1(too_large) or { panic(err) }
	if result is ResourceLinkV1 { assert result.size == none } else { assert false }
}

fn test_absent_and_empty_annotations_audience_remain_distinct() {
	absent := from_v1(TextV1{text:'none'}) or { panic(err) }
	if absent is TextV2 { assert absent.annotations == none } else { assert false }
	empty := from_v1(TextV1{text:'empty',annotations:AnnotationsV1{audience:[]RoleV1{}}}) or { panic(err) }
	if empty is TextV2 {
		annotations := empty.annotations or { panic('missing annotations') }
		audience := annotations.audience or { panic('missing empty audience') }
		assert audience.len == 0
	} else { assert false }
}

fn test_icons_absent_or_empty_convert_but_nonempty_rejected() {
	empty := ContentBlockV2(ResourceLinkV2{name:'empty',uri:'uri',icons:[]Icon{}})
	assert can_convert_to_v1(&empty)
	to_v1(clone_v2(&empty)) or { panic(err) }
	icons := ContentBlockV2(ResourceLinkV2{name:'icons',uri:'uri',icons:[Icon{source:'icon.svg'}]})
	assert !can_convert_to_v1(&icons)
	if _ := to_v1(clone_v2(&icons)) { assert false } else { assert err.msg() == 'v2 resource link icons cannot be represented in v1' }
}

fn test_unknown_roles_custom_and_future_variants_reject_precisely() {
	old := ContentBlockV1(TextV1{text:'old',annotations:AnnotationsV1{audience:[RoleV1{kind:.unsupported,name:'future'}]}})
	if _ := from_v1(old) { assert false } else { assert err.msg() == 'unsupported v1 annotation role' }
	for kind in [RoleKind.other,.unsupported] {
		value := ContentBlockV2(TextV2{text:'new',annotations:AnnotationsV2{audience:[RoleV2{kind:kind,name:'future'}]}})
		assert !can_convert_to_v1(&value)
		if _ := to_v1(clone_v2(&value)) { assert false } else {
			assert err.msg() == if kind == .other { 'v2 annotation role cannot be represented in v1' } else { 'unsupported v2 annotation role' }
		}
	}
	if _ := to_v1(OtherV2{data:JsonValue{text:'{}'}}) { assert false } else { assert err.msg() == 'v2 custom content block cannot be represented in v1' }
	if _ := to_v1(UnsupportedV2{name:'future'}) { assert false } else { assert err.msg() == 'unsupported v2 content block variant' }
	if _ := from_v1(UnsupportedV1{name:'future'}) { assert false } else { assert err.msg() == 'unsupported v1 content block variant' }
}

fn test_unsupported_resources_and_validation_borrow_input() {
	invalid := ContentBlockV2(ResourceV2{resource:EmbeddedResourceV2{kind:.unsupported}})
	assert !can_convert_to_v1(&invalid)
	if _ := to_v1(clone_v2(&invalid)) { assert false } else { assert err.msg() == 'unsupported v2 embedded resource variant' }
	if _ := from_v1(ResourceV1{resource:EmbeddedResourceV1{kind:.unsupported}}) { assert false } else { assert err.msg() == 'unsupported v1 embedded resource variant' }
	content := [ContentBlockV2(TextV2{text:'safe'}), clone_v2(&invalid)]
	if _ := validate_prompt_content_for_v1(&content) { assert false } else { assert err.msg() == 'This prompt contains content not supported by ACP v1' }
	assert content.len == 2
	assert can_convert_to_v1(&content[0])
}

fn test_prompt_conversion_preserves_session_order_and_meta() {
	request := PromptRequestV2{session_id:new_session_id('session'.to_owned()),prompt:[ContentBlockV2(TextV2{text:'first'}),TextV2{text:'second'}],meta:JsonValue{text:'{"request":true}'}}
	result := prompt_to_v1(request) or { panic(err) }
	assert result.session_id.as_string() == 'session'
	assert result.prompt.len == 2
	first := &result.prompt[0]
	second := &result.prompt[1]
	if first is TextV1 { assert first.text == 'first' } else { assert false }
	if second is TextV1 { assert second.text == 'second' } else { assert false }
	assert result.meta or { panic('missing meta') }.text == '{"request":true}'
}

fn test_prompt_conversion_stops_on_first_unrepresentable_block() {
	request := PromptRequestV2{session_id:new_session_id('session'),prompt:[ContentBlockV2(TextV2{text:'before'}),OtherV2{data:JsonValue{text:'{}'}},TextV2{text:'after'}]}
	if _ := prompt_to_v1(request) { assert false } else { assert err.msg() == 'v2 custom content block cannot be represented in v1' }
}

fn owned_optional_image() ContentBlockV2 {
	input := ContentBlockV1(ImageV1{data:'owned image data'.to_owned(),mime_type:'image/png'.to_owned(),uri:'file:///owned.png'.to_owned(),annotations:AnnotationsV1{audience:[RoleV1{kind:.user}],last_modified:'owned timestamp'.to_owned(),meta:JsonValue{text:'owned annotation metadata'.to_owned()}},meta:JsonValue{text:'owned outer metadata'.to_owned()}})
	return from_v1(input) or { panic(err) }
}
fn owned_optional_link() ContentBlockV1 {
	input := ContentBlockV2(ResourceLinkV2{name:'owned link'.to_owned(),uri:'file:///owned'.to_owned(),title:'owned title'.to_owned(),description:'owned description'.to_owned(),mime_type:some_media_type(new_media_type('text/plain'.to_owned())),meta:JsonValue{text:'owned link metadata'.to_owned()}})
	return to_v1(input) or { panic(err) }
}
fn test_consumed_inputs_release_without_invalidating_owned_optional_fields() {
	image := owned_optional_image()
	assert can_convert_to_v1(&image)
	if image is ImageV2 {
		assert image.data == 'owned image data'
		assert image.uri or { panic('missing uri') } == 'file:///owned.png'
		assert image.meta or { panic('missing meta') }.text == 'owned outer metadata'
		annotation := image.annotations or { panic('missing annotations') }
		assert annotation.last_modified or { panic('missing date') } == 'owned timestamp'
		assert annotation.meta or { panic('missing annotation meta') }.text == 'owned annotation metadata'
		assert image.mime_type.as_string() == 'image/png'
	} else { assert false }
	link := owned_optional_link()
	if link is ResourceLinkV1 {
		assert link.title or { panic('missing title') } == 'owned title'
		assert link.description or { panic('missing description') } == 'owned description'
		assert link.mime_type or { panic('missing mime') } == 'text/plain'
		assert link.meta or { panic('missing meta') }.text == 'owned link metadata'
	} else { assert false }
}

fn shared_session_scope() arc.Weak[string] {
	id := new_session_id('shared session allocation'.to_owned())
	weak := id.value.downgrade()
	request := PromptRequestV2{session_id:id.clone(),prompt:[]ContentBlockV2{},meta:JsonValue{text:'request metadata'.to_owned()}}
	converted := prompt_to_v1(request) or { panic(err) }
	assert arc.ptr_eq(&id.value, &converted.session_id.value)
	assert converted.session_id.as_string() == 'shared session allocation'
	assert converted.meta or { panic('missing meta') }.text == 'request metadata'
	return weak
}
fn shared_media_scope() arc.Weak[string] {
	mime := new_media_type('image/native-owned'.to_owned())
	weak := mime.value.downgrade()
	block := ContentBlockV2(ImageV2{data:'payload'.to_owned(),mime_type:mime.clone()})
	copy := clone_v2(&block)
	if copy is ImageV2 { assert arc.ptr_eq(&mime.value, &copy.mime_type.value) }
	converted := to_v1(block) or { panic(err) }
	if converted is ImageV1 { assert converted.mime_type == 'image/native-owned' }
	return weak
}
fn test_session_and_media_arc_identity_and_last_owner_release() {
	session := shared_session_scope()
	assert session.upgrade() == none
	media := shared_media_scope()
	assert media.upgrade() == none
}

fn optional_media_scope() arc.Weak[string] {
	mime := new_media_type('application/shared-optional'.to_owned())
	weak := mime.value.downgrade()
	link := ContentBlockV2(ResourceLinkV2{name:'owned optional link'.to_owned(),uri:'file:///optional'.to_owned(),mime_type:some_media_type(mime.clone())})
	copy := clone_v2(&link)
	if copy is ResourceLinkV2 {
		assert copy.mime_type.is_some()
		assert arc.ptr_eq(&mime.value, &copy.mime_type.values[0].value)
	}
	converted := to_v1(link) or { panic(err) }
	if converted is ResourceLinkV1 {
		assert converted.mime_type or { panic('missing MIME') } == 'application/shared-optional'
	}
	return weak
}
fn test_optional_shared_media_releases_all_clones() {
	weak := optional_media_scope()
	assert weak.upgrade() == none
	absent := OptionalMediaType{}
	assert !absent.is_some()
	assert absent.as_string() == none
}
