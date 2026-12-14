module predictionmetricscli

import modules.agent.edit_prediction.keptrate
import math
import modules.agent.edit_prediction.patchmetrics
import modules.agent.edit_prediction.predictionjumps
import strings

pub struct EvaluationReport {
pub:
	base                        string
	expected                    string
	actual                      string
	kept_rate                   keptrate.KeptRateResult
	exact_lines                 patchmetrics.ClassificationMetrics
	delta_chr_f                 patchmetrics.DeltaChrFMetrics
	expected_changed_lines      int
	actual_changed_lines        int
	token_changes               patchmetrics.TokenChangeCounts
	isolated_whitespace_changes bool
	editable_region_correct     bool
	expected_braces_disbalance  int
	actual_braces_disbalance    int
	editable_context_coverage   predictionjumps.EditableContextCoverage
}

pub fn new_report(base string, expected_patch string, actual_patch string, expected string, actual string, context &[]predictionjumps.Excerpt) EvaluationReport {
	engine := keptrate.Engine{ tokenize: patchmetrics.tokenize }
	kept_rate := engine.compute_kept_rate(&base, &actual, &expected)
	exact_lines := patchmetrics.exact_lines_match(&expected_patch, &actual_patch)
	delta_chr_f := patchmetrics.delta_chr_f(&base, &expected, &actual)
	expected_counts := patchmetrics.extract_changed_lines_from_diff(&expected_patch)
	actual_counts := patchmetrics.extract_changed_lines_from_diff(&actual_patch)
	mut expected_changed_lines := 0
	mut actual_changed_lines := 0
	for _, count in expected_counts.entries { expected_changed_lines += count }
	for _, count in actual_counts.entries { actual_changed_lines += count }
	token_changes := patchmetrics.count_patch_token_changes(&actual_patch)
	isolated := patchmetrics.has_isolated_whitespace_changes(&actual_patch, none)
	correct := patchmetrics.is_editable_region_correct(&actual_patch)
	expected_braces := patchmetrics.braces_disbalance(&expected)
	actual_braces := patchmetrics.braces_disbalance(&actual)
	coverage := predictionjumps.editable_context_coverage(&expected_patch, context)
	return EvaluationReport{ base: base, expected: expected, actual: actual, kept_rate: kept_rate, exact_lines: exact_lines, delta_chr_f: delta_chr_f, expected_changed_lines: expected_changed_lines, actual_changed_lines: actual_changed_lines, token_changes: token_changes, isolated_whitespace_changes: isolated, editable_region_correct: correct, expected_braces_disbalance: expected_braces, actual_braces_disbalance: actual_braces, editable_context_coverage: coverage }
}

pub fn print_report(report &EvaluationReport) string {
	mut out := strings.new_builder(2048)
	out.writeln('Metrics\n=======')
	out.writeln('kept_rate: ${report.kept_rate.kept_rate:.6f}')
	out.writeln('kept_rate_recall: ${report.kept_rate.recall_rate:.6f}')
	out.writeln('delta_chr_f: ${report.delta_chr_f.score:.6f}')
	out.writeln('delta_chr_f_precision: ${report.delta_chr_f.precision:.6f}')
	out.writeln('delta_chr_f_recall: ${report.delta_chr_f.recall:.6f}')
	out.writeln('delta_chr_f_beta: ${report.delta_chr_f.beta:.6f}\n')
	out.writeln('Exact line match\n----------------')
	out.writeln('true_positives: ${report.exact_lines.true_positives}')
	out.writeln('false_positives: ${report.exact_lines.false_positives}')
	out.writeln('false_negatives: ${report.exact_lines.false_negatives}')
	out.writeln('precision: ${report.exact_lines.precision():.6f}')
	out.writeln('recall: ${report.exact_lines.recall():.6f}')
	out.writeln('f1: ${report.exact_lines.f1():.6f}')
	out.writeln('expected_changed_lines: ${report.expected_changed_lines}')
	out.writeln('actual_changed_lines: ${report.actual_changed_lines}\n')
	out.writeln('Patch structure\n---------------')
	out.writeln('inserted_tokens: ${report.token_changes.inserted_tokens}')
	out.writeln('deleted_tokens: ${report.token_changes.deleted_tokens}')
	out.writeln('isolated_whitespace_changes: ${report.isolated_whitespace_changes}')
	out.writeln('editable_region_correct: ${report.editable_region_correct}\n')
	out.writeln('Final text checks\n-----------------')
	out.writeln('expected_braces_disbalance: ${report.expected_braces_disbalance}')
	out.writeln('actual_braces_disbalance: ${report.actual_braces_disbalance}\n')
	out.writeln('Kept-rate breakdown\n-------------------')
	out.writeln('candidate_new_chars: ${report.kept_rate.candidate_new_chars}')
	out.writeln('reference_new_chars: ${report.kept_rate.reference_new_chars}')
	out.writeln('candidate_deleted_chars: ${report.kept_rate.candidate_deleted_chars}')
	out.writeln('reference_deleted_chars: ${report.kept_rate.reference_deleted_chars}')
	out.writeln('kept_chars: ${report.kept_rate.kept_chars}')
	out.writeln('correctly_deleted_chars: ${report.kept_rate.correctly_deleted_chars}')
	out.writeln('discarded_chars: ${report.kept_rate.discarded_chars}')
	out.writeln('context_chars: ${report.kept_rate.context_chars}\n')
	out.write_string(print_kept_rate_explanation(&report.base, &report.actual, &report.expected))
	out.writeln('Jumps metrics\n-------------')
	c := report.editable_context_coverage
	out.writeln('Editable context lines: P=${math.round(c.lines_precision * 100):.0f}%, R=${math.round(c.lines_recall * 100):.0f}%, F1=${math.round(c.lines_f1 * 100):.0f}% (tp: ${c.lines_tp}, fp: ${c.lines_fp}, fn: ${c.lines_fn})')
	out.writeln('Editable context files: P=${math.round(c.files_precision * 100):.0f}%, R=${math.round(c.files_recall * 100):.0f}%, F1=${math.round(c.files_f1 * 100):.0f}% (tp: ${c.files_tp}, fp: ${c.files_fp}, fn: ${c.files_fn})')
	return out.str()
}

pub fn print_kept_rate_explanation(base &string, actual &string, expected &string) string {
	engine := keptrate.Engine{ tokenize: patchmetrics.tokenize }
	annotated := engine.annotate_kept_rate_tokens(base, actual, expected)
	return 'Kept-rate explanation\n---------------------\nLegend: context = default, kept = green background, discarded = red background\n\nActual final text with token annotations:\n' + render_annotated_tokens(&annotated) + '\n\n'
}

pub fn render_annotated_tokens(tokens &[]keptrate.AnnotatedToken) string {
	mut rendered := strings.new_builder(128)
	for token in tokens {
		style := match token.annotation {
			.context { '' }
			.kept { '\x1b[30;42m' }
			.discarded { '\x1b[30;41m' }
		}
		if style.len > 0 { rendered.write_string(style) }
		rendered.write_string(visualize_whitespace(&token.token))
		if style.len > 0 { rendered.write_string('\x1b[0m') }
	}
	return rendered.str()
}

pub fn visualize_whitespace(token &string) string {
	mut rendered := strings.new_builder(token.len)
	for ch in token.runes() {
		match ch {
			` ` { rendered.write_string('·') }
			`\t` { rendered.write_string('⇥') }
			`\n` { rendered.write_string('↵\n') }
			else { rendered.write_string(ch.str()) }
		}
	}
	return rendered.str()
}
