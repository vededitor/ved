// SPDX-License-Identifier: GPL-3.0-or-later
module pullexamples

pub fn build_cursor_position(excerpt &string, cursor_offset int) string {
	index := if cursor_offset < excerpt.len { cursor_offset } else { excerpt.len }
	assert index >= 0 && utf8_boundary(excerpt, index), 'cursor offset must be a UTF-8 boundary'
	return '${excerpt[..index]}[CURSOR_POSITION]${excerpt[index..]}'
}

fn utf8_boundary(text &string, index int) bool {
	return index >= 0 && index <= text.len && (index == text.len || ((*text)[index] & u8(0xc0)) != u8(0x80))
}

pub fn build_output_patch(runtime &Runtime, cursor_path &string, cursor_excerpt &string, editable_range ByteRange, model_output &string) string {
	assert editable_range.start <= editable_range.end && utf8_boundary(cursor_excerpt, editable_range.start) && utf8_boundary(cursor_excerpt, editable_range.end), 'editable range must be valid UTF-8 byte boundaries'
	old_text := cursor_excerpt[editable_range.start..editable_range.end]
	mut start_row := u32(0)
	for ch in cursor_excerpt[..editable_range.start] { if ch == `\n` { start_row++ } }
	r := runtime.resource.get()
	diff := (r.api.unified_diff_with_offsets)(r.id, &old_text, model_output, start_row, start_row)
	return '--- a/${*cursor_path}\n+++ b/${*cursor_path}\n${diff}'
}

pub fn build_example_from_snowflake(runtime &Runtime, request_id string, device_id string, time string, input PromptInput, tags []string, rejection ?RejectionInfo, zed_version ?string) Example {
	r := runtime.resource.get()
	mut edit_history := ''
	for event in input.events {
		edit_history += (r.api.write_event)(r.id, &event)
		edit_history += '\n'
	}
	mut reason := ''
	mut was_shown := false
	if info := rejection {
		reason = info.reason.clone()
		was_shown = info.was_shown
	}
	spec := ExampleSpec{
		name:            request_id.clone()
		tags:            tags
		cursor_path:     input.cursor_path.get().clone()
		cursor_position: build_cursor_position(input.cursor_excerpt.get(), input.cursor_offset_in_excerpt)
		edit_history:    edit_history
		telemetry:       TelemetrySource{ request_id: request_id, device_id: device_id, time: time, rejection_reason: reason, was_shown: was_shown }
	}
	return Example{ spec: spec, zed_version: zed_version, prompt_inputs: input }
}

pub fn build_rated_example(runtime &Runtime, request_id ?string, device_id string, time string, input PromptInput, output string, settled_editable_region ?string, rating string, feedback string, experiment_name ?string, environment ?string, zed_version ?string) Example {
	parsed_rating := if rating == 'Positive' { Rating.positive } else { Rating.negative }
	is_positive := parsed_rating == .positive
	id := request_id or { 'rated-${device_id}-${time}' }
	mut tags := []string{cap: 3}
	tags << if is_positive { 'rated:positive' } else { 'rated:negative' }
	if experiment := experiment_name { tags << 'experiment:${experiment}' }
	if env := environment { tags << 'environment:${env}' }
	mut expected_patch := ?string(none)
	if settled := settled_editable_region {
		expected_patch = build_output_patch(runtime, input.cursor_path.get(), input.cursor_excerpt.get(), input.excerpt_ranges.editable_350, &settled)
	}
	mut example := build_example_from_snowflake(runtime, id, device_id, time, input, tags, none, zed_version)
	example.spec.rating = parsed_rating
	if feedback.len > 0 { example.spec.human_feedback << HumanFeedback{ message: feedback } }
	if patch := expected_patch {
		example.spec.expected_patches = [patch.clone()]
	} else if is_positive {
		example.spec.expected_patches = [output.clone()]
	}
	if !is_positive { example.spec.rejected_patch = output }
	return example
}

pub fn build_settled_example(runtime &Runtime, request_id string, device_id string, time string, input PromptInput, requested_output string, settled_editable_region string, requested_format RequestedFormat, zed_version ?string) Example {
	r := runtime.resource.get()
	range := (r.api.excerpt_range_for_format)(r.id, &requested_format, &input.excerpt_ranges)
	base := input.cursor_excerpt.get().clone()
	valid := range.start <= range.end && range.end <= base.len
	mut example := build_example_from_snowflake(runtime, request_id.clone(), device_id, time, input, ['settled'], none, zed_version)
	if !valid {
		runtime.warn('skipping malformed requested range for request ${request_id}: requested=${range} (base_len=${base.len})')
		return example
	}
	rejected := build_output_patch(runtime, &example.spec.cursor_path, &base, range, &requested_output)
	expected := build_output_patch(runtime, &example.spec.cursor_path, &base, range, &settled_editable_region)
	example.spec.expected_patches = [expected]
	example.spec.rejected_patch = rejected
	return example
}

pub fn build_captured_example(runtime &Runtime, request_id string, device_id string, time string, input PromptInput, spec ExampleSpec, settled_editable_region string, zed_version ?string) Example {
	expected := build_output_patch(runtime, input.cursor_path.get(), input.cursor_excerpt.get(), input.excerpt_ranges.editable_350, &settled_editable_region)
	mut updated := spec
	updated.expected_patches = [expected]
	updated.telemetry = TelemetrySource{ request_id: request_id, device_id: device_id, time: time }
	return Example{ spec: updated, zed_version: zed_version, prompt_inputs: input }
}

pub fn build_rejected_example(runtime &Runtime, request_id string, device_id string, time string, input PromptInput, prompt ?string, output string, settled_editable_region ?string, was_shown bool, reason string, zed_version ?string) Example {
	rejected := build_output_patch(runtime, input.cursor_path.get(), input.cursor_excerpt.get(), input.excerpt_ranges.editable_350, &output)
	mut expected := ?string(none)
	if settled := settled_editable_region {
		expected = build_output_patch(runtime, input.cursor_path.get(), input.cursor_excerpt.get(), input.excerpt_ranges.editable_350, &settled)
	}
	mut example := build_example_from_snowflake(runtime, request_id, device_id, time, input, ['rejection:${rejection_tag_reason(runtime, &reason)}'], RejectionInfo{ reason: reason, was_shown: was_shown }, zed_version)
	example.spec.rejected_patch = rejected.clone()
	if patch := expected { example.spec.expected_patches = [patch.clone()] }
	r := runtime.resource.get()
	example.predictions << ExamplePrediction{ provider: (r.api.default_provider)(r.id), actual_output: output.clone(), actual_patch: rejected }
	if prompt_text := prompt {
		example.prompt = ExamplePrompt{ input: prompt_text.clone(), rejected_output: output, provider: (r.api.default_provider)(r.id) }
	}
	return example
}

pub fn build_accepted_example(runtime &Runtime, request_id string, device_id string, time string, input PromptInput, prompt ?string, output string, settled_editable_region ?string, zed_version ?string) Example {
	accepted := build_output_patch(runtime, input.cursor_path.get(), input.cursor_excerpt.get(), input.excerpt_ranges.editable_350, &output)
	mut expected := ?string(none)
	if settled := settled_editable_region {
		expected = build_output_patch(runtime, input.cursor_path.get(), input.cursor_excerpt.get(), input.excerpt_ranges.editable_350, &settled)
	}
	mut example := build_example_from_snowflake(runtime, request_id, device_id, time, input, ['accepted'], none, zed_version)
	if patch := expected { example.spec.expected_patches = [patch.clone()] }
	r := runtime.resource.get()
	example.predictions << ExamplePrediction{ provider: (r.api.default_provider)(r.id), actual_output: output.clone(), actual_patch: accepted }
	// todo: why no cursor?
	if prompt_text := prompt {
		example.prompt = ExamplePrompt{ input: prompt_text.clone(), expected_output: output, provider: (r.api.default_provider)(r.id) }
	}
	return example
}

fn rejection_tag_reason(runtime &Runtime, reason &string) string {
	if reason.is_pure_ascii() { return reason.to_lower_ascii() }
	r := runtime.resource.get()
	return (r.api.unicode_lowercase)(r.id, reason)
}
