// SPDX-License-Identifier: GPL-3.0-or-later
module keptrate

import math

pub fn (engine &Engine) compute_kept_rate(base &string, candidate &string, reference &string) KeptRateResult {
	if *base == *candidate && *candidate == *reference {
		tokens := engine.tokenize(candidate)
		mut context_chars := 0
		for token in tokens { context_chars += token.len }
		return KeptRateResult{context_chars: context_chars, kept_rate: 1, recall_rate: 1,
			token_annotations: []TokenAnnotation{len: tokens.len, init: .context}}
	}
	if should_bail_for_dirty_final(base, candidate, reference) {
		candidate_new_chars := math.abs(candidate.len - base.len)
		return KeptRateResult{candidate_new_chars: candidate_new_chars,
			reference_new_chars: math.abs(reference.len - base.len), discarded_chars: candidate_new_chars,
			token_annotations: []TokenAnnotation{len: engine.tokenize(candidate).len, init: .discarded}}
	}
	base_tokens := engine.tokenize(base)
	candidate_tokens := engine.tokenize(candidate)
	reference_tokens := engine.tokenize(reference)
	candidate_units := build_comparison_units(&candidate_tokens)
	base_units := build_comparison_units(&base_tokens)
	reference_units := build_comparison_units(&reference_tokens)
	candidate_texts := unit_texts(&candidate_units)
	base_texts := unit_texts(&base_units)
	reference_texts := unit_texts(&reference_units)
	candidate_base_mask, base_candidate_mask := lcs_keep_masks(&candidate_texts, &base_texts)
	new_candidate := analyze_masked_units(&candidate_units, &candidate_base_mask)
	stripped_candidate := new_candidate.texts()
	reference_base_mask, base_reference_mask := lcs_keep_masks(&reference_texts, &base_texts)
	new_reference := analyze_masked_units(&reference_units, &reference_base_mask)
	stripped_reference := new_reference.texts()
	keep_mask := lcs_keep_mask(&stripped_candidate, &stripped_reference)
	mut kept_chars := 0
	for i in 0 .. stripped_candidate.len { if keep_mask[i] { kept_chars += stripped_candidate[i].len } }
	candidate_deleted_chars := count_unmasked_unit_chars(&base_units, &base_candidate_mask)
	reference_deleted_chars := count_unmasked_unit_chars(&base_units, &base_reference_mask)
	mut correctly_deleted_chars := 0
	for i in 0 .. base_units.len {
		if !base_candidate_mask[i] && !base_reference_mask[i] { correctly_deleted_chars += base_units[i].text.len }
	}
	discarded_chars := new_candidate.unmasked_chars - kept_chars
	matched_edit_chars := kept_chars + correctly_deleted_chars
	candidate_edit_chars := new_candidate.unmasked_chars + candidate_deleted_chars
	reference_edit_chars := new_reference.unmasked_chars + reference_deleted_chars
	kept_rate := if candidate_edit_chars == 0 {
		if reference_edit_chars == 0 { f64(1) } else { f64(0) }
	} else { f64(matched_edit_chars) / f64(candidate_edit_chars) }
	recall_rate := if reference_edit_chars == 0 {
		if candidate_edit_chars == 0 { f64(1) } else { f64(0) }
	} else { f64(matched_edit_chars) / f64(reference_edit_chars) }
	mut annotations := []TokenAnnotation{len: candidate_tokens.len, init: .context}
	mut new_index := 0
	for unit_index, unit in candidate_units {
		mut annotation := TokenAnnotation.context
		if !candidate_base_mask[unit_index] {
			annotation = if keep_mask[new_index] { .kept } else { .discarded }
			new_index++
		}
		for token_index in unit.token_start .. unit.token_end { annotations[token_index] = annotation }
	}
	return KeptRateResult{
		candidate_new_chars: new_candidate.unmasked_chars
		reference_new_chars: new_reference.unmasked_chars
		candidate_deleted_chars: candidate_deleted_chars
		reference_deleted_chars: reference_deleted_chars
		kept_chars: kept_chars
		correctly_deleted_chars: correctly_deleted_chars
		discarded_chars: discarded_chars
		context_chars: new_candidate.masked_chars
		kept_rate: kept_rate
		recall_rate: recall_rate
		token_annotations: annotations
	}
}

pub fn (engine &Engine) annotate_kept_rate_tokens(base &string, candidate &string, reference &string) []AnnotatedToken {
	result := engine.compute_kept_rate(base, candidate, reference)
	tokens := engine.tokenize(candidate)
	mut annotated := []AnnotatedToken{cap: tokens.len}
	for i in 0 .. math.min(tokens.len, result.token_annotations.len) {
		annotated << AnnotatedToken{tokens[i].clone(), result.token_annotations[i]}
	}
	return annotated
}
