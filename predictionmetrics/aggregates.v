// SPDX-License-Identifier: GPL-3.0-or-later
module predictionmetrics

/// Mean of observed values; `None` when nothing was observed.
struct MeanAggregate implements Owned {
mut:
	sum f64
	observations uint
}

fn (mut aggregate MeanAggregate) add(value f64) {
	aggregate.sum += value
	aggregate.observations++
}

fn (aggregate &MeanAggregate) mean() ?f64 {
	if aggregate.observations == 0 { return none }
	return aggregate.sum / f64(aggregate.observations)
}

fn (aggregate &MeanAggregate) mean_f32() ?f32 {
	return f32(aggregate.mean()?)
}

fn (aggregate &MeanAggregate) count() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.observations
}

/// Fraction of observations that were hits; `None` when nothing was observed.
struct RateAggregate implements Owned {
mut:
	hit_count uint
	observations uint
}

fn (mut aggregate RateAggregate) add(hit bool) {
	aggregate.observations++
	if hit { aggregate.hit_count++ }
}

fn (aggregate &RateAggregate) rate() ?f32 {
	if aggregate.observations == 0 { return none }
	return f32(aggregate.hit_count) / f32(aggregate.observations)
}

fn (aggregate &RateAggregate) hits() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.hit_count
}

fn (aggregate &RateAggregate) total() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.observations
}

/// Sum of observed values; `None` when nothing was observed.
struct SumAggregate implements Owned {
mut:
	sum uint
	observations uint
}

fn (mut aggregate SumAggregate) add(value uint) {
	aggregate.sum += value
	aggregate.observations++
}

fn (aggregate &SumAggregate) total() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.sum
}

fn (aggregate &SumAggregate) mean() ?f64 {
	if aggregate.observations == 0 { return none }
	return f64(aggregate.sum) / f64(aggregate.observations)
}

fn (aggregate &SumAggregate) count() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.observations
}

/// Macro-averaged precision/recall/F1 plus pooled (micro) TP/FP/FN counts.
struct PrfAggregate implements Owned {
mut:
	observations uint
	precision_sum f64
	recall_sum f64
	f1_sum f64
	counts ClassificationMetrics
}

fn (mut aggregate PrfAggregate) add(precision f64, recall f64, f1 f64, counts &ClassificationMetrics) {
	aggregate.observations++
	aggregate.precision_sum += precision
	aggregate.recall_sum += recall
	aggregate.f1_sum += f1
	aggregate.counts.accumulate(counts)
}

fn (aggregate &PrfAggregate) avg_precision() ?f64 {
	if aggregate.observations == 0 { return none }
	return aggregate.precision_sum / f64(aggregate.observations)
}

fn (aggregate &PrfAggregate) avg_recall() ?f64 {
	if aggregate.observations == 0 { return none }
	return aggregate.recall_sum / f64(aggregate.observations)
}

fn (aggregate &PrfAggregate) avg_f1() ?f64 {
	if aggregate.observations == 0 { return none }
	return aggregate.f1_sum / f64(aggregate.observations)
}

fn (aggregate &PrfAggregate) true_positives() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.counts.true_positives
}

fn (aggregate &PrfAggregate) false_positives() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.counts.false_positives
}

fn (aggregate &PrfAggregate) false_negatives() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.counts.false_negatives
}

fn (aggregate &PrfAggregate) count() ?uint {
	if aggregate.observations == 0 { return none }
	return aggregate.observations
}

/// Aggregates the line- and file-level halves of a [`LineFileClassification`].
struct LineFileAggregate implements Owned {
mut:
	lines PrfAggregate
	files PrfAggregate
}

fn (mut aggregate LineFileAggregate) add(classification &LineFileClassification) {
	line_counts := classification.lines_counts()
	aggregate.lines.add(classification.lines_precision, classification.lines_recall,
		classification.lines_f1, &line_counts)
	file_counts := classification.files_counts()
	aggregate.files.add(classification.files_precision, classification.files_recall,
		classification.files_f1, &file_counts)
}

fn (aggregate &LineFileAggregate) count() ?uint {
	return aggregate.lines.count()
}
