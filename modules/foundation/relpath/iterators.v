// SPDX-License-Identifier: Apache-2.0
module relpath

pub struct RelPathComponents['a] {
	data &'a string
mut:
	start int
	end   int
}

pub struct RelPathAncestors['a] {
	data  &'a string
	start int
	end   int
mut:
	front int
	back  int
	done  bool
}

pub fn (path &RelPath['a]) components['a]() RelPathComponents['a] {
	return RelPathComponents['a]{ data: path.data, start: path.start, end: path.end }
}

pub fn (path &RelPath['a]) ancestors['a]() RelPathAncestors['a] {
	return RelPathAncestors['a]{ data: path.data, start: path.start, end: path.end, front: path.end, back: path.start }
}

pub fn (iter &RelPathComponents['a]) rest['a]() RelPath['a] {
	return RelPath['a]{ data: iter.data, start: iter.start, end: iter.end }
}

pub fn (mut iter RelPathComponents['a]) next['a]() ?RelPath['a] {
	if iter.start == iter.end { return none }
	mut end := iter.end
	for index in iter.start .. iter.end {
		if (*iter.data)[index] == `/` {
			end = index
			break
		}
	}
	result := RelPath['a]{ data: iter.data, start: iter.start, end: end }
	iter.start = if end == iter.end { end } else { end + 1 }
	return result
}

pub fn (mut iter RelPathComponents['a]) next_back['a]() ?RelPath['a] {
	if iter.start == iter.end { return none }
	mut start := iter.start
	for index := iter.end - 1; index >= iter.start; index-- {
		if (*iter.data)[index] == `/` {
			start = index + 1
			break
		}
	}
	result := RelPath['a]{ data: iter.data, start: start, end: iter.end }
	iter.end = if start == iter.start { start } else { start - 1 }
	return result
}

pub fn (mut iter RelPathAncestors['a]) next['a]() ?RelPath['a] {
	if iter.done { return none }
	result := RelPath['a]{ data: iter.data, start: iter.start, end: iter.front }
	if iter.front == iter.back {
		iter.done = true
	} else {
		mut previous := iter.start
		for index := iter.front - 1; index >= iter.start; index-- {
			if (*iter.data)[index] == `/` {
				previous = index
				break
			}
		}
		iter.front = previous
	}
	return result
}

pub fn (mut iter RelPathAncestors['a]) next_back['a]() ?RelPath['a] {
	if iter.done { return none }
	result := RelPath['a]{ data: iter.data, start: iter.start, end: iter.back }
	if iter.front == iter.back {
		iter.done = true
	} else {
		search_start := if iter.back == iter.start { iter.start } else { iter.back + 1 }
		mut next := iter.end
		for index in search_start .. iter.end {
			if (*iter.data)[index] == `/` {
				next = index
				break
			}
		}
		iter.back = next
	}
	return result
}
