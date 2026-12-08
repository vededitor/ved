module helixboundary

fn test_utf8_offsets_and_borrowed_snapshot() {
	s := snapshot('aé🙂z')
	assert next_offset(1,&s)? == 3
	assert previous_offset(7,&s)? == 3
	assert offset_range(&s,Range{2,6}) == Range{1,3}
	assert next_offset(8,&s) == none
	assert previous_offset(0,&s) == none
	assert *s.contents() == 'aé🙂z'
}
fn test_word_boundary_whitespace_and_punctuation() {
	s := snapshot('one, two\nthree')
	w := BoundaryObject{kind:.word}
	assert w.range(&s,Range{1,2},false)? == Range{0,3}
	assert w.next_range(&s,Range{0,3},false)? == Range{3,4}
	assert w.next_range(&s,Range{0,4},false)? == Range{5,8}
	assert w.range(&s,Range{5,6},true)? == Range{4,8}
	wide := BoundaryObject{kind:.word,ignore_punctuation:true}
	assert wide.range(&s,Range{1,2},false)? == Range{0,4}
}
fn test_nested_pair_and_adjacent_empty_ranges() {
	s := snapshot('(a(b)c) () []')
	p := BoundaryObject{kind:.parentheses}
	assert p.range(&s,Range{1,6},true)? == Range{0,7}
	assert p.range(&s,Range{2,5},true)? == Range{2,5}
	assert p.range(&s,Range{3,4},false)? == Range{3,4}
	assert p.next_range(&s,Range{0,7},false)? == Range{9,9}
	assert p.previous_range(&s,Range{8,8},true)? == Range{0,7}
	assert p.next_range(&s,Range{0,10},false) == none
}
fn test_nearest_pair_queries_and_scanned_neighbors() {
	p := NearestPair{}
	s := snapshot('(a) [b] {c}')
	assert p.range(&s,Range{1,2},false) == none
	assert p.next_range(&s,Range{0,3},true)? == Range{4,7}
	assert p.previous_range(&s,Range{8,8},false)? == Range{5,6}
	with_query := snapshot_with_adapters('(a)',default_classifier,fn(_ &Snapshot,_ Range,around bool) ?Range {return if around {Range{0,3}} else {Range{1,2}}})
	assert p.range(&with_query,Range{1,2},true)? == Range{0,3}
}
fn test_fuzzy_sentences_paragraphs_and_both_search_directions() {
	s := snapshot('One.  Two.\n\nThree.\n')
	sentence := BoundaryObject{kind:.sentence}
	paragraph := BoundaryObject{kind:.paragraph}
	assert sentence.range(&s,Range{1,2},false)? == Range{0,4}
	assert sentence.next_range(&s,Range{0,4},false)? == Range{6,10}
	assert sentence.range(&s,Range{6,7},true)? == Range{6,12}
	assert paragraph.range(&s,Range{1,2},false)? == Range{0,10}
	assert paragraph.next_range(&s,Range{0,10},false)? == Range{12,19}
	assert paragraph.previous_start(&s,10,false)? == 0
	// At the identifier itself, both first candidates reach a later start.
	assert paragraph.previous_start(&s,11,false) == none
	assert paragraph.next_start(&s,11,false)? == 12
}
fn test_subwords_quotes_and_sentinels() {
	s := snapshot('fooBar_baz "text"')
	word := BoundaryObject{kind:.subword}
	assert word.next_start(&s,1,false)? == 3
	assert word.next_end(&s,4,false)? == 6
	q := BoundaryObject{kind:.double_quotes}
	assert q.next_range(&s,Range{0,10},false)? == Range{12,16}
	assert is_buffer_start(0) && is_buffer_end(0)
	assert !word.inner_range_can_be_zero_width() && q.inner_range_can_be_zero_width()
}
