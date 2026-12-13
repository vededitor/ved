// SPDX-License-Identifier: Apache-2.0
module utilpaths

import encoding.utf8

fn compare_int(a int, b int) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn compare_text(a &string, b &string) int {
	return if *a < *b {
		-1
	} else if *a > *b {
		1
	} else {
		0
	}
}

fn significant_start(text &string) int {
	mut i := 0
	for i < text.len && (*text)[i] == `0` { i++ }
	return i
}

fn fits_u128(text &string) bool {
	start := significant_start(text)
	max := '340282366920938463463374607431768211455'
	length := text.len - start
	if length != max.len { return length < max.len }
	significant := &(*text)[start..]
	return *significant <= max
}

pub fn compare_numeric_segments(a &string, b &string) int {
	length_order := compare_int(a.len, b.len)
	if length_order == 0 { return compare_text(a, b) }
	if fits_u128(a) && fits_u128(b) {
		a_start := significant_start(a)
		b_start := significant_start(b)
		numeric_length := compare_int(a.len - a_start, b.len - b_start)
		if numeric_length != 0 { return numeric_length }
		a_significant := &(*a)[a_start..]
		b_significant := &(*b)[b_start..]
		value_order := compare_text(a_significant, b_significant)
		return if value_order == 0 { length_order } else { value_order }
	}
	return compare_text(a, b)
}

pub fn natural_sort(a &string, b &string) int {
	if *a == *b { return 0 }
	mut ai := 0
	mut bi := 0
	for {
		if ai == a.len && bi == b.len { return compare_text(b, a) }
		if ai == a.len { return -1 }
		if bi == b.len { return 1 }
		if ascii_digit((*a)[ai]) && ascii_digit((*b)[bi]) {
			a_start := ai
			b_start := bi
			for ai < a.len && ascii_digit((*a)[ai]) { ai++ }
			for bi < b.len && ascii_digit((*b)[bi]) { bi++ }
			a_digits := &(*a)[a_start..ai]
			b_digits := &(*b)[b_start..bi]
			order := compare_numeric_segments(a_digits, b_digits)
			if order != 0 { return order }
		} else {
			ac, asize := utf8.decode_rune_at(*a, ai)
			bc, bsize := utf8.decode_rune_at(*b, bi)
			a_lower := if ac < 128 { int(ascii_lower(u8(ac))) } else { int(ac) }
			b_lower := if bc < 128 { int(ascii_lower(u8(bc))) } else { int(bc) }
			order := compare_int(a_lower, b_lower)
			if order != 0 { return order }
			ai += asize
			bi += bsize
		}
	}
	return 0
}

pub fn natural_sort_no_tiebreak(a &string, b &string) int {
	return if ascii_equal(a, b) { 0 } else { natural_sort(a, b) }
}

fn lowercase_text(text &string, unicode UnicodeHooks) string {
	if ascii_only(text) { return text.to_lower() }
	return unicode.lowercase(text)
}

pub fn compare_lowercase(a &string, b &string, unicode UnicodeHooks) int {
	if ascii_only(a) && ascii_only(b) {
		for i in 0 .. if a.len < b.len { a.len } else { b.len } {
			order := compare_int(int(ascii_lower((*a)[i])), int(ascii_lower((*b)[i])))
			if order != 0 { return order }
		}
		return compare_int(a.len, b.len)
	}
	al := lowercase_text(a, unicode)
	bl := lowercase_text(b, unicode)
	result := compare_text(&al, &bl)
	// The lowercase hook returns owned strings, but calls through the hook
	// do not tell the ownership checker that these results are fresh.
	unsafe {
		al.free()
		bl.free()
	}
	return result
}

pub struct StemAndExtension implements Owned {
pub:
	has_stem      bool
	stem          string
	has_extension bool
	extension     string
}

pub fn stem_and_extension(filename &string) StemAndExtension {
	if filename.len == 0 { return StemAndExtension{} }
	if dot := filename.last_index('.') {
		if dot > 0 {
			return StemAndExtension{ has_stem: true, stem: (*filename)[..dot], has_extension: true, extension: (*filename)[dot + 1..] }
		}
	}
	return StemAndExtension{ has_stem: true, stem: filename.clone() }
}

pub fn case_group_key(name &string, order SortOrder, unicode UnicodeHooks) int {
	if name.len == 0 { return 0 }
	first, _ := utf8.decode_rune_at(*name, 0)
	match order {
		.upper {
			return int(if first < 128 {
				first >= `a` && first <= `z`
			} else {
				unicode.is_lowercase(first)
			})
		}
		.lower {
			return int(if first < 128 {
				first >= `A` && first <= `Z`
			} else {
				unicode.is_uppercase(first)
			})
		}
		else { return 0 }
	}
}

pub fn compare_strings(a &string, b &string, order SortOrder) int {
	return if order == .unicode { compare_text(a, b) } else { natural_sort(a, b) }
}

pub fn compare_strings_no_tiebreak(a &string, b &string, order SortOrder) int {
	return if order == .unicode { compare_text(a, b) } else { natural_sort_no_tiebreak(a, b) }
}

// Compare two sibling names without splitting full relative paths.
pub fn compare_rel_component(a &string, afile bool, b &string, bfile bool, mode SortMode, order SortOrder, unicode UnicodeHooks) int {
	file_order := match mode {
		.directories_first { compare_int(int(afile), int(bfile)) }
		.files_first { compare_int(int(bfile), int(afile)) }
		.mixed { 0 }
	}
	if file_order != 0 { return file_order }
	asplit := if afile { stem_and_extension(a) } else { StemAndExtension{} }
	bsplit := if bfile { stem_and_extension(b) } else { StemAndExtension{} }
	return compare_split_components(a, afile, &asplit, b, bfile, &bsplit, mode, order, unicode)
}

// Borrow both splits so the caller retains ownership of the stems and extensions.
fn compare_split_components(a &string, afile bool, asplit &StemAndExtension, b &string, bfile bool,
	bsplit &StemAndExtension, mode SortMode, order SortOrder, unicode UnicodeHooks) int {
	if order == .extension {
		ext_order := compare_lowercase(&asplit.extension, &bsplit.extension, unicode)
		if ext_order != 0 { return ext_order }
	}
	akey := if afile { &asplit.stem } else { a }
	bkey := if bfile { &bsplit.stem } else { b }
	a_present := !afile || asplit.has_stem
	b_present := !bfile || bsplit.has_stem
	if a_present != b_present { return compare_int(int(a_present), int(b_present)) }
	if !a_present { return 0 }
	mut name_order := compare_int(case_group_key(akey, order, unicode), case_group_key(bkey, order, unicode))
	if name_order == 0 {
		name_order = if mode == .directories_first {
			compare_strings(akey, bkey, order)
		} else {
			compare_strings_no_tiebreak(akey, bkey, order)
		}
	}
	if name_order == 0 && mode == .mixed && afile != bfile && ascii_equal(akey, bkey) {
		name_order = compare_int(int(afile), int(bfile))
	}
	if name_order != 0 { return name_order }
	if afile && bfile {
		if order == .unicode { return compare_text(&asplit.extension, &bsplit.extension) }
		return compare_lowercase(&asplit.extension, &bsplit.extension, unicode)
	}
	return 0
}

pub fn compare_rel_paths_by(a &string, afile bool, b &string, bfile bool, mode SortMode, order SortOrder, unicode UnicodeHooks) int {
	ac := if a.len == 0 { []string{} } else { a.split('/') }
	bc := if b.len == 0 { []string{} } else { b.split('/') }
	for i in 0 .. if ac.len < bc.len { ac.len } else { bc.len } {
		ordering := compare_rel_component(&ac[i], afile && i + 1 == ac.len, &bc[i], bfile && i + 1 == bc.len, mode, order, unicode)
		if ordering != 0 { return ordering }
	}
	if ac.len != bc.len { return compare_int(ac.len, bc.len) }
	if mode != .directories_first && *a != *b { return compare_strings(a, b, order) }
	return 0
}

fn compare_std_component(a &Path, ca Component, afile bool, b &Path, cb Component, bfile bool) int {
	file_order := compare_int(int(afile), int(bfile))
	if file_order != 0 { return file_order }
	atext := component_text(a, ca)
	btext := component_text(b, cb)
	apath := path(atext.clone(), a.style)
	bpath := path(btext.clone(), b.style)
	aname := file_name(&apath)
	bname := file_name(&bpath)
	asplit := if afile && aname.found {
		stem_and_extension(&aname.text)
	} else {
		StemAndExtension{ has_stem: aname.found, stem: aname.text.clone() }
	}
	bsplit := if bfile && bname.found {
		stem_and_extension(&bname.text)
	} else {
		StemAndExtension{ has_stem: bname.found, stem: bname.text.clone() }
	}
	if asplit.has_stem != bsplit.has_stem {
		return compare_int(int(asplit.has_stem), int(bsplit.has_stem))
	}
	if asplit.has_stem {
		al := lossy_os(&asplit.stem, a.style)
		bl := lossy_os(&bsplit.stem, b.style)
		order := natural_sort(&al, &bl)
		if order != 0 { return order }
	}
	if afile && bfile { return compare_text(&asplit.extension, &bsplit.extension) }
	return 0
}

pub fn compare_paths(a &Path, afile bool, b &Path, bfile bool) int {
	ac := components(a)
	bc := components(b)
	for i in 0 .. if ac.values.len < bc.values.len { ac.values.len } else { bc.values.len } {
		order := compare_std_component(a, ac.values[i], afile && i + 1 == ac.values.len, b, bc.values[i], bfile && i + 1 == bc.values.len)
		if order != 0 { return order }
	}
	return compare_int(ac.values.len, bc.values.len)
}
