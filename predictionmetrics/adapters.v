// SPDX-License-Identifier: GPL-3.0-or-later
module predictionmetrics

// Typed sibling boundaries for prediction_score, jumps and patch_metrics.
// These expose the upstream data and count operations used by summary.rs.
// Computing scores from patches remains the responsibility of those modules.
pub struct ClassificationMetrics implements Owned, IClone {
pub mut:
	true_positives uint
	false_positives uint
	false_negatives uint
}

pub fn (mut counts ClassificationMetrics) accumulate(other &ClassificationMetrics) {
	counts.true_positives += other.true_positives
	counts.false_positives += other.false_positives
	counts.false_negatives += other.false_negatives
}

pub fn (counts &ClassificationMetrics) precision() f64 {
	denominator := counts.true_positives + counts.false_positives
	return if denominator == 0 { 0.0 } else { f64(counts.true_positives) / f64(denominator) }
}

pub fn (counts &ClassificationMetrics) recall() f64 {
	denominator := counts.true_positives + counts.false_negatives
	return if denominator == 0 { 0.0 } else { f64(counts.true_positives) / f64(denominator) }
}

pub fn (counts &ClassificationMetrics) f1() f64 {
	precision := counts.precision()
	recall := counts.recall()
	return if precision + recall == 0 { 0.0 } else { 2.0 * precision * recall / (precision + recall) }
}

pub struct LineFileClassification implements Owned, IClone {
pub:
	lines_tp uint
	lines_fp uint
	lines_fn uint
	lines_precision f64
	lines_recall f64
	lines_f1 f64
	files_tp uint
	files_fp uint
	files_fn uint
	files_precision f64
	files_recall f64
	files_f1 f64
}

pub fn (classification &LineFileClassification) lines_counts() ClassificationMetrics {
	return ClassificationMetrics{
		true_positives: classification.lines_tp
		false_positives: classification.lines_fp
		false_negatives: classification.lines_fn
	}
}

pub fn (classification &LineFileClassification) files_counts() ClassificationMetrics {
	return ClassificationMetrics{
		true_positives: classification.files_tp
		false_positives: classification.files_fp
		false_negatives: classification.files_fn
	}
}

pub struct PredictionScore implements Owned, IClone {
pub:
	delta_chr_f f32
	delta_chr_f_true_positives uint
	delta_chr_f_false_positives uint
	delta_chr_f_false_negatives uint
	delta_chr_f_precision f64
	delta_chr_f_recall f64
	delta_chr_f_beta f64 = 0.5
	braces_disbalance uint
	exact_lines_tp uint
	exact_lines_fp uint
	exact_lines_fn uint
	reversal_ratio f32
	cursor_distance ?uint
	cursor_exact_match ?bool
	wrong_editable_region ?bool
	has_isolated_whitespace_changes bool
	inserted_tokens uint
	deleted_tokens uint
	kept_rate ?f64
	recall_rate ?f64
	kept_chars ?uint
	correctly_deleted_chars ?uint
	discarded_chars ?uint
	cumulative_logprob ?f64
	avg_logprob ?f64
	editable_context_coverage ?LineFileClassification
	jump_location ?LineFileClassification
}

pub fn (score &PredictionScore) delta_chr_f_counts() ClassificationMetrics {
	return ClassificationMetrics{
		true_positives: score.delta_chr_f_true_positives
		false_positives: score.delta_chr_f_false_positives
		false_negatives: score.delta_chr_f_false_negatives
	}
}

pub fn (score &PredictionScore) exact_lines_counts() ClassificationMetrics {
	return ClassificationMetrics{
		true_positives: score.exact_lines_tp
		false_positives: score.exact_lines_fp
		false_negatives: score.exact_lines_fn
	}
}
