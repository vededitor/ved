// SPDX-License-Identifier: GPL-3.0-or-later
module keptrate

import math

pub const max_dirty_length_delta_chars = 512

pub enum TokenAnnotation { context kept discarded }

pub struct AnnotatedToken implements IClone {
pub:
	token string
	annotation TokenAnnotation
}

pub struct KeptRateResult implements IClone {
pub:
	// Characters newly introduced by the candidate
	candidate_new_chars int
	// Characters newly introduced by the reference
	reference_new_chars int
	// Characters from `base` that are deleted by the candidate.
	candidate_deleted_chars int
	// Characters from `base` that are deleted by the reference.
	reference_deleted_chars int
	// Candidate new characters that are also present in the reference.
	kept_chars int
	// Base characters deleted by both the candidate and the reference.
	correctly_deleted_chars int
	// Candidate new characters that are not kept in the reference.
	discarded_chars int
	// Candidate characters treated as unchanged context
	context_chars int
	// Fraction of candidate edit characters that match the reference edit.
	// This includes both kept newly introduced characters and correctly
	// deleted base characters.
	kept_rate f64
	// Fraction of reference edit characters covered by the candidate edit.
	// This includes both kept newly introduced characters and correctly
	// deleted base characters.
	recall_rate f64
	// Per-token classification for candidate tokens.
	token_annotations []TokenAnnotation
}

// The absent sibling crate::tokenize function is explicit. The adapter returns
// owned token snapshots because V strings are not borrowed string slices.
pub struct Engine {
pub:
	tokenize fn (&string) []string = missing_tokenize
}

fn missing_tokenize(_ &string) []string {
	panic('TODO external edit_prediction_metrics::tokenize::tokenize adapter')
}

pub struct ComparisonUnit implements IClone {
pub:
	text string
	token_start int
	token_end int
}

pub fn is_identifier_token(token &string) bool {
	if token.len == 0 { return false }
	for character in token.runes() { if character != `_` && !is_rust_alphanumeric(character) { return false } }
	return true
}

pub fn build_comparison_units(tokens &[]string) []ComparisonUnit {
	mut units := []ComparisonUnit{}
	mut index := 0
	for index < tokens.len {
		start := index
		if is_identifier_at(tokens, index) {
			mut text := ''
			for index < tokens.len && is_identifier_at(tokens, index) { text += tokens[index]; index++ }
			units << ComparisonUnit{text, start, index}
		} else {
			units << ComparisonUnit{tokens[index].clone(), start, index + 1}
			index++
		}
	}
	return units
}

// The Rust Vec<&'a str> is indexes borrowing the original units. The view cannot
// escape that lifetime. Generic LCS input snapshots are cloned explicitly.
pub struct MaskedUnits['a] {
pub:
	units &'a []ComparisonUnit
	indexes []int
	unmasked_chars int
	masked_chars int
}

pub fn (view &MaskedUnits['a]) text['a](index int) &'a string {
	return &(*view.units)[view.indexes[index]].text
}

pub fn (view &MaskedUnits['a]) texts['a]() []string {
	mut texts := []string{cap: view.indexes.len}
	for index in view.indexes { texts << (*view.units)[index].text.clone() }
	return texts
}

pub fn analyze_masked_units['a](units &'a []ComparisonUnit, mask &[]bool) MaskedUnits['a] {
	mut indexes := []int{cap: units.len}
	mut unmasked := 0
	mut masked := 0
	for index in 0 .. math.min(units.len, mask.len) {
		if mask[index] { masked += units[index].text.len }
		else { indexes << index; unmasked += units[index].text.len }
	}
	return MaskedUnits['a]{units, indexes, unmasked, masked}
}

pub fn count_unmasked_unit_chars(units &[]ComparisonUnit, mask &[]bool) int {
	mut count := 0
	for i in 0 .. math.min(units.len, mask.len) { if !mask[i] { count += units[i].text.len } }
	return count
}

pub fn should_bail_for_dirty_final(base &string, candidate &string, reference &string) bool {
	candidate_delta := math.abs(candidate.len - base.len)
	reference_delta := math.abs(reference.len - base.len)
	return math.abs(candidate_delta - reference_delta) > max_dirty_length_delta_chars
}

fn unit_texts(units &[]ComparisonUnit) []string {
	mut texts := []string{cap: units.len}
	for unit in units { texts << unit.text.clone() }
	return texts
}

fn is_identifier_at(tokens &[]string, index int) bool {
 token := tokens[index]
 return is_identifier_token(&token)
}
