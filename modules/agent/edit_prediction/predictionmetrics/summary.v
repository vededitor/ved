// SPDX-License-Identifier: GPL-3.0-or-later
module predictionmetrics

pub fn compute_summary(predictions []PredictionSummaryInput) SummaryJson {
    mut total_scores := uint(0)
    mut delta_chr_f_sum := f32(0)
    mut reversal_ratio_sum := f32(0)
    mut braces_disbalance_sum := uint(0)
    mut total_delta_chr_f := ClassificationMetrics{}
    mut delta_chr_f_precision_sum := 0.0
    mut delta_chr_f_recall_sum := 0.0
    mut delta_chr_f_beta := 0.0
    mut total_exact_lines := ClassificationMetrics{}
    mut qa_reverts := RateAggregate{}
    mut qa_confidence := MeanAggregate{}
    mut cursor_exact := RateAggregate{}
    mut cursor_distance := MeanAggregate{}
    mut wrong_editable_region := RateAggregate{}
    mut isolated_whitespace := RateAggregate{}
    mut kept_rate := MeanAggregate{}
    mut recall_rate := MeanAggregate{}
    mut kept_chars := SumAggregate{}
    mut correctly_deleted_chars := SumAggregate{}
    mut discarded_chars := SumAggregate{}
    mut editable_context := LineFileAggregate{}
    mut jump_location := LineFileAggregate{}
    mut retrieved_context_bytes := SumAggregate{}

    for prediction in predictions {
        score := prediction.score()

        total_scores += 1
        delta_chr_f_sum += score.delta_chr_f
        reversal_ratio_sum += score.reversal_ratio
        braces_disbalance_sum += score.braces_disbalance
        delta_counts := score.delta_chr_f_counts()
        total_delta_chr_f.accumulate(&delta_counts)
        delta_chr_f_precision_sum += score.delta_chr_f_precision
        delta_chr_f_recall_sum += score.delta_chr_f_recall
        delta_chr_f_beta = score.delta_chr_f_beta
        exact_counts := score.exact_lines_counts()
        total_exact_lines.accumulate(&exact_counts)

        if qa := prediction.qa {
            if reverts := qa.reverts_edits {
                qa_reverts.add(reverts)
            }
            if confidence := qa.confidence {
                qa_confidence.add(f64(confidence))
            }
        }

        if wrong := score.wrong_editable_region {
            wrong_editable_region.add(wrong)
        }
        isolated_whitespace.add(score.has_isolated_whitespace_changes)

        if value := score.kept_rate {
            kept_rate.add(value)
        }
        if value := score.recall_rate {
            recall_rate.add(value)
        }
        if value := score.kept_chars {
            kept_chars.add(value)
        }
        if value := score.correctly_deleted_chars {
            correctly_deleted_chars.add(value)
        }
        if value := score.discarded_chars {
            discarded_chars.add(value)
        }
        if value := prediction.retrieved_context_bytes {
            retrieved_context_bytes.add(value)
        }

        if coverage := score.editable_context_coverage {
            editable_context.add(coverage)
        }
        if location := score.jump_location {
            jump_location.add(location)
        }

        if exact_match := score.cursor_exact_match {
            cursor_exact.add(exact_match)
        }
        if distance := score.cursor_distance {
            cursor_distance.add(f64(distance))
        }
    }

    return SummaryJson{
        total_examples: total_scores
        avg_delta_chr_f: if total_scores == 0 {
            0.0
        } else {
            delta_chr_f_sum / f32(total_scores)
        }
        delta_chr_f_beta: delta_chr_f_beta
        delta_chr_f_true_positives: total_delta_chr_f.true_positives
        delta_chr_f_false_positives: total_delta_chr_f.false_positives
        delta_chr_f_false_negatives: total_delta_chr_f.false_negatives
        delta_chr_f_precision: if total_scores == 0 {
            0.0
        } else {
            delta_chr_f_precision_sum / f64(total_scores)
        }
        delta_chr_f_recall: if total_scores == 0 {
            0.0
        } else {
            delta_chr_f_recall_sum / f64(total_scores)
        }
        avg_braces_disbalance: if total_scores == 0 {
            0.0
        } else {
            f32(braces_disbalance_sum) / f32(total_scores)
        }
        exact_lines_true_positives: total_exact_lines.true_positives
        exact_lines_false_positives: total_exact_lines.false_positives
        exact_lines_false_negatives: total_exact_lines.false_negatives
        exact_lines_precision: total_exact_lines.precision()
        exact_lines_recall: total_exact_lines.recall()
        exact_lines_f1: total_exact_lines.f1()
        avg_reversal_ratio: if total_scores == 0 {
            0.0
        } else {
            reversal_ratio_sum / f32(total_scores)
        }
        qa_avg_reverts_edits: qa_reverts.rate()
        qa_avg_confidence: qa_confidence.mean_f32()
        cursor_exact_match_rate: cursor_exact.rate()
        cursor_exact_matches: cursor_exact.hits()
        cursor_avg_distance: cursor_distance.mean_f32()
        cursor_total_evaluated: cursor_exact.total()
        wrong_editable_region_rate: wrong_editable_region.rate()
        isolated_whitespace_rate: isolated_whitespace.rate()
        isolated_whitespace_count: isolated_whitespace.hits()
        avg_kept_rate: kept_rate.mean()
        kept_rate_examples: kept_rate.count()
        avg_recall_rate: recall_rate.mean()
        recall_rate_examples: recall_rate.count()
        total_kept_chars: kept_chars.total()
        total_correctly_deleted_chars: correctly_deleted_chars.total()
        total_discarded_chars: discarded_chars.total()
        editable_context_examples: editable_context.count()
        avg_editable_context_lines_precision: editable_context.lines.avg_precision()
        avg_editable_context_lines_recall: editable_context.lines.avg_recall()
        avg_editable_context_lines_f1: editable_context.lines.avg_f1()
        editable_context_lines_tp: editable_context.lines.true_positives()
        editable_context_lines_fp: editable_context.lines.false_positives()
        editable_context_lines_fn: editable_context.lines.false_negatives()
        avg_editable_context_files_precision: editable_context.files.avg_precision()
        avg_editable_context_files_recall: editable_context.files.avg_recall()
        avg_editable_context_files_f1: editable_context.files.avg_f1()
        editable_context_files_tp: editable_context.files.true_positives()
        editable_context_files_fp: editable_context.files.false_positives()
        editable_context_files_fn: editable_context.files.false_negatives()
        jump_location_examples: jump_location.count()
        avg_jump_location_lines_precision: jump_location.lines.avg_precision()
        avg_jump_location_lines_recall: jump_location.lines.avg_recall()
        avg_jump_location_lines_f1: jump_location.lines.avg_f1()
        jump_location_lines_tp: jump_location.lines.true_positives()
        jump_location_lines_fp: jump_location.lines.false_positives()
        jump_location_lines_fn: jump_location.lines.false_negatives()
        avg_jump_location_files_precision: jump_location.files.avg_precision()
        avg_jump_location_files_recall: jump_location.files.avg_recall()
        avg_jump_location_files_f1: jump_location.files.avg_f1()
        jump_location_files_tp: jump_location.files.true_positives()
        jump_location_files_fp: jump_location.files.false_positives()
        jump_location_files_fn: jump_location.files.false_negatives()
        avg_retrieved_context_bytes: retrieved_context_bytes.mean()
        total_retrieved_context_bytes: retrieved_context_bytes.total()
        retrieved_context_examples: retrieved_context_bytes.count()
    }
}
