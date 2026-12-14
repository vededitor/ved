module predictionscorecli

import modules.agent.edit_prediction.predictionmetrics
import strings
import math
import os
import json2

pub type SummaryJson = predictionmetrics.SummaryJson

pub fn percentile(sorted_values &[]uint, p uint) uint {
	if sorted_values.len == 0 { return 0 }
	index := int(math.round(f64(p) / 100.0 * f64(sorted_values.len - 1)))
	return (*sorted_values)[if index < sorted_values.len { index } else { sorted_values.len - 1 }]
}

pub fn sorted_token_counts(inserted_tokens []uint, deleted_tokens []uint) ([]uint, []uint, []uint) {
	// Sum before sorting so each total comes from one prediction.
	mut total := []uint{}
	for index in 0 .. int(math.min(inserted_tokens.len, deleted_tokens.len)) {
		total << inserted_tokens[index] + deleted_tokens[index]
	}
	mut inserted := inserted_tokens.clone()
	mut deleted := deleted_tokens.clone()
	inserted.sort()
	deleted.sort()
	total.sort()
	return inserted, deleted, total
}

pub fn truncate_name(name &string, max_len int) string {
	if name.len <= max_len { return name.clone() }
	assert max_len >= 3
	end := max_len - 3
	// Rust string slices reject a boundary inside a UTF-8 code point.
	assert end == 0 || end == name.len || ((*name)[end] & 0xc0) != 0x80
	return (*name)[..end] + '...'
}

pub fn compute_summary(examples &[]Example, options &ContextOptions, services &ScoringServices) predictionmetrics.SummaryJson {
	mut inputs := []predictionmetrics.PredictionSummaryInput{}
	for example in *examples {
		bytes := retrieved_context_bytes(&example, options, services)
		for index, score in example.score {
			qa := if index < example.qa.len {
				example.qa[index]
			} else {
				?predictionmetrics.QaSummaryData(none)
			}
			// Count context once per example, even when it has several predictions.
			context_bytes := if index == 0 { bytes } else { ?uint(none) }
			inputs << predictionmetrics.summary_input(&score, qa, context_bytes)
		}
	}
	return predictionmetrics.compute_summary(inputs)
}

pub fn write_summary_json(examples &[]Example, path &string, options &ContextOptions, services &ScoringServices) ! {
	summary := compute_summary(examples, options, services)
	mut file := os.create(*path) or { return error('Failed to create summary JSON file: ${*path}: ${err.msg()}') }
	defer { file.close() }
	encoded := summary.encode_json()
	value := json2.decode[json2.Any](encoded) or { return error('Failed to write summary JSON to: ${*path}: ${err.msg()}') }
	pretty := json2.encode(value, prettify: true)
	file.write_string(pretty) or { return error('Failed to write summary JSON to: ${*path}: ${err.msg()}') }
	eprintln('Wrote summary JSON to: ${*path}')
}

fn table_row(values []string, widths []int) string {
	mut cells := []string{}
	for index, value in values {
		width := if index < widths.len { widths[index] } else { 0 }
		padding := ' '.repeat(int(math.max(0, width - value.runes().len)))
		cells << if index == 0 { value + padding } else { padding + value }
	}
	return cells.join(' ')
}

fn format_rate(value ?f32, precision int) string {
	if rate := value {
		percent := rate * 100.0
		return match precision {
			0 { '${percent:.0f}%' }
			1 { '${percent:.1f}%' }
			else { '${percent:.2f}%' }
		}
	}
	return '-'
}

fn percentage(value f64) string { return '${value * 100.0:.1f}%' }

fn qa_columns(example &Example, index int) (string, string) {
	mut reverts := '-'.to_owned()
	mut confidence := '-'.to_owned()
	if index < example.qa.len {
		if qa := example.qa[index] {
			if value := qa.reverts_edits {
				reverts = if value { 'yes'.to_owned() } else { 'no'.to_owned() }
			}
			if value := qa.confidence { confidence = value.str() }
		}
	}
	return reverts, confidence
}

fn cursor_column(score &predictionmetrics.PredictionScore) string {
	if exact := score.cursor_exact_match {
		if exact { return '✓' }
		if distance := score.cursor_distance { return '±${distance}' }
		return '✗'
	}
	return '-'
}

fn skipped_notice(printed int, skipped int) string {
	if skipped == 0 { return '' }
	label := '... and ${skipped} more'
	return table_row([label], [40]) + ' (use --verbose to see all ${printed + skipped} examples)\n'
}

// Print one "P/R/F1 avg + pooled TP/FP/FN" summary line, or nothing when
// the metric was never evaluated.
pub fn print_prf_line(label &string, examples ?uint, precision ?f64, recall ?f64, f1 ?f64, true_positives ?uint, false_positives ?uint, false_negatives ?uint) {
	print(prf_line_text(label, examples, precision, recall, f1, true_positives, false_positives, false_negatives))
}

fn prf_line_text(label &string, examples ?uint, precision ?f64, recall ?f64, f1 ?f64, true_positives ?uint, false_positives ?uint, false_negatives ?uint) string {
	count := examples or { return '' }
	p := precision or { return '' }
	r := recall or { return '' }
	f := f1 or { return '' }
	tp := true_positives or { return '' }
	fp := false_positives or { return '' }
	missing := false_negatives or { return '' }
	return '${*label}: P=${p * 100.0:.1f}%, R=${r * 100.0:.1f}%, F1=${f * 100.0:.1f}% avg (${count} evaluated, TP=${tp}, FP=${fp}, FN=${missing})\n'
}

fn summary_prf_lines(summary &predictionmetrics.SummaryJson) string {
	mut output := strings.new_builder(512)
	labels := ['Editable context lines', 'Editable context files', 'Jump location lines',
		'Jump location files']
	output.write_string(prf_line_text(&labels[0], summary.editable_context_examples, summary.avg_editable_context_lines_precision, summary.avg_editable_context_lines_recall, summary.avg_editable_context_lines_f1, summary.editable_context_lines_tp, summary.editable_context_lines_fp, summary.editable_context_lines_fn))
	output.write_string(prf_line_text(&labels[1], summary.editable_context_examples, summary.avg_editable_context_files_precision, summary.avg_editable_context_files_recall, summary.avg_editable_context_files_f1, summary.editable_context_files_tp, summary.editable_context_files_fp, summary.editable_context_files_fn))
	output.write_string(prf_line_text(&labels[2], summary.jump_location_examples, summary.avg_jump_location_lines_precision, summary.avg_jump_location_lines_recall, summary.avg_jump_location_lines_f1, summary.jump_location_lines_tp, summary.jump_location_lines_fp, summary.jump_location_lines_fn))
	output.write_string(prf_line_text(&labels[3], summary.jump_location_examples, summary.avg_jump_location_files_precision, summary.avg_jump_location_files_recall, summary.avg_jump_location_files_f1, summary.jump_location_files_tp, summary.jump_location_files_fp, summary.jump_location_files_fn))
	return output.str()
}

fn context_size_line(summary &predictionmetrics.SummaryJson) string {
	if average := summary.avg_retrieved_context_bytes {
		if count := summary.retrieved_context_examples {
			return 'Retrieved context size: ${average:.0f} bytes avg (${count} examples)\n'
		}
	}
	return ''
}

pub fn print_report(examples &[]Example, verbose bool, context_only bool, options &ContextOptions, services &ScoringServices) {
	print(report_text(examples, verbose, context_only, options, services))
}

pub fn report_text(examples &[]Example, verbose bool, context_only bool, options &ContextOptions, services &ScoringServices) string {
	if context_only { return context_coverage_report_text(examples, verbose, options, services) }
	separator := '─'.repeat(101)
	widths := [40, 8, 5, 7, 7, 7, 7, 6, 5]
	mut output := strings.new_builder(4096)
	output.writeln(separator.clone())
	output.writeln(table_row(['Example', 'DeltaChrF', 'Brace', 'F1', 'Revert', 'QaRev', 'QaConf',
		'Cursor', 'WrgER'], widths.clone()))
	output.writeln(separator.clone())
	mut inserted := []uint{}
	mut deleted := []uint{}
	mut with_patch := 0
	mut printed := 0
	mut skipped := 0
	for example in *examples {
		for index, score in example.score {
			exact := score.exact_lines_counts()
			// Get QA results for this prediction if available.
			qa_reverts, qa_confidence := qa_columns(&example, index)
			// Format wrong editable region metric.
			wrong := if score.wrong_editable_region or { false } {
				'✗'.to_owned()
			} else {
				''.to_owned()
			}
			// Format cursor metric.
			cursor := cursor_column(&score)
			if verbose || printed < 20 {
				output.writeln(table_row([truncate_name(&example.spec.name, 40),
					'${score.delta_chr_f:.2f}', score.braces_disbalance.str(), percentage(exact.f1()),
					percentage(score.reversal_ratio), qa_reverts.clone(), qa_confidence.clone(),
					cursor.clone(), wrong.clone()], widths.clone()))
				printed++
			} else {
				skipped++
			}
			// Token change percentiles need the raw per-prediction values, so
			// they are collected here rather than in `compute_summary`.
			if index < example.predictions.len {
				if patch := example.predictions[index].actual_patch {
					if patch.len > 0 {
						with_patch++
						inserted << score.inserted_tokens
						deleted << score.deleted_tokens
					}
				}
			}
		}
	}
	output.write_string(skipped_notice(printed, skipped))
	output.writeln(separator.clone())
	summary := compute_summary(examples, options, services)
	if summary.total_examples > 0 {
		confidence := if value := summary.qa_avg_confidence {
			'${value:.1f}'
		} else {
			'-'.to_owned()
		}
		output.writeln(table_row(['TOTAL / AVERAGE', '${summary.avg_delta_chr_f:.2f}',
			'${summary.avg_braces_disbalance:.1f}', percentage(summary.exact_lines_f1),
			percentage(summary.avg_reversal_ratio), format_rate(summary.qa_avg_reverts_edits, 1),
			confidence, format_rate(summary.cursor_exact_match_rate, 0),
			format_rate(summary.wrong_editable_region_rate, 2)], widths.clone()))
		output.writeln(separator.clone())
		output.writeln('Delta chrF (β=${summary.delta_chr_f_beta:.1f}): TP=${summary.delta_chr_f_true_positives}, FP=${summary.delta_chr_f_false_positives}, FN=${summary.delta_chr_f_false_negatives}, P=${summary.delta_chr_f_precision * 100.0:.1f}%, R=${summary.delta_chr_f_recall * 100.0:.1f}%')
		if distance := summary.cursor_avg_distance {
			matches := summary.cursor_exact_matches or { 0 }
			evaluated := summary.cursor_total_evaluated or { 0 }
			rate := summary.cursor_exact_match_rate or { 0 }
			output.writeln('Cursor: ${matches}/${evaluated} exact matches (${rate * 100.0:.0f}%), avg distance: ${distance:.1f} bytes')
		}
		if count := summary.isolated_whitespace_count {
			if rate := summary.isolated_whitespace_rate {
				output.writeln('Isolated whitespace changes: ${count}/${summary.total_examples} (${rate * 100.0:.1f}%)')
			}
		}
		if rate := summary.avg_kept_rate {
			if evaluated := summary.kept_rate_examples {
				kept := summary.total_kept_chars or { 0 }
				correct := summary.total_correctly_deleted_chars or { 0 }
				discarded := summary.total_discarded_chars or { 0 }
				output.writeln('Kept rate: ${rate * 100.0:.1f}% avg (${evaluated} evaluated, kept chars: ${kept}, correctly deleted chars: ${correct}, discarded chars: ${discarded})')
			}
		}
		if rate := summary.avg_recall_rate {
			if evaluated := summary.recall_rate_examples {
				output.writeln('Recall rate: ${rate * 100.0:.1f}% avg (${evaluated} evaluated)')
			}
		}
		output.write_string(context_size_line(&summary))
		output.write_string(summary_prf_lines(&summary))
		// Print token change percentile summary (only for predictions with a patch).
		if inserted.len > 0 {
			inserted_sorted, deleted_sorted, total := sorted_token_counts(inserted.clone(), deleted.clone())
			rate := f32(with_patch) / f32(summary.total_examples) * 100.0
			output.writeln('')
			output.writeln('Token changes (${with_patch}/${summary.total_examples} predictions produced a patch, ${rate:.1f}% — table includes only those)')
			output.writeln(table_row(['', 'p25', 'p50', 'p75', 'p90', 'p99'], [20, 8, 8, 8, 8,
				8]))
			output.writeln(separator.clone())
			output.writeln(token_percentile_row('Inserted tokens', &inserted_sorted))
			output.writeln(token_percentile_row('Deleted tokens', &deleted_sorted))
			output.writeln(token_percentile_row('Total tokens', &total))
		}
	}
	output.write_string('\n\n')
	return output.str()
}

fn token_percentile_row(label string, values &[]uint) string {
	return table_row([label, percentile(values, 25).str(), percentile(values, 50).str(),
		percentile(values, 75).str(), percentile(values, 90).str(), percentile(values, 99).str()], [
		20,
		8,
		8,
		8,
		8,
		8,
	])
}

pub fn print_context_coverage_report(examples &[]Example, verbose bool, options &ContextOptions, services &ScoringServices) {
	print(context_coverage_report_text(examples, verbose, options, services))
}

fn coverage_row(name string, coverage &predictionmetrics.LineFileClassification) string {
	return table_row([name, percentage(coverage.lines_precision), percentage(coverage.lines_recall),
		percentage(coverage.lines_f1), coverage.lines_tp.str(), coverage.lines_fp.str(),
		coverage.lines_fn.str(), percentage(coverage.files_precision),
		percentage(coverage.files_recall), percentage(coverage.files_f1), coverage.files_tp.str(),
		coverage.files_fp.str(), coverage.files_fn.str()], [40, 6, 6, 6, 5, 5, 5, 6, 6, 6, 5, 5,
		5])
}

pub fn context_coverage_report_text(examples &[]Example, verbose bool, options &ContextOptions, services &ScoringServices) string {
	separator := '─'.repeat(120)
	mut output := strings.new_builder(4096)
	output.writeln(separator.clone())
	output.writeln(table_row(['Example', 'LineP', 'LineR', 'LineF1', 'LTP', 'LFP', 'LFN', 'FileP',
		'FileR', 'FileF1', 'FTP', 'FFP', 'FFN'], [40, 6, 6, 6, 5, 5, 5, 6, 6, 6, 5, 5, 5]))
	output.writeln(separator.clone())
	mut printed := 0
	mut skipped := 0
	for example in *examples {
		for score in example.score {
			if coverage := score.editable_context_coverage {
				if verbose || printed < 20 {
					output.writeln(coverage_row(truncate_name(&example.spec.name, 40), &coverage))
					printed++
				} else {
					skipped++
				}
			}
		}
	}
	output.write_string(skipped_notice(printed, skipped))
	output.writeln(separator.clone())
	summary := compute_summary(examples, options, services)
	if evaluated := summary.editable_context_examples {
		coverage := predictionmetrics.LineFileClassification{
			lines_precision: summary.avg_editable_context_lines_precision or { 0 }
			lines_recall:    summary.avg_editable_context_lines_recall or { 0 }
			lines_f1:        summary.avg_editable_context_lines_f1 or { 0 }
			lines_tp:        summary.editable_context_lines_tp or { 0 }
			lines_fp:        summary.editable_context_lines_fp or { 0 }
			lines_fn:        summary.editable_context_lines_fn or { 0 }
			files_precision: summary.avg_editable_context_files_precision or { 0 }
			files_recall:    summary.avg_editable_context_files_recall or { 0 }
			files_f1:        summary.avg_editable_context_files_f1 or { 0 }
			files_tp:        summary.editable_context_files_tp or { 0 }
			files_fp:        summary.editable_context_files_fp or { 0 }
			files_fn:        summary.editable_context_files_fn or { 0 }
		}
		output.writeln(coverage_row('TOTAL / AVERAGE', &coverage))
		output.writeln(separator.clone())
		output.writeln('Evaluated editable context coverage for ${evaluated} examples')
		output.write_string(context_size_line(&summary))
	}
	output.write_string('\n\n')
	return output.str()
}
