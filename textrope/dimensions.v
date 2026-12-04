// SPDX-License-Identifier: GPL-3.0-or-later
// Rust TextDimension is a compile-time V protocol; scalar usize uses int.
module textrope

pub struct Dimensions[A, B] {
pub mut:
	first  A
	second B
}

pub struct DimensionPair[K, V] {
pub mut:
	key   K
	value ?V
}

pub fn dimension_from_text_summary[T](summary &TextSummary) T {
	$if T is int {
		return summary.len
	} $else {
		prototype := T{}
		return prototype.from_text_summary(summary)
	}
}

pub fn dimension_from_chunk[T](chunk &Chunk) T {
	$if T is int {
		return chunk.text.len
	} $else {
		prototype := T{}
		return prototype.from_chunk(chunk)
	}
}

pub fn dimension_zero[T]() T { return dimension_from_text_summary[T](&TextSummary{}) }

pub fn dimension_add_assign[T](mut value T, other &T) {
	$if T is int {
		value += *other
	} $else {
		value.add_assign(other)
	}
}

pub fn dimension_add_summary[T](mut value T, summary &ChunkSummary) {
	other := dimension_from_text_summary[T](&summary.text)
	dimension_add_assign[T](mut value, &other)
}

pub fn dimension_cmp[T](a &T, b &T) int {
	$if T is int {
		return if *a < *b {
			-1
		} else if *a > *b {
			1
		} else {
			0
		}
	} $else $if T is f64 {
		return if *a < *b {
			-1
		} else if *a > *b {
			1
		} else {
			0
		}
	} $else {
		return a.cmp(b)
	}
}

pub fn dimension_partial_cmp[T](a &T, b &T) ?int {
	$if T is f64 {
		if *a != *a || *b != *b { return none }
	}
	return dimension_cmp[T](a, b)
}

pub fn dimension_sub[T](a &T, b &T) T {
	$if T is int {
		return *a - *b
	} $else {
		return a.sub(b)
	}
}

pub fn (_ &TextSummary) from_text_summary(summary &TextSummary) TextSummary { return *summary }

pub fn (_ &TextSummary) from_chunk(chunk &Chunk) TextSummary { return chunk.summary().text }

pub fn (_ &Point) from_text_summary(summary &TextSummary) Point { return summary.lines }

pub fn (_ &Point) from_chunk(chunk &Chunk) Point { return chunk.summary().text.lines }

pub fn (_ &PointUtf16) from_text_summary(summary &TextSummary) PointUtf16 {
	return summary.lines_utf16()
}

pub fn (_ &PointUtf16) from_chunk(chunk &Chunk) PointUtf16 {
	return chunk.summary().text.lines_utf16()
}

pub fn (_ &OffsetUtf16) from_text_summary(summary &TextSummary) OffsetUtf16 {
	return summary.len_utf16
}

pub fn (_ &OffsetUtf16) from_chunk(chunk &Chunk) OffsetUtf16 {
	return chunk.summary().text.len_utf16
}

pub fn (_ &Dimensions[A, B]) from_text_summary(summary &TextSummary) Dimensions[A, B] {
	return Dimensions[A, B]{ first: dimension_from_text_summary[A](summary), second: dimension_from_text_summary[B](summary) }
}

pub fn (_ &Dimensions[A, B]) from_chunk(chunk &Chunk) Dimensions[A, B] {
	return Dimensions[A, B]{ first: dimension_from_chunk[A](chunk), second: dimension_from_chunk[B](chunk) }
}

pub fn (mut value Dimensions[A, B]) add_assign(other &Dimensions[A, B]) {
	dimension_add_assign[A](mut value.first, &other.first)
	dimension_add_assign[B](mut value.second, &other.second)
}

pub fn default_dimension_pair[K, V]() DimensionPair[K, V] {
	return DimensionPair[K, V]{ key: K{}, value: V{} }
}

pub fn zero_dimension_pair[K, V]() DimensionPair[K, V] {
	return DimensionPair[K, V]{ key: dimension_zero[K](), value: dimension_zero[V]() }
}

pub fn (pair &DimensionPair[K, V]) cmp(other &DimensionPair[K, V]) int {
	return dimension_cmp[K](&pair.key, &other.key)
}

pub fn (pair &DimensionPair[K, V]) partial_cmp(other &DimensionPair[K, V]) ?int {
	return dimension_partial_cmp[K](&pair.key, &other.key)
}

pub fn (pair &DimensionPair[K, V]) eq(other &DimensionPair[K, V]) bool {
	return pair.key == other.key
}

pub fn (pair &DimensionPair[K, V]) sub(other &DimensionPair[K, V]) DimensionPair[K, V] {
	mut result := DimensionPair[K, V]{ key: dimension_sub[K](&pair.key, &other.key) }
	if a := pair.value {
		if b := other.value { result.value = dimension_sub[V](&a, &b) }
	}
	return result
}

pub fn (mut pair DimensionPair[K, V]) add_assign(other &DimensionPair[K, V]) {
	dimension_add_assign[K](mut pair.key, &other.key)
	if mut current := pair.value {
		if rhs := other.value {
			dimension_add_assign[V](mut current, &rhs)
			pair.value = current
		} else {
			pair.value = none
		}
	}
}

pub fn (mut pair DimensionPair[K, V]) add_summary(summary &ChunkSummary) {
	dimension_add_summary[K](mut pair.key, summary)
	if mut current := pair.value {
		dimension_add_summary[V](mut current, summary)
		pair.value = current
	}
}

pub fn (_ &DimensionPair[K, V]) from_chunk(chunk &Chunk) DimensionPair[K, V] {
	return DimensionPair[K, V]{ key: dimension_from_chunk[K](chunk), value: dimension_from_chunk[V](chunk) }
}

pub fn (_ &DimensionPair[K, V]) from_text_summary(summary &TextSummary) DimensionPair[K, V] {
	return DimensionPair[K, V]{ key: dimension_from_text_summary[K](summary), value: dimension_from_text_summary[V](summary) }
}

pub fn point_add_pair[D](mut value Point, pair &DimensionPair[Point, D]) {
	value.add_assign(&pair.key)
}

struct FoundChunk implements Copy {
	index int
	start TextSummary
	end   TextSummary
}

fn (rope &Rope) find_chunk[T](target T, bias Bias) FoundChunk {
	mut start := TextSummary{}
	for i, chunk in rope.owner.get().chunks {
		chunk_summary := chunk.summary()
		end := start.add(&chunk_summary.text)
		dimension := dimension_from_text_summary[T](&end)
		order := dimension_cmp[T](&dimension, &target)
		if order > 0 || (order == 0 && bias == .left) { return FoundChunk{i, start, end} }
		start = end
	}
	return FoundChunk{rope.owner.get().chunks.len, start, start}
}
