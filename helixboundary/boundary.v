// SPDX-License-Identifier: GPL-3.0-or-later
module helixboundary

import unicode

// Display adapters convert their points to UTF-8 byte offsets before invoking
// these algorithms and convert the returned offsets back to display points.
pub struct Range { pub: start int end int }
pub enum CharKind { whitespace word punctuation }
pub struct Classifier {
pub:
	classify fn (rune) CharKind = default_kind
	ignore_punctuation bool
}

fn default_kind(ch rune) CharKind {
	if unicode.is_space(ch) { return .whitespace }
	if ch == `_` || unicode.is_alphabetic(ch) || unicode.is_number(ch) { return .word }
	return .punctuation
}
fn (c &Classifier) kind(ch rune) CharKind {
	kind := c.classify(ch)
	return if c.ignore_punctuation && kind == .punctuation { CharKind.word } else { kind }
}
fn default_classifier(_ int) Classifier { return Classifier{} }
fn no_surrounding_pair(_ &Snapshot, _ Range, _ bool) ?Range { return none }

pub struct Snapshot {
	text string
	chars []rune
	offsets []int
pub:
	// The host resolves language scope once per boundary scan.
	classifier_at fn (int) Classifier = default_classifier
	// A language bracket query supplies enclosing pairs. It may return none.
	surrounding_pair fn (&Snapshot, Range, bool) ?Range = no_surrounding_pair
}

pub fn snapshot(text string) Snapshot { return snapshot_with_adapters(text, default_classifier, no_surrounding_pair) }
pub fn snapshot_with_adapters(text string, classify fn (int) Classifier, pair fn (&Snapshot, Range, bool) ?Range) Snapshot {
	chars := text.runes()
	mut offsets := []int{cap: chars.len + 1}
	mut at := 0
	for ch in chars { offsets << at; at += ch.str().len }
	offsets << at
	return Snapshot{text: text, chars: chars, offsets: offsets, classifier_at: classify, surrounding_pair: pair}
}
pub fn (s &'a Snapshot) contents['a]() &'a string { return &s.text }
fn (s &Snapshot) index_of(offset int, right bool) int {
	mut low := 0; mut high := s.offsets.len
	for low < high {
		middle := low + (high - low) / 2
		if s.offsets[middle] < offset { low = middle + 1 } else { high = middle }
	}
	if low >= s.offsets.len { return s.offsets.len - 1 }
	if !right && s.offsets[low] > offset && low > 0 { return low - 1 }
	return low
}
fn next_offset(from int, s &Snapshot) ?int {
	i := s.index_of(from + 1, true)
	if s.offsets[i] > from { return s.offsets[i] }
	return none
}
fn previous_offset(from int, s &Snapshot) ?int {
	if from <= 0 { return none }
	return s.offsets[s.index_of(from - 1, false)]
}
fn offset_range(s &Snapshot, r Range) Range {
	return Range{s.offsets[s.index_of(r.start, false)], s.offsets[s.index_of(r.end, false)]}
}

// A tagged Copy value unifies Rust's two enums without introducing a heap
// interface owner. The BoundedObject default algorithms remain shared below.
pub enum Kind {
	word subword angle_brackets back_quotes curly_brackets double_quotes
	parentheses single_quotes square_brackets vertical_bars sentence paragraph
}
pub struct BoundaryObject { pub: kind Kind ignore_punctuation bool }
pub enum Direction { enclosing next previous }
enum Boundary { start end }
enum Reach { identity paragraph_start paragraph_end word_start }
struct Candidate { point int reach Reach }

pub fn (o &BoundaryObject) inner_range_can_be_zero_width() bool {
	return o.kind !in [.word, .subword, .sentence, .paragraph]
}
pub fn (o &BoundaryObject) surround_on_both_sides() bool { return o.inner_range_can_be_zero_width() }
pub fn (o &BoundaryObject) ambiguous_outer() bool {
	return o.kind in [.back_quotes, .double_quotes, .single_quotes, .vertical_bars, .subword, .word]
}
fn (o &BoundaryObject) can_be_zero_width(around bool) bool { return !around && o.inner_range_can_be_zero_width() }

fn (o &BoundaryObject) around(s &Snapshot, inner Range) Range {
	if o.surround_on_both_sides() {
		return Range{o.previous_start(s,inner.start,true) or { inner.start },o.next_end(s,inner.end,true) or { inner.end }}
	}
	end := o.next_end(s,inner.end,true) or { inner.end }
	start := if end == inner.end { o.previous_start(s,inner.start,true) or { inner.start } } else { inner.start }
	return Range{start,end}
}
fn (o &BoundaryObject) inside(s &Snapshot, outer Range) Range {
	return Range{o.next_start(s,outer.start,false) or { outer.start },o.previous_end(s,outer.end,false) or { outer.end }}
}
fn (o &BoundaryObject) close_at_end(start int, s &Snapshot, outer bool) ?int {
	mut end_search := if o.can_be_zero_width(outer) { start } else { next_offset(start,s)? }
	mut start_search := next_offset(start,s)?
	for {
		end := o.next_end(s,end_search,outer)?
		if next := o.next_start(s,start_search,outer) {
			if (next < end || (next == end && o.can_be_zero_width(outer))) && !o.ambiguous_outer() {
				closing := o.close_at_end(next,s,outer)?
				end_search = next_offset(closing,s)?
				start_search = if o.can_be_zero_width(outer) { next_offset(closing,s)? } else { closing }
				continue
			}
		}
		return end
	}
	return none
}
fn (o &BoundaryObject) close_at_start(end int, s &Snapshot, outer bool) ?int {
	mut start_search := if o.can_be_zero_width(outer) { end } else { previous_offset(end,s)? }
	mut end_search := previous_offset(end,s)?
	for {
		start := o.previous_start(s,start_search,outer)?
		if previous := o.previous_end(s,end_search,outer) {
			if (previous > start || (previous == start && o.can_be_zero_width(outer))) && !o.ambiguous_outer() {
				closing := o.close_at_start(previous,s,outer)?
				start_search = previous_offset(closing,s)?
				end_search = if o.can_be_zero_width(outer) { previous_offset(closing,s)? } else { closing }
				continue
			}
		}
		return start
	}
	return none
}
pub fn (o &BoundaryObject) range(s &Snapshot, relative Range, around bool) ?Range { return relative_range(o,s,relative,around,.enclosing) }
pub fn (o &BoundaryObject) next_range(s &Snapshot, relative Range, around bool) ?Range { return relative_range(o,s,relative,around,.next) }
pub fn (o &BoundaryObject) previous_range(s &Snapshot, relative Range, around bool) ?Range { return relative_range(o,s,relative,around,.previous) }

fn relative_range(o &BoundaryObject, s &Snapshot, input Range, outer bool, direction Direction) ?Range {
	relative := offset_range(s,input)
	find_outer := o.surround_on_both_sides() && !o.ambiguous_outer()
	mut selected := Range{}
	match direction {
		.enclosing {
			search := if o.can_be_zero_width(find_outer) { relative.end } else { previous_offset(relative.end,s)? }
			end := o.close_at_end(search,s,find_outer)?
			start := o.close_at_start(end,s,find_outer)?
			if start > relative.start { return none }
			selected = Range{start,end}
		}
		.next { start := o.next_start(s,relative.end,find_outer)?; selected = Range{start,o.close_at_end(start,s,find_outer)?} }
		.previous { end := o.previous_end(s,relative.start,find_outer)?; selected = Range{o.close_at_start(end,s,find_outer)?,end} }
	}
	if outer && !find_outer { return o.around(s,selected) }
	if !outer && find_outer { return o.inside(s,selected) }
	return selected
}

pub struct NearestPair {}
pub fn (n &NearestPair) range(s &Snapshot, relative Range, around bool) ?Range { return s.surrounding_pair(s,relative,around) }
pub fn (n &NearestPair) next_range(s &Snapshot, relative Range, around bool) ?Range {
	mut best := ?Range(none)
	for kind in pair_boundaries() {
		object := BoundaryObject{kind:kind}
		if found := object.next_range(s,relative,around) {
			if prior := best { if found.start < prior.start { best=found } } else { best=found }
		}
	}
	return best
}
pub fn (n &NearestPair) previous_range(s &Snapshot, relative Range, around bool) ?Range {
	mut best := ?Range(none)
	for kind in pair_boundaries() {
		object := BoundaryObject{kind:kind}
		if found := object.previous_range(s,relative,around) {
			// Rust max_by_key returns the last item on a tie.
			if prior := best { if found.end >= prior.end { best=found } } else { best=found }
		}
	}
	return best
}
fn pair_boundaries() []Kind { return [Kind.parentheses,.square_brackets,.curly_brackets,.angle_brackets,.double_quotes,.single_quotes,.back_quotes,.vertical_bars] }

fn (o &BoundaryObject) classifier(s &Snapshot, from int) Classifier {
	c := s.classifier_at(from)
	return Classifier{classify:c.classify,ignore_punctuation:o.ignore_punctuation}
}
fn (o &BoundaryObject) opening() rune {
	return match o.kind { .angle_brackets {`<`} .back_quotes {rune(96)} .curly_brackets {`{`} .double_quotes {`"`} .parentheses {`(`} .single_quotes {`'`} .square_brackets {`[`} .vertical_bars {`|`} else {rune(0)} }
}
fn (o &BoundaryObject) closing() rune {
	return match o.kind { .angle_brackets {`>`} .curly_brackets {`}`} .parentheses {`)`} .square_brackets {`]`} else {o.opening()} }
}
fn (o &BoundaryObject) is_inner_start(left rune,right rune,c &Classifier) bool {
	if o.kind == .word { return is_word_start(left,right,c) || (is_buffer_start(left) && c.kind(right) != .whitespace) }
	if o.kind == .subword { return is_subword_start(left,right,c) || (is_buffer_start(left) && c.kind(right) != .whitespace) }
	return left == o.opening()
}
fn (o &BoundaryObject) is_inner_end(left rune,right rune,c &Classifier) bool {
	if o.kind == .word { return is_word_end(left,right,c) || (is_buffer_end(right) && c.kind(left) != .whitespace) }
	if o.kind == .subword { return is_subword_start(left,right,c) || (is_buffer_end(right) && c.kind(left) != .whitespace) }
	return right == o.closing()
}
fn (o &BoundaryObject) is_outer_start(left rune,right rune,c &Classifier) bool {
	if o.kind in [.word,.subword] { return o.is_inner_end(left,right,c) || left == `\n` }
	return right == o.opening()
}
fn (o &BoundaryObject) is_outer_end(left rune,right rune,c &Classifier) bool {
	if o.kind in [.word,.subword] { return o.is_inner_start(left,right,c) || right == `\n` }
	return left == o.closing()
}
pub fn (o &BoundaryObject) next_start(s &Snapshot,from int,outer bool) ?int {
	if o.kind in [.sentence,.paragraph] { return o.to_boundary(s,from,outer,false,.start) }
	c := o.classifier(s,from)
	return try_find_boundary(s,from,fn [o,c,outer] (left rune,right rune) bool { return if outer {o.is_outer_start(left,right,&c)} else {o.is_inner_start(left,right,&c)} })
}
pub fn (o &BoundaryObject) next_end(s &Snapshot,from int,outer bool) ?int {
	if o.kind in [.sentence,.paragraph] { return o.to_boundary(s,from,outer,false,.end) }
	c := o.classifier(s,from)
	return try_find_boundary(s,from,fn [o,c,outer] (left rune,right rune) bool { return if outer {o.is_outer_end(left,right,&c)} else {o.is_inner_end(left,right,&c)} })
}
pub fn (o &BoundaryObject) previous_start(s &Snapshot,from int,outer bool) ?int {
	if o.kind in [.sentence,.paragraph] { return o.to_boundary(s,from,outer,true,.start) }
	c := o.classifier(s,from)
	return try_find_preceding_boundary(s,from,fn [o,c,outer] (left rune,right rune) bool { return if outer {o.is_outer_start(left,right,&c)} else {o.is_inner_start(left,right,&c)} })
}
pub fn (o &BoundaryObject) previous_end(s &Snapshot,from int,outer bool) ?int {
	if o.kind in [.sentence,.paragraph] { return o.to_boundary(s,from,outer,true,.end) }
	c := o.classifier(s,from)
	return try_find_preceding_boundary(s,from,fn [o,c,outer] (left rune,right rune) bool { return if outer {o.is_outer_end(left,right,&c)} else {o.is_inner_end(left,right,&c)} })
}

fn (o &BoundaryObject) is_near_potential_inner_start(left rune,right rune,c &Classifier) ?Reach {
	if is_buffer_start(left) { return .identity }
	if left == `\n` && right == `\n` { return .paragraph_start }
	if o.kind == .sentence && is_sentence_end(left,right,c) { return .word_start }
	return none
}
fn (o &BoundaryObject) is_near_potential_inner_end(left rune,right rune,c &Classifier) ?Reach {
	if is_buffer_end(right) { return .identity }
	if left == `\n` && right == `\n` { return .paragraph_end }
	if o.kind == .sentence && is_sentence_end(left,right,c) { return .identity }
	return none
}
fn (o &BoundaryObject) is_near_potential_outer_start(left rune,right rune,c &Classifier) ?Reach { return o.is_near_potential_inner_end(left,right,c) }
fn (o &BoundaryObject) is_near_potential_outer_end(left rune,right rune,c &Classifier) ?Reach { return o.is_near_potential_inner_start(left,right,c) }
fn apply_reach(reach Reach,identifier int,s &Snapshot) ?int {
	match reach {
		.identity {return identifier}
		.paragraph_start {return try_find_boundary(s,identifier,fn(left rune,right rune) bool {return left==`\n` && right!=`\n`})}
		.paragraph_end {return try_find_preceding_boundary(s,identifier,fn(left rune,right rune) bool {return left!=`\n` && right==`\n`})}
		.word_start {word := BoundaryObject{kind:.word}; return word.next_start(s,identifier,false)}
	}
}
fn (o &BoundaryObject) to_boundary(s &Snapshot,from int,outer bool,backward bool,kind Boundary) ?int {
	c := s.classifier_at(from)
	generate := fn [o,c,outer,kind](left rune,right rune,point int) ?Candidate {
		reach := if outer && kind==.start {o.is_near_potential_outer_start(left,right,&c)?}
			else if !outer && kind==.start {o.is_near_potential_inner_start(left,right,&c)?}
			else if outer {o.is_near_potential_outer_end(left,right,&c)?}
			else {o.is_near_potential_inner_end(left,right,&c)?}
		return Candidate{point,reach}
	}
	forward := try_find_boundary_data[Candidate](s,from,generate)
	backwards := try_find_preceding_boundary_data[Candidate](s,from,generate)
	mut best := ?int(none)
	for candidate in [forward,backwards] {
		found := candidate or {continue}
		boundary := apply_reach(found.reach,found.point,s) or {continue}
		if boundary != from && ((boundary < from) != backward) {continue}
		if prior := best {if (backward && boundary>prior) || (!backward && boundary<prior) {best=boundary}} else {best=boundary}
	}
	return best
}

fn try_find_boundary(s &Snapshot,from int,predicate fn(rune,rune) bool) ?int {
	return try_find_boundary_data[int](s,from,fn[predicate](left rune,right rune,point int) ?int {if predicate(left,right) {return point}; return none})
}
fn try_find_boundary_data[T](s &Snapshot,from int,information fn(rune,rune,int) ?T) ?T {
	index := s.index_of(from,true)
	for i in index .. s.chars.len+1 {
		left := if i>0 {s.chars[i-1]} else {rune(0)}
		right := if i<s.chars.len {s.chars[i]} else {rune(0)}
		if found := information(left,right,s.offsets[i]) {return found}
	}
	return none
}
fn try_find_preceding_boundary(s &Snapshot,from int,predicate fn(rune,rune) bool) ?int {
	return try_find_preceding_boundary_data[int](s,from,fn[predicate](left rune,right rune,point int) ?int {if predicate(left,right) {return point}; return none})
}
fn try_find_preceding_boundary_data[T](s &Snapshot,from int,information fn(rune,rune,int) ?T) ?T {
	for i:=s.index_of(from,false); i>=0; i-- {
		left := if i>0 {s.chars[i-1]} else {rune(0)}
		right := if i<s.chars.len {s.chars[i]} else {rune(0)}
		if found := information(left,right,s.offsets[i]) {return found}
	}
	return none
}
fn is_buffer_start(left rune) bool {return left==0}
fn is_buffer_end(right rune) bool {return right==0}
fn is_word_start(left rune,right rune,c &Classifier) bool {return c.kind(left)!=c.kind(right) && c.kind(right)!=.whitespace}
fn is_word_end(left rune,right rune,c &Classifier) bool {return c.kind(left)!=c.kind(right) && c.kind(left)!=.whitespace}
fn is_sentence_end(left rune,right rune,c &Classifier) bool {return c.kind(right)==.whitespace && left==`.`}

// Typed movement adapter's default follows editormovement::is_subword_start.
fn is_subword_start(left rune,right rune,c &Classifier) bool {
	return (c.kind(left)!=c.kind(right) && !unicode.is_space(right))
		|| (c.kind(`-`)==.word && left==`-` && right!=`-`)
		|| (left==`_` && right!=`_`) || (left!=`_` && right==`_`)
		|| (unicode.is_lower(left) && unicode.is_upper(right))
}
