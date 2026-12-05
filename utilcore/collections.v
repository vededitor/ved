// SPDX-License-Identifier: GPL-3.0-or-later
module utilcore

// Extend a sorted vector with a sorted sequence of items, maintaining the vector's sort order and
// enforcing a maximum length. This also de-duplicates items. Sort the items according to the given callback. Before calling this,
// both `vec` and `new_items` should already be sorted according to the `cmp` comparator.
pub fn extend_sorted[T](mut values []T, new_items []T, limit u64, compare fn (&T, &T) int) {
	mut incoming := new_items
	mut start_index := 0
	for incoming.len > 0 {
		item := incoming.pop_left()
		mut low := start_index
		mut high := values.len
		mut found := false
		for low < high {
			middle := low + (high - low) / 2
			ordering := compare(&values[middle], &item)
			if ordering < 0 {
				low = middle + 1
			} else if ordering > 0 {
				high = middle
			} else {
				found = true
				break
			}
		}
		if found { continue }
		index := low
		if u64(values.len) < limit {
			values.insert(index, item)
		} else if index < values.len {
			values.delete_last()
			values.insert(index, item)
		}
		start_index = index
	}
}

pub struct UsizeRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct WrappedRange implements Copy {
mut:
	first_start  u64
	first_end    u64
	second_start u64
	second_end   u64
}

pub fn (mut values WrappedRange) next() ?u64 {
	if values.first_start < values.first_end {
		value := values.first_start
		values.first_start++
		return value
	}
	if values.second_start < values.second_end {
		value := values.second_start
		values.second_start++
		return value
	}
	return none
}

fn contiguous(start u64, end u64) WrappedRange {
	return WrappedRange{ first_start: start, first_end: end }
}

fn chained(first_end u64, second_start u64, second_end u64) WrappedRange {
	return WrappedRange{ first_end: first_end, second_start: second_start, second_end: second_end }
}

pub fn expanded_and_wrapped_usize_range(range UsizeRange, additional_before u64, additional_after u64, wrap_length u64) WrappedRange {
	start_wraps := range.start < additional_before
	end_wraps := wrap_length < range.end + additional_after
	if start_wraps && end_wraps { return contiguous(0, wrap_length) }
	if start_wraps {
		sum := range.start + wrap_length
		wrapped_start := if sum > additional_before { sum - additional_before } else { u64(0) }
		if wrapped_start <= range.end { return contiguous(0, wrap_length) }
		return chained(range.end + additional_after, wrapped_start, wrap_length)
	}
	if end_wraps {
		wrapped_end := range.end + additional_after - wrap_length
		if range.start <= wrapped_end { return contiguous(0, wrap_length) }
		return chained(wrapped_end, range.start - additional_before, wrap_length)
	}
	return contiguous(range.start - additional_before, range.end + additional_after)
}

pub struct OutwardRange implements Copy {
	start             u64
	additional_before u64
	additional_after  u64
	wrap_length       u64
mut:
	count         u64
	after_offset  u64 = 1
	before_offset u64 = 1
}

// Yields `[i, i + 1, i - 1, i + 2, ..]`, each modulo `wrap_length` and bounded by
// `additional_before` and `additional_after`. If the wrapping causes overlap, duplicates are not
// emitted. If wrap_length is 0, nothing is yielded.
pub fn wrapped_usize_outward_from(start u64, additional_before u64, additional_after u64, wrap_length u64) OutwardRange {
	return OutwardRange{ start: start, additional_before: additional_before, additional_after: additional_after, wrap_length: wrap_length }
}

pub fn (mut values OutwardRange) next() ?u64 {
	values.count++
	if values.count > values.wrap_length { return none }
	if values.count == 1 { return values.start % values.wrap_length }
	if values.after_offset <= values.additional_after && values.after_offset <= values.before_offset {
		value := (values.start + values.after_offset) % values.wrap_length
		values.after_offset++
		return value
	}
	if values.before_offset <= values.additional_before {
		value := (values.start + values.wrap_length - values.before_offset) % values.wrap_length
		values.before_offset++
		return value
	}
	if values.after_offset <= values.additional_after {
		value := (values.start + values.after_offset) % values.wrap_length
		values.after_offset++
		return value
	}
	return none
}

pub struct Range[T] implements IClone {
pub:
	start T
	end   T
}

pub struct InclusiveRange[T] implements IClone {
pub:
	start T
	end   T
}

fn clone_endpoint[T](value &T) T {
	$if T is $int || T is bool || T is rune || T is $enum {
		return *value
	} $else {
		return value.clone()
	}
}

// Ord is represented by V's typed comparison operators on the instantiated endpoint type.
pub fn (range &Range[T]) sorted[T]() Range[T] {
	if range.start <= range.end {
		return Range[T]{ start: clone_endpoint(&range.start), end: clone_endpoint(&range.end) }
	}
	return Range[T]{ start: clone_endpoint(&range.end), end: clone_endpoint(&range.start) }
}

pub fn (range &Range[T]) to_inclusive[T]() InclusiveRange[T] {
	return InclusiveRange[T]{ start: clone_endpoint(&range.start), end: clone_endpoint(&range.end) }
}

pub fn (range &Range[T]) overlaps[T](other &Range[T]) bool {
	return range.start < other.end && other.start < range.end
}

pub fn (range &Range[T]) contains_inclusive[T](other &Range[T]) bool {
	return range.start <= other.start && other.end <= range.end
}

pub fn (range &InclusiveRange[T]) sorted[T]() InclusiveRange[T] {
	if range.start <= range.end {
		return InclusiveRange[T]{ start: clone_endpoint(&range.start), end: clone_endpoint(&range.end) }
	}
	return InclusiveRange[T]{ start: clone_endpoint(&range.end), end: clone_endpoint(&range.start) }
}

pub fn (range &InclusiveRange[T]) to_inclusive[T]() InclusiveRange[T] { return range.clone() }

pub fn (range &InclusiveRange[T]) overlaps[T](other &Range[T]) bool {
	return range.start < other.end && other.start <= range.end
}

pub fn (range &InclusiveRange[T]) contains_inclusive[T](other &Range[T]) bool {
	return range.start <= other.start && other.end <= range.end
}

// The trait's four declarations are expressed by both sets of generic methods above.
pub fn default_value[T](factory fn () T) T { return factory() }

pub enum ConnectionState {
	timeout
	connection_reset
	result
}

pub struct ConnectionResult[T] implements Owned {
pub:
	state ConnectionState
mut:
	values []T
	errors []string
}

pub fn connection_timeout[T]() ConnectionResult[T] { return ConnectionResult[T]{ state: .timeout } }

pub fn connection_reset[T]() ConnectionResult[T] {
	return ConnectionResult[T]{ state: .connection_reset }
}

pub struct ResultValue[T] implements Owned {
pub:
	values []T
	errors []string
}

pub fn connection_from[T](result ResultValue[T]) ConnectionResult[T] {
	return ConnectionResult[T]{ state: .result, values: result.values, errors: result.errors }
}

pub fn (result ConnectionResult[T]) into_response[T]() !T {
	mut owned := result
	if owned.state == .timeout { return error('Request timed out') }
	if owned.state == .connection_reset { return error('Server reset the connection') }
	if owned.errors.len > 0 { return error(owned.errors[0].clone()) }
	return owned.values.pop()
}
