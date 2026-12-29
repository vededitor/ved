module sumtree

pub struct NoSummary {}

pub fn no_summary_zero() NoSummary { return NoSummary{} }

pub fn (_ &NoSummary) add_summary(_ &NoSummary) NoSummary { return NoSummary{} }

pub fn (_ &NoSummary) clone() NoSummary { return NoSummary{} }

pub struct ContextLessOperations[S] {
pub:
	zero fn () S       @[required]
	add  fn (&S, &S) S @[required]
}

pub fn (ops &ContextLessOperations[S]) zero_summary() S { return ops.zero() }

pub fn (ops &ContextLessOperations[S]) add_summary(value &S, summary &S) S {
	return ops.add(value, summary)
}

pub fn (ops &Operations[T, S, C, K]) summary_of(item &T, cx &C) S {
	return ops.item_summary(item, cx)
}

pub fn (ops &Operations[T, S, C, K]) key_of(item &T) K { return ops.item_key(item) }

pub fn (ops &Operations[T, S, C, K]) zero(cx &C) S { return ops.zero_summary(cx) }

pub fn (ops &Operations[T, S, C, K]) with_summary(value &S, summary &S, cx &C) S {
	return ops.add_summary(value, summary, cx)
}

pub fn contextless_zero[S, C](ops &ContextLessOperations[S], _ &C) S { return ops.zero() }

pub fn contextless_add[S, C](ops &ContextLessOperations[S], value &S, summary &S, _ &C) S {
	return ops.add(value, summary)
}

pub fn (ops &DimensionOps[S, C, D]) zero_dimension(cx &C) D { return ops.zero(cx) }

pub fn (ops &DimensionOps[S, C, D]) add_summary(value &D, summary &S, cx &C) D {
	return ops.add(value, summary, cx)
}

pub fn (ops &DimensionOps[S, C, D]) with_added_summary(value D, summary &S, cx &C) D {
	result := ops.add(&value, summary, cx)
	drop_owned(value)
	return result
}

pub fn (ops &DimensionOps[S, C, D]) from_summary(summary &S, cx &C) D {
	zero := ops.zero(cx)
	result := ops.add(&zero, summary, cx)
	drop_owned(zero)
	return result
}

pub fn summary_dimension[T, S, C, K](ops Operations[T, S, C, K]) DimensionOps[S, C, S] {
	return DimensionOps[S, C, S]{ zero: ops.zero_summary, clone_value: ops.clone_summary, add: ops.add_summary }
}

pub fn (target &SeekTarget[C, D]) cmp(position &D, cx &C) int {
	return target.compare(target.slot.pointer, position, cx)
}

pub fn ordered_cmp[D, C](value &D, position &D, compare fn (&D, &D) int, _ &C) int {
	return compare(value, position)
}

pub struct UnitDimension {}

pub fn unit_zero[C](_ &C) UnitDimension { return UnitDimension{} }

pub fn unit_add[S, C](_ &UnitDimension, _ &S, _ &C) UnitDimension { return UnitDimension{} }

pub struct Dimensions[A, B, E] {
pub:
	first  A
	second B
	third  E
}

pub fn dimensions_zero[S, C, A, B, E](first DimensionOps[S, C, A], second DimensionOps[S, C, B], third DimensionOps[S, C, E], cx &C) Dimensions[A, B, E] {
	return sumtree.Dimensions[A, B, E]{ first: first.zero(cx), second: second.zero(cx), third: third.zero(cx) }
}

pub fn dimensions_add[S, C, A, B, E](value &Dimensions[A, B, E], summary &S, first DimensionOps[S, C, A], second DimensionOps[S, C, B], third DimensionOps[S, C, E], cx &C) Dimensions[A, B, E] {
	return sumtree.Dimensions[A, B, E]{ first: first.add(&value.first, summary, cx), second: second.add(&value.second, summary, cx), third: third.add(&value.third, summary, cx) }
}

pub fn dimensions_cmp[C, A, B, E](target &SeekTarget[C, A], position &Dimensions[A, B, E], cx &C) int {
	return target.cmp(&position.first, cx)
}
