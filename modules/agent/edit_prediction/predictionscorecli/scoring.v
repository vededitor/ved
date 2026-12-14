module predictionscorecli

import modules.agent.edit_prediction.predictionmetrics
import math

pub fn filtered_related_files(related_files &[]RelatedFile, options &ContextOptions) []RelatedFile {
	sources := options.source_filter or { return related_files.clone() }
	mut result := []RelatedFile{}
	for file in *related_files {
		mut excerpts := []RelatedExcerpt{}
		for excerpt in file.excerpts {
			if excerpt.context_source in sources { excerpts << excerpt.clone() }
		}
		if excerpts.len > 0 {
			result << RelatedFile{ path: file.path.clone(), max_row: file.max_row, excerpts: excerpts, in_open_source_repo: file.in_open_source_repo }
		}
	}
	return result
}

pub fn context_excerpts(_ &Example, inputs &PromptInputs, options &ContextOptions, services &ScoringServices) []Excerpt {
	mut context := []Excerpt{}
	if row := inputs.excerpt_start_row {
		lines := rust_line_count(&inputs.cursor_excerpt)
		end := u64(row) + u64(lines)
		context << Excerpt{
			path:      inputs.cursor_path.clone()
			start_row: row
			end_row:   if end > u64(0xffffffff) {
				u32(0xffffffff)
			} else {
				u32(end)
			}
			content:   inputs.cursor_excerpt.clone()
		}
	}
	if files := inputs.related_files {
		filtered := filtered_related_files(&files, options)
		selected := if max_bytes := options.byte_limit {
			services.limit_context(&filtered, max_bytes)
		} else {
			filtered.clone()
		}
		for file in selected {
			// The first path component is the project name, absent from expected patches.
			components := file.path.replace('\\', '/').split('/')
			path := if components.len > 0 { components[1..].join('/') } else { ''.to_owned() }
			for excerpt in file.excerpts {
				context << Excerpt{ path: path.clone(), start_row: excerpt.start_row, end_row: excerpt.end_row, content: excerpt.text.clone() }
			}
		}
	}
	return context
}

pub fn retrieved_context_bytes(example &Example, options &ContextOptions, services &ScoringServices) ?uint {
	inputs := example.prompt_inputs or { return none }
	files := inputs.related_files or { return none }
	filtered := filtered_related_files(&files, options)
	selected := if max_bytes := options.byte_limit {
		services.limit_context(&filtered, max_bytes)
	} else {
		filtered.clone()
	}
	mut bytes := uint(0)
	for file in selected {
		for excerpt in file.excerpts { bytes += uint(excerpt.text.len) }
	}
	return bytes
}

pub fn run_scoring(mut example Example, args &PredictArgs, services &ScoringServices, allow_missing bool, options &ContextOptions) ! {
	if !(allow_missing && args.provider == none && example.predictions.len == 0) {
		services.run_prediction(mut example, args)!
	}
	status := 'computing metrics'
	services.progress(&status)
	// The background task receives an owned snapshot, as the Rust async move block.
	worker := spawn score_snapshot(example.clone(), services.clone(), allow_missing, options.clone())
	example.score = worker.wait()!
}

pub fn score_snapshot(scoring_example Example, services ScoringServices, allow_missing bool, options ContextOptions) ![]predictionmetrics.PredictionScore {
	inputs := scoring_example.prompt_inputs or { return error('prompt_inputs is required for scoring - run prediction first or ensure JSON includes prompt_inputs') }
	mut old_region := ?string(none)
	if prompt := scoring_example.prompt {
		if prompt.provider in [.teacher, .teacher_non_batching] {
			editable := services.extract_editable_region(&prompt.input)!
			old_region = editable.replace(teacher_cursor_marker, '')
		}
	}
	context := context_excerpts(&scoring_example, &inputs, &options, &services)
	expected := services.prepare_expected(&scoring_example.spec.expected, &inputs.cursor_excerpt, old_region) or {
		if context.len == 0 {
			return error('Expected patch did not apply for ${scoring_example.spec.name}: ${err.msg()}')
		}
		mut fallback := []PreparedPatch{}
		for patch in scoring_example.spec.expected {
			fallback << PreparedPatch{ patch: patch.patch.clone(), text: inputs.cursor_excerpt.clone(), cursor_offset: patch.cursor_offset }
		}
		fallback
	}
	mut scores := []predictionmetrics.PredictionScore{}
	if allow_missing && scoring_example.predictions.len == 0 {
		request := ScoringInput{ original_text: inputs.cursor_excerpt.clone(), expected_patches: expected.clone(), edit_history: inputs.events.clone(), excerpt_start_row: inputs.excerpt_start_row, cursor_path: scoring_example.spec.cursor_path.clone(), context: context.clone() }
		scores << services.score_prediction(&request)
	}
	for prediction in scoring_example.predictions {
		mut actual_patch := ?string(none)
		if patch := prediction.actual_patch {
			actual_patch = patch.clone()
		} else {
			if parsed := services.parse_prediction(&scoring_example, &prediction.actual_output, &prediction.provider) {
				actual_patch = parsed.clone()
			}
		}
		request := ScoringInput{ original_text: inputs.cursor_excerpt.clone(), expected_patches: expected.clone(), actual_patch: actual_patch, actual_cursor: prediction.actual_cursor, edit_history: inputs.events.clone(), excerpt_start_row: inputs.excerpt_start_row, cursor_path: scoring_example.spec.cursor_path.clone(), cumulative_logprob: prediction.cumulative_logprob, avg_logprob: prediction.avg_logprob, context: context.clone() }
		scores << services.score_prediction(&request)
	}
	return scores
}

pub fn run_context_coverage_scoring(mut example Example, services &ScoringServices, options &ContextOptions) ! {
	status := 'computing context coverage'
	services.progress(&status)
	inputs := example.prompt_inputs or { return error('prompt_inputs is required for context coverage scoring') }
	context := context_excerpts(example, &inputs, options, services)
	mut best := predictionmetrics.LineFileClassification{}
	mut evaluated := false
	for expected in example.spec.expected {
		candidate := services.coverage(&expected.patch, &context)
		// The source orders by line F1 first, then file F1, using total float order.
		if !evaluated || total_compare(candidate.lines_f1, best.lines_f1) > 0 || (total_compare(candidate.lines_f1, best.lines_f1) == 0 && total_compare(candidate.files_f1, best.files_f1) >= 0) {
			best = candidate.clone()
			evaluated = true
		}
	}
	coverage := if evaluated {
		?predictionmetrics.LineFileClassification(best.clone())
	} else {
		?predictionmetrics.LineFileClassification(none)
	}
	example.score = [predictionmetrics.PredictionScore{ editable_context_coverage: coverage }]
}

fn total_compare(left f64, right f64) int {
	// Float total-order maps negative encodings in reverse and positive encodings
	// forward, including signed zeros, infinities and NaNs.
	mut a := i64(math.f64_bits(left))
	mut b := i64(math.f64_bits(right))
	a ^= i64(u64(a >> 63) >> 1)
	b ^= i64(u64(b >> 63) >> 1)
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn rust_line_count(text &string) int {
	if text.len == 0 { return 0 }
	mut count := text.count('\n')
	if !text.ends_with('\n') { count++ }
	return count
}
