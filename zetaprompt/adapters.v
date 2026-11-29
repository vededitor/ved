// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

// Only dependencies from sibling Rust modules live here. Missing dependencies
// return errors and never pretend that a diff or marker transformation succeeded.
// Callbacks borrow their input; their results transfer owned storage to the caller.
pub struct RangePair {
pub:
	editable ByteRange
	context  ByteRange
}

pub enum MarkerStyle {
	v0306
	v0316
	v0317
	v0318
}

pub struct HashMarker implements IClone {
pub:
	id     string
	offset int
}

pub struct SnippetMarkers implements IClone {
pub:
	file_ix    int
	excerpt_ix int
	markers    []HashMarker
}

pub struct RelatedFileCursor {
pub:
	file_ix           int
	excerpt_ix        int
	offset_in_excerpt int
}

pub struct HashContext implements IClone {
pub:
	marker_table []SnippetMarkers
	cursor       ?RelatedFileCursor
}

pub struct DiffApplication implements IClone {
pub:
	text              string
	first_hunk_offset ?int
}

// Preserve Option<String> independently of a missing-adapter Result error.
pub struct OptionalText implements IClone {
pub:
	value ?string
}

pub struct Adapters {
pub:
	compute_ranges            fn (&string, int, &[]ByteRange, int, int) !RangePair = missing_compute_ranges
	compute_single_file_range fn (&string, int, int) !ByteRange                    = missing_single_file_range
	write_marked              fn (MarkerStyle, &string, int, &string) !string      = missing_write_marked
	marker_offsets            fn (MarkerStyle, &string) ![]int                     = missing_marker_offsets
	nearest_marker_number     fn (?int, &[]int) !int = missing_nearest_marker
	marker_tag                fn (int, bool) !string = missing_marker_tag
	apply_marker_span         fn (MarkerStyle, &string, &string, ?int) !string                   = missing_apply_marker_span
	encode_marker_span        fn (MarkerStyle, &string, &string, ?int, &string, &string) !string = missing_encode_marker_span
	hash_context              fn (&Zeta2PromptInput) !HashContext                    = missing_hash_context
	hash_markers              fn (&string) ![]HashMarker                             = missing_hash_markers
	render_hash_snippet       fn (&string, &[]HashMarker, ?int, &string) !string     = missing_render_hash_snippet
	related_patch_path        fn (&string, &string) !string                          = missing_related_patch_path
	parse_hash_patch          fn (&Zeta2PromptInput, &string, &string) !string       = missing_parse_hash_patch
	encode_hash_patch         fn (&Zeta2PromptInput, &string, ?int, &string) !string = missing_encode_hash_patch
	apply_diff                fn (&string, &string) !DiffApplication                 = missing_apply_diff
	unified_diff              fn (&string, &string, u32, u32, u32) !string           = missing_unified_diff
	encode_cursor_in_patch    fn (&string, ?int) !string = missing_encode_cursor
}

fn missing_compute_ranges(_ &string, _ int, _ &[]ByteRange, _ int, _ int) !RangePair {
	return error('missing adapter: excerpt_ranges.compute_editable_and_context_ranges')
}

fn missing_single_file_range(_ &string, _ int, _ int) !ByteRange {
	return error('missing adapter: multi_region.compute_v0327_editable_range')
}

fn missing_write_marked(_ MarkerStyle, _ &string, _ int, _ &string) !string {
	return error('missing adapter: multi_region.write_editable_with_markers')
}

fn missing_marker_offsets(_ MarkerStyle, _ &string) ![]int {
	return error('missing adapter: multi_region.compute_marker_offsets')
}

fn missing_nearest_marker(_ ?int, _ &[]int) !int {
	return error('missing adapter: multi_region.nearest_marker_number')
}

fn missing_marker_tag(_ int, _ bool) !string {
	return error('missing adapter: multi_region.marker_tag')
}

fn missing_apply_marker_span(_ MarkerStyle, _ &string, _ &string, _ ?int) !string {
	return error('missing adapter: multi_region.apply_marker_span')
}

fn missing_encode_marker_span(_ MarkerStyle, _ &string, _ &string, _ ?int, _ &string, _ &string) !string {
	return error('missing adapter: multi_region.encode_from_old_and_new')
}

fn missing_hash_context(_ &Zeta2PromptInput) !HashContext {
	return error('missing adapter: hashed_regions.build_marker_table/locate_cursor_in_related_files')
}

fn missing_hash_markers(_ &string) ![]HashMarker {
	return error('missing adapter: hashed_regions.markers_for_text')
}

fn missing_render_hash_snippet(_ &string, _ &[]HashMarker, _ ?int, _ &string) !string {
	return error('missing adapter: hashed_regions.write_snippet_with_markers')
}

fn missing_related_patch_path(_ &string, _ &string) !string {
	return error('missing adapter: hashed_regions.related_file_patch_path')
}

fn missing_parse_hash_patch(_ &Zeta2PromptInput, _ &string, _ &string) !string {
	return error('missing adapter: hashed_regions.parse_output_as_patch')
}

fn missing_encode_hash_patch(_ &Zeta2PromptInput, _ &string, _ ?int, _ &string) !string {
	return error('missing adapter: hashed_regions.encode_patch_as_output')
}

fn missing_apply_diff(_ &string, _ &string) !DiffApplication {
	return error('missing adapter: udiff.apply_diff_to_string_with_hunk_offset')
}

fn missing_unified_diff(_ &string, _ &string, _ u32, _ u32, _ u32) !string {
	return error('missing adapter: udiff.unified_diff_with_context')
}

fn missing_encode_cursor(_ &string, _ ?int) !string {
	return error('missing adapter: udiff.encode_cursor_in_patch')
}

fn marker_table_index(table &[]SnippetMarkers, file_ix int, excerpt_ix int) ?int {
	for i, item in table {
		if item.file_ix == file_ix && item.excerpt_ix == excerpt_ix { return i }
	}
	return none
}
