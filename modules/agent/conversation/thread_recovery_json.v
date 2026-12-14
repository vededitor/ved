// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2
import strings

// thread_view.rs:100
pub fn ThreadRecovery.to_json(session_id ?string, recovery ?ThreadRecovery, saved_submissions []SavedSubmission) !string {
	mut draft := '[]'
	mut queued := []string{}
	mut submissions := []string{}
	for submission in saved_submissions {
		submissions << '[' + thread_content_blocks_json(submission.content) + ',' + thread_submission_state_json(&submission)! + ']'
	}
	if pending := recovery {
		draft = thread_content_blocks_json(pending.draft)
		for content in pending.queued { queued << thread_content_blocks_json(content) }
		for submission in pending.submissions {
			submissions << '[' + thread_content_blocks_json(submission.content) + ',' + thread_submission_state_json(&submission)! + ']'
		}
	}
	value := '{"session_id":' + json2.encode(session_id) + ',"draft":' + draft + ',"queued":[' + queued.join(',') + '],"submissions":[' + submissions.join(',') + ']}'
	return thread_pretty_json(value)
}

fn thread_content_blocks_json(content []acpthread.AcpContentBlock) string {
	mut encoded := []string{}
	for block in content { encoded << thread_content_block_json(&block) }
	return '[' + encoded.join(',') + ']'
}

// Use Any's native JSON representation, without encoding the JsonValue alias
// as a tagged V sum type or decoding integer values through floating point.
fn thread_protocol_json(value &acpthread.JsonValue) string {
	return value.json_str()
}

fn thread_metadata_json(meta &acpthread.Metadata) string {
	mut keys := meta.values.keys()
	keys.sort()
	mut pairs := []string{}
	for key in keys {
		value := meta.values[key] or { continue }
		pairs << json2.encode(key) + ':' + thread_protocol_json(&value)
	}
	return '{' + pairs.join(',') + '}'
}

fn thread_protocol_array(values &[]acpthread.JsonValue) string {
	mut items := []string{}
	for value in *values { items << thread_protocol_json(value) }
	return '[' + items.join(',') + ']'
}

fn thread_json_annotations(annotations ?acpthread.JsonValue, meta ?acpthread.Metadata) string {
	mut suffix := ''
	if value := annotations { suffix += ',"annotations":' + thread_protocol_json(&value) }
	if value := meta { suffix += ',"_meta":' + thread_metadata_json(&value) }
	return suffix
}

fn thread_content_block_json(block &acpthread.AcpContentBlock) string {
	match block.kind {
		.text {
			return '{"type":"text","text":' + json2.encode(block.text.text.clone()) + thread_json_annotations(block.text.annotations, block.text.meta) + '}'
		}
		.image {
			mut encoded := '{"type":"image","data":' + json2.encode(block.image.data.clone()) + ',"mimeType":' + json2.encode(block.image.mime_type.clone())
			if uri := block.image.uri { encoded += ',"uri":' + json2.encode(uri) }
			return encoded + thread_json_annotations(block.image.annotations, block.image.meta) + '}'
		}
		.audio {
			return '{"type":"audio","data":' + json2.encode(block.audio.data.clone()) + ',"mimeType":' + json2.encode(block.audio.mime_type.clone()) + thread_json_annotations(block.audio.annotations, block.audio.meta) + '}'
		}
		.resource_link {
			resource := &block.resource_link
			mut encoded := '{"type":"resource_link","uri":' + json2.encode(resource.uri.clone()) + ',"name":' + json2.encode(resource.name.clone())
			if title := resource.title { encoded += ',"title":' + json2.encode(title) }
			if description := resource.description {
				encoded += ',"description":' + json2.encode(description)
			}
			if mime := resource.mime_type { encoded += ',"mimeType":' + json2.encode(mime) }
			if size := resource.size { encoded += ',"size":' + size.str() }
			if resource.icons_present || resource.icons.len > 0 {
				encoded += ',"icons":' + thread_protocol_array(&resource.icons)
			}
			return encoded + thread_json_annotations(resource.annotations, resource.meta) + '}'
		}
		.resource {
			resource := &block.resource
			mut encoded := ''
			match resource.kind {
				.text {
					text := resource.text.clone()
					encoded = '{"uri":' + json2.encode(text.uri.clone()) + ',"text":' + json2.encode(text.text.clone())
					if mime := text.mime_type { encoded += ',"mimeType":' + json2.encode(mime) }
					if meta := text.meta { encoded += ',"_meta":' + thread_metadata_json(&meta) }
					encoded += '}'
				}
				.blob {
					blob := resource.blob.clone()
					encoded = '{"uri":' + json2.encode(blob.uri.clone()) + ',"blob":' + json2.encode(blob.blob.clone())
					if mime := blob.mime_type { encoded += ',"mimeType":' + json2.encode(mime) }
					if meta := blob.meta { encoded += ',"_meta":' + thread_metadata_json(&meta) }
					encoded += '}'
				}
				.other { encoded = thread_protocol_json(&resource.other) }
			}
			return '{"type":"resource","resource":' + encoded + thread_json_annotations(resource.annotations, resource.meta) + '}'
		}
		.other { return thread_protocol_json(&block.other) }
	}
}

fn thread_receipt_json(receipt &acpthread.AcpPromptResponse) string {
	mut encoded := '{"messageId":' + json2.encode(receipt.message_id.clone())
	if meta := receipt.meta { encoded += ',"_meta":' + thread_metadata_json(&meta) }
	return encoded + '}'
}

fn thread_submission_state_json(submission &SavedSubmission) !string {
	return match submission.state {
		.pending { '"Pending"' }
		.accepted {
			receipt := submission.receipt or { return error('Accepted submission has no receipt') }
			'{"Accepted":{"receipt":' + thread_receipt_json(&receipt) + ',"echoed":' + submission.echoed.str() + '}}'
		}
		.disconnected {
			receipt := if value := submission.receipt {
				thread_receipt_json(&value)
			} else {
				'null'
			}
			'{"Disconnected":{"receipt":' + receipt + '}}'
		}
		.completed { '"Completed"' }
		.failed { '{"Failed":' + json2.encode(submission.error or { '' }) + '}' }
		.cancelled { '"Cancelled"' }
	}
}

// Formatting the already encoded document avoids decoding opaque protocol
// values through floating-point numbers or a sum-type discriminator.
fn thread_pretty_json(encoded string) string {
	mut output := strings.new_builder(encoded.len + 128)
	mut quoted := false
	mut escaped := false
	mut depth := 0
	mut previous := u8(0)
	for index, byte in encoded {
		if quoted {
			output.write_u8(byte)
			if escaped {
				escaped = false
			} else if byte == `\\` {
				escaped = true
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		match byte {
			`"` {
				quoted = true
				output.write_u8(byte)
			}
			`{`, `[` {
				output.write_u8(byte)
				depth++
				if index + 1 < encoded.len && encoded[index + 1] !in [`}`, `]`] {
					output.write_string('\n' + '  '.repeat(depth))
				}
			}
			`}`, `]` {
				depth--
				if previous !in [`{`, `[`] { output.write_string('\n' + '  '.repeat(depth)) }
				output.write_u8(byte)
			}
			`,` { output.write_string(',\n' + '  '.repeat(depth)) }
			`:` { output.write_string(': ') }
			` `, `\n`, `\r`, `\t` {}
			else { output.write_u8(byte) }
		}
		if byte !in [` `, `\n`, `\r`, `\t`] { previous = byte }
	}
	return output.str()
}
