// SPDX-License-Identifier: GPL-3.0-or-later
module predictionrepair

import modules.agent.edit_prediction.patchmetrics
import modules.agent.edit_prediction.predictionworddiff

pub fn print_report(examples &[]Example, confidence_threshold u8, mut host Host) {
	total := examples.len
	mut not_needed := 0
	mut repaired := 0
	mut failed := 0
	for index in 0 .. examples.len {
		example := &(*examples)[index]
		if !needs_repair(example, confidence_threshold) { not_needed++; continue }
		if has_successful_repair(example) { repaired++ } else { failed++ }
	}
	needed := total - not_needed
	mut text := '\nRepair summary (${total} examples):\n  ${not_needed}/${total} didn\'t need repair (confidence > ${confidence_threshold})\n'
	if needed > 0 {
		text += '  ${needed}/${total} needed repair:\n'
		if repaired > 0 { text += '    ${repaired} repaired successfully\n' }
		if failed > 0 { text += '    ${failed} failed to repair\n' }
	}
	host.stderr(&text)
}

pub fn model_for_backend(backend BatchProvider) string {
	return match backend { .anthropic { 'claude-sonnet-4-6' } .openai { 'gpt-5.2' } }
}

pub fn build_qa_feedback(example &Example) ?string {
	if example.qa.len == 0 { return none }
	qa := example.qa[0].value or { return none }
	reasoning := qa.reasoning or { 'No reasoning provided'.to_owned() }
	reverts := if value := qa.reverts_edits { if value { 'yes' } else { 'no' } } else { 'unknown' }
	confidence := if value := qa.confidence { value.str() } else { 'unknown'.to_owned() }
	return '- **Reverts user edits**: ${reverts}\n- **Confidence score**: ${confidence}/5\n- **Reasoning**: ${reasoning}'
}

pub fn build_score_feedback(example &Example) ?string {
	if example.score.len == 0 { return none }
	score := &example.score[0]
	mut issues := []string{}
	if score.reversal_ratio > 0.9 {
		issues << 'Automated analysis detected a high reversal ratio (${score.reversal_ratio:.2f}), which suggests this prediction may be reverting changes the user intentionally made. Double-check that the prediction doesn\'t undo the user\'s recent edits. If the prediction is actually fine and the edits are intentional completions rather than reversals, keep it as-is. If it truly reverts the user\'s changes, generate an improved prediction that continues the user\'s intent instead.'
	}
	if score.wrong_editable_region == ?bool(true) {
		issues << 'Automated analysis detected that the prediction may be modifying code outside the expected editable region, or producing changes misaligned with the editable region boundaries. Make sure the prediction only modifies code within the editable region and is properly aligned.'
	}
	if (score.discarded_chars or { 0 }) > 80 && score.exact_lines_fp > 5 {
		issues << 'Automated analysis detected that this prediction might be too large or speculative. Please review it and think if we should keep it or generate a more focused prediction. Examples of more focused predictions: - Predicting a function outline but not its body. - Predicting only the first logical step and not speculating about further steps.\n            In general, the smaller the prediction you make, the higher the chance it will be correct.'
	}
	if issues.len == 0 { return none }
	mut feedback := 'No human quality assessment is available, but automated scoring flagged potential issues:\n\n'
	for issue in issues { feedback += '- ${issue}\n' }
	feedback += '\nRemember: if the previous prediction was actually correct, output `KEEP_PREVIOUS`. If no edits should be made at all and you are unsure how to improve it, output `NO_EDITS`.'
	return feedback
}

pub fn build_repair_message(example &Example, host &Host) !string {
	if example.predictions.len == 0 { return error('no predictions available') }
	actual := example.predictions[0].actual_patch or { return error('no actual_patch available (run predict first)') }
	feedback := build_qa_feedback(example) or { build_score_feedback(example) or {
		return error('no quality feedback available (need either QA results or computed scores)')
	} }
	word_diff := predictionworddiff.unified_to_word_diff(&actual)
	tokens := patchmetrics.count_patch_token_changes(&actual)
	mut info := '\n## Token Change Statistics\n\n- **Deleted tokens**: ${tokens.deleted_tokens}\n- **Inserted tokens**: ${tokens.inserted_tokens}'
	if tokens.deleted_tokens > 100 || tokens.inserted_tokens > 100 {
		info += '\n\n> **Note:** The token change count is high. Consider producing a more scoped edit that targets only the lines that truly need to change, rather than rewriting large sections.'
	}
	name := 'repair.md'
	template := host.prompt_asset(&name)
	return template.replace('{actual_patch_word_diff}', word_diff).replace('{quality_feedback}', feedback).replace('{token_change_info}', info)
}

pub fn needs_repair(example &Example, threshold u8) bool {
	if example.qa.len > 0 {
		if qa := example.qa[0].value {
			if qa.reverts_edits == ?bool(true) { return true }
			if confidence := qa.confidence { if confidence <= threshold { return true } }
			return false
		}
	}
	if example.score.len > 0 {
		if example.score[0].reversal_ratio > 0.9 { return true }
		if example.score[0].wrong_editable_region == ?bool(true) { return true }
	}
	return false
}

pub fn parse(example &Example, output &string, host &Host) !ParseResult {
	if output.contains(keep_previous) {
		if example.predictions.len == 0 { return error('no original prediction to keep') }
		original := &example.predictions[0]
		patch := if value := original.actual_patch { value.clone() } else { ''.to_owned() }
		cursor := clone_actual_cursor(original)
		return ParseResult{patch, cursor}
	}
	return host.parse_teacher(example, output)
}

fn clone_actual_cursor(prediction &ExamplePrediction) ?ActualCursor {
	if cursor := prediction.actual_cursor { return cursor.clone() }
	return none
}

pub fn has_successful_repair(example &Example) bool {
	for index in 0 .. example.predictions.len {
		prediction := &example.predictions[index]
		if prediction.provider == .repair && prediction.actual_patch != none { return true }
	}
	return false
}

fn collect_response(backend BatchProvider, response &GenerationResponse) string {
	mut output := ''.to_owned()
	if backend == .anthropic {
		for part in response.anthropic_content { if part.kind == .text { output += part.text } }
	} else {
		for choice in response.openai_choices {
			if choice.role != .assistant { continue }
			if content := choice.content {
				if content.kind == .plain { output += content.plain }
				else { for part in content.parts { if part.kind == .text { output += part.text } } }
			}
		}
	}
	return output
}

fn teacher_prompt_input(example &Example) !string {
	prompt := example.prompt or { return error('prompt missing (run format_prompt first)') }
	return prompt.input.clone()
}

pub fn (mut runtime Runtime) run_repair(mut example Example, args &RepairArgs, group &NativeResource, mut host Host) ! {
	run_repair_with_runtime(mut runtime, mut example, args, group, mut host)!
}

fn run_repair_with_runtime(mut runtime Runtime, mut example Example, args &RepairArgs, group &NativeResource, mut host Host) ! {
	if has_successful_repair(&example) || !needs_repair(&example, args.confidence_threshold) { return }
	host.run_parse_output(mut example) or { return error('Failed to execute run_parse_output: ${err}') }
	if example.prompt_inputs == none { return error('prompt_inputs missing (run context retrieval first)') }
	if example.predictions.len == 0 { return error('no predictions available (run predict first)') }
	prompt_input := teacher_prompt_input(&example)!
	teacher_response := example.predictions[0].actual_output.clone()
	if teacher_response.len == 0 { return error('teacher response is empty (run predict first)') }
	progress := host.start_repair(group)
	model := model_for_backend(args.backend)
	message := build_repair_message(&example, &host) or { return error('Failed to build repair message: ${err}') }
	status := 'generating'
	host.set_substatus(&progress, &status)
	client := runtime.client(args.backend, args.no_batch, mut host)
	request := GenerationRequest{model: model, messages: [
		RequestMessage{role: .user, text: prompt_input},
		RequestMessage{role: .assistant, text: teacher_response},
		RequestMessage{role: .user, text: message},
	]}
	generation := host.generate(client.get(), args.backend, request)!
	if response := generation.response {
		output := collect_response(args.backend, &response)
		mut patch := ?string(none)
		mut cursor := ?ActualCursor(none)
		mut parse_error := ?string(none)
		if parsed := parse(&example, &output, &host) {
			patch = parsed.patch.clone()
			if position := parsed.cursor { cursor = position.clone() }
		} else { parse_error = 'Failed to parse repair response: ${err}' }
		example.predictions << ExamplePrediction{actual_patch: patch, actual_output: output,
			actual_cursor: cursor, error: parse_error, provider: .repair}
	}
}

pub fn (mut runtime Runtime) sync_batches(args &RepairArgs, mut host Host) ! {
	sync_batches_with_runtime(mut runtime, args, mut host)!
}

fn sync_batches_with_runtime(mut runtime Runtime, args &RepairArgs, mut host Host) ! {
	if args.no_batch { return }
	client := runtime.client(args.backend, false, mut host)
	host.sync_client_batches(client.get(), args.backend)!
}

fn reprocess_name(examples &[]Example, index int, threshold u8) ?string {
	example := &(*examples)[index]
	if has_successful_repair(example) || !needs_repair(example, threshold) { return none }
	return example.spec.name.clone()
}

pub fn (mut runtime Runtime) reprocess_after_batch_wait(mut examples []Example, args &RepairArgs, mut host Host) ! {
	reprocess_with_runtime(mut runtime, mut examples, args, mut host)!
}

fn reprocess_with_runtime(mut runtime Runtime, mut examples []Example, args &RepairArgs, mut host Host) ! {
	mut reprocessed := 0
	for index in 0 .. examples.len {
		name := reprocess_name(&examples, index, args.confidence_threshold) or { continue }
		group := host.start_group(&name)
		runtime.run_repair(mut examples[index], args, &group, mut host)!
		reprocessed++
	}
	if reprocessed > 0 {
		message := 'Reprocessed ${reprocessed} example(s) with batch results\n'
		host.stderr(&message)
	}
}

pub fn (mut runtime Runtime) wait_for_batches(args &RepairArgs, mut host Host) ! {
	wait_with_runtime(mut runtime, args, mut host)!
}

fn wait_with_runtime(mut runtime Runtime, args &RepairArgs, mut host Host) ! {
	if args.no_batch { return }
	for {
		pending := runtime.pending_batch_count(args, mut host)!
		if pending == 0 { break }
		message := 'Waiting for ${pending} pending repair batch request(s) to complete... (polling every 30s)\n'
		host.stderr(&message)
		host.sleep_seconds(30)
		runtime.sync_batches(args, mut host)!
	}
}

pub fn (mut runtime Runtime) pending_batch_count(args &RepairArgs, mut host Host) !u64 {
	return pending_count_with_runtime(mut runtime, args, mut host)
}

fn pending_count_with_runtime(mut runtime Runtime, args &RepairArgs, mut host Host) !u64 {
	client := runtime.client(args.backend, false, mut host)
	return host.pending_client_batches(client.get(), args.backend)
}
