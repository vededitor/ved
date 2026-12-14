module contextservertypes

import json2

fn object(source &string) !map[string]json2.Any {
	return json2.decode_standard[map[string]json2.Any](*source, strict: true)!
}

fn required(fields &map[string]json2.Any, name string) !string {
	value := (*fields)[name] or { return error('missing ${name}') }
	return json2.encode(value)
}

fn optional(fields &map[string]json2.Any, name string) ?string {
	value := (*fields)[name] or { return none }
	if value is json2.Null { return none }
	return json2.encode(value)
}

fn required_string(fields &map[string]json2.Any, name string) !string {
	raw := required(fields, name)!
	return json2.decode_standard[string](raw, strict: true)!
}

struct AnnotationSlot {
	value ?MessageAnnotations
}

fn annotations(fields &map[string]json2.Any) !AnnotationSlot {
	if raw := optional(fields, 'annotations') {
		return AnnotationSlot{ value: message_annotations_from_json(&raw)! }
	}
	return AnnotationSlot{}
}

pub fn message_content_from_json(source &string) !MessageContent {
	fields := object(source)!
	kind := required_string(&fields, 'type')!
	return match kind {
		'text' {
			annotation := annotations(&fields)!
			MessageContent{ kind: .text, text: required_string(&fields, 'text')!, annotations: annotation.value }
		}
		'image' {
			annotation := annotations(&fields)!
			MessageContent{ kind: .image, data: required_string(&fields, 'data')!, mime_type: required_string(&fields, 'mimeType')!, annotations: annotation.value }
		}
		'audio' {
			annotation := annotations(&fields)!
			MessageContent{ kind: .audio, data: required_string(&fields, 'data')!, mime_type: required_string(&fields, 'mimeType')!, annotations: annotation.value }
		}
		'resource' {
			raw := required(&fields, 'resource')!
			annotation := annotations(&fields)!
			MessageContent{ kind: .resource, resource: resource_contents_from_json(&raw)!, annotations: annotation.value }
		}
		else { return error('unknown message content type: ${kind}') }
	}
}

pub fn (content &MessageContent) to_json() string {
	payload := match content.kind {
		.text { '"type":"text","text":' + json2.encode(content.text) }
		.image {
			'"type":"image","data":' + json2.encode(content.data) + ',"mimeType":' + json2.encode(content.mime_type)
		}
		.audio {
			'"type":"audio","data":' + json2.encode(content.data) + ',"mimeType":' + json2.encode(content.mime_type)
		}
		.resource { '"type":"resource","resource":' + content.resource.to_json() }
		.resource_link { panic('resource_link is not a MessageContent variant') }
	}
	mut suffix := ''
	if annotation := content.annotations { suffix = ',"annotations":' + annotation.to_json() }
	return '{' + payload + suffix + '}'
}

pub fn tool_response_content_from_json(source &string) !ToolResponseContent {
	fields := object(source)!
	kind := required_string(&fields, 'type')!
	return match kind {
		'text' { ToolResponseContent{ kind: .text, text_value: required_string(&fields, 'text')! } }
		'image' {
			ToolResponseContent{ kind: .image, data: required_string(&fields, 'data')!, mime_type: required_string(&fields, 'mimeType')! }
		}
		'audio' {
			ToolResponseContent{ kind: .audio, data: required_string(&fields, 'data')!, mime_type: required_string(&fields, 'mimeType')! }
		}
		'resource' {
			raw := required(&fields, 'resource')!
			ToolResponseContent{ kind: .resource, resource: resource_contents_from_json(&raw)! }
		}
		'resource_link' {
			uri := required(&fields, 'uri')!
			mut title := ?string(none)
			mut description := ?string(none)
			mut mime_type := ?string(none)
			if raw := optional(&fields, 'title') {
				title = json2.decode_standard[string](raw, strict: true)!
			}
			if raw := optional(&fields, 'description') {
				description = json2.decode_standard[string](raw, strict: true)!
			}
			if raw := optional(&fields, 'mimeType') {
				mime_type = json2.decode_standard[string](raw, strict: true)!
			}
			ToolResponseContent{ kind: .resource_link, uri: url_from_json(&uri)!, name: required_string(&fields, 'name')!, title: title, description: description, link_mime_type: mime_type }
		}
		else { return error('unknown tool content type: ${kind}') }
	}
}

pub fn (content &ToolResponseContent) to_json() string {
	payload := match content.kind {
		.text { '"type":"text","text":' + json2.encode(content.text_value) }
		.image {
			'"type":"image","data":' + json2.encode(content.data) + ',"mimeType":' + json2.encode(content.mime_type)
		}
		.audio {
			'"type":"audio","data":' + json2.encode(content.data) + ',"mimeType":' + json2.encode(content.mime_type)
		}
		.resource { '"type":"resource","resource":' + content.resource.to_json() }
		.resource_link {
			mut text := '"type":"resource_link","uri":' + content.uri.to_json() + ',"name":' + json2.encode(content.name)
			if value := content.title { text += ',"title":' + json2.encode(value) }
			if value := content.description { text += ',"description":' + json2.encode(value) }
			if value := content.link_mime_type { text += ',"mimeType":' + json2.encode(value) }
			text
		}
	}
	return '{' + payload + '}'
}
