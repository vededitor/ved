// SPDX-License-Identifier: GPL-3.0-or-later
module sqlezbindable

import modules.storage.sqlezstatement

pub struct Tuple2[A, B] implements Owned {
pub:
 v1 A
 v2 B
}
pub fn tuple2_column_count['a, A, B](c1 &Codec['a, A], c2 &Codec['a, B]) int { return c1.count + c2.count }
pub fn bind_tuple2['a, A, B](value &Tuple2[A, B], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 return next
}
pub fn column_tuple2['a, A, B](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B]) !ReadResult[Tuple2[A, B]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 return ReadResult[Tuple2[A, B]]{ value: Tuple2[A, B]{ v1: into_value(r1), v2: into_value(r2) }, next_index: next }
}

pub struct Tuple3[A, B, C] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
}
pub fn tuple3_column_count['a, A, B, C](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C]) int { return c1.count + c2.count + c3.count }
pub fn bind_tuple3['a, A, B, C](value &Tuple3[A, B, C], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 return next
}
pub fn column_tuple3['a, A, B, C](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C]) !ReadResult[Tuple3[A, B, C]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 return ReadResult[Tuple3[A, B, C]]{ value: Tuple3[A, B, C]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3) }, next_index: next }
}

pub struct Tuple4[A, B, C, D] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
 v4 D
}
pub fn tuple4_column_count['a, A, B, C, D](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D]) int { return c1.count + c2.count + c3.count + c4.count }
pub fn bind_tuple4['a, A, B, C, D](value &Tuple4[A, B, C, D], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 next = c4.bind_value(&value.v4, statement, next)!
 return next
}
pub fn column_tuple4['a, A, B, C, D](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D]) !ReadResult[Tuple4[A, B, C, D]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 r4 := c4.read_value(mut statement, next)!
 next = r4.next_index
 return ReadResult[Tuple4[A, B, C, D]]{ value: Tuple4[A, B, C, D]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3), v4: into_value(r4) }, next_index: next }
}

pub struct Tuple5[A, B, C, D, E] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
 v4 D
 v5 E
}
pub fn tuple5_column_count['a, A, B, C, D, E](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E]) int { return c1.count + c2.count + c3.count + c4.count + c5.count }
pub fn bind_tuple5['a, A, B, C, D, E](value &Tuple5[A, B, C, D, E], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 next = c4.bind_value(&value.v4, statement, next)!
 next = c5.bind_value(&value.v5, statement, next)!
 return next
}
pub fn column_tuple5['a, A, B, C, D, E](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E]) !ReadResult[Tuple5[A, B, C, D, E]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 r4 := c4.read_value(mut statement, next)!
 next = r4.next_index
 r5 := c5.read_value(mut statement, next)!
 next = r5.next_index
 return ReadResult[Tuple5[A, B, C, D, E]]{ value: Tuple5[A, B, C, D, E]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3), v4: into_value(r4), v5: into_value(r5) }, next_index: next }
}

pub struct Tuple6[A, B, C, D, E, F] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
 v4 D
 v5 E
 v6 F
}
pub fn tuple6_column_count['a, A, B, C, D, E, F](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F]) int { return c1.count + c2.count + c3.count + c4.count + c5.count + c6.count }
pub fn bind_tuple6['a, A, B, C, D, E, F](value &Tuple6[A, B, C, D, E, F], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 next = c4.bind_value(&value.v4, statement, next)!
 next = c5.bind_value(&value.v5, statement, next)!
 next = c6.bind_value(&value.v6, statement, next)!
 return next
}
pub fn column_tuple6['a, A, B, C, D, E, F](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F]) !ReadResult[Tuple6[A, B, C, D, E, F]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 r4 := c4.read_value(mut statement, next)!
 next = r4.next_index
 r5 := c5.read_value(mut statement, next)!
 next = r5.next_index
 r6 := c6.read_value(mut statement, next)!
 next = r6.next_index
 return ReadResult[Tuple6[A, B, C, D, E, F]]{ value: Tuple6[A, B, C, D, E, F]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3), v4: into_value(r4), v5: into_value(r5), v6: into_value(r6) }, next_index: next }
}

pub struct Tuple7[A, B, C, D, E, F, G] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
 v4 D
 v5 E
 v6 F
 v7 G
}
pub fn tuple7_column_count['a, A, B, C, D, E, F, G](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G]) int { return c1.count + c2.count + c3.count + c4.count + c5.count + c6.count + c7.count }
pub fn bind_tuple7['a, A, B, C, D, E, F, G](value &Tuple7[A, B, C, D, E, F, G], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 next = c4.bind_value(&value.v4, statement, next)!
 next = c5.bind_value(&value.v5, statement, next)!
 next = c6.bind_value(&value.v6, statement, next)!
 next = c7.bind_value(&value.v7, statement, next)!
 return next
}
pub fn column_tuple7['a, A, B, C, D, E, F, G](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G]) !ReadResult[Tuple7[A, B, C, D, E, F, G]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 r4 := c4.read_value(mut statement, next)!
 next = r4.next_index
 r5 := c5.read_value(mut statement, next)!
 next = r5.next_index
 r6 := c6.read_value(mut statement, next)!
 next = r6.next_index
 r7 := c7.read_value(mut statement, next)!
 next = r7.next_index
 return ReadResult[Tuple7[A, B, C, D, E, F, G]]{ value: Tuple7[A, B, C, D, E, F, G]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3), v4: into_value(r4), v5: into_value(r5), v6: into_value(r6), v7: into_value(r7) }, next_index: next }
}

pub struct Tuple8[A, B, C, D, E, F, G, H] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
 v4 D
 v5 E
 v6 F
 v7 G
 v8 H
}
pub fn tuple8_column_count['a, A, B, C, D, E, F, G, H](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G], c8 &Codec['a, H]) int { return c1.count + c2.count + c3.count + c4.count + c5.count + c6.count + c7.count + c8.count }
pub fn bind_tuple8['a, A, B, C, D, E, F, G, H](value &Tuple8[A, B, C, D, E, F, G, H], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G], c8 &Codec['a, H]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 next = c4.bind_value(&value.v4, statement, next)!
 next = c5.bind_value(&value.v5, statement, next)!
 next = c6.bind_value(&value.v6, statement, next)!
 next = c7.bind_value(&value.v7, statement, next)!
 next = c8.bind_value(&value.v8, statement, next)!
 return next
}
pub fn column_tuple8['a, A, B, C, D, E, F, G, H](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G], c8 &Codec['a, H]) !ReadResult[Tuple8[A, B, C, D, E, F, G, H]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 r4 := c4.read_value(mut statement, next)!
 next = r4.next_index
 r5 := c5.read_value(mut statement, next)!
 next = r5.next_index
 r6 := c6.read_value(mut statement, next)!
 next = r6.next_index
 r7 := c7.read_value(mut statement, next)!
 next = r7.next_index
 r8 := c8.read_value(mut statement, next)!
 next = r8.next_index
 return ReadResult[Tuple8[A, B, C, D, E, F, G, H]]{ value: Tuple8[A, B, C, D, E, F, G, H]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3), v4: into_value(r4), v5: into_value(r5), v6: into_value(r6), v7: into_value(r7), v8: into_value(r8) }, next_index: next }
}

pub struct Tuple9[A, B, C, D, E, F, G, H, I] implements Owned {
pub:
 v1 A
 v2 B
 v3 C
 v4 D
 v5 E
 v6 F
 v7 G
 v8 H
 v9 I
}
pub fn tuple9_column_count['a, A, B, C, D, E, F, G, H, I](c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G], c8 &Codec['a, H], c9 &Codec['a, I]) int { return c1.count + c2.count + c3.count + c4.count + c5.count + c6.count + c7.count + c8.count + c9.count }
pub fn bind_tuple9['a, A, B, C, D, E, F, G, H, I](value &Tuple9[A, B, C, D, E, F, G, H, I], statement &sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G], c8 &Codec['a, H], c9 &Codec['a, I]) !int {
 mut next := start
 next = c1.bind_value(&value.v1, statement, next)!
 next = c2.bind_value(&value.v2, statement, next)!
 next = c3.bind_value(&value.v3, statement, next)!
 next = c4.bind_value(&value.v4, statement, next)!
 next = c5.bind_value(&value.v5, statement, next)!
 next = c6.bind_value(&value.v6, statement, next)!
 next = c7.bind_value(&value.v7, statement, next)!
 next = c8.bind_value(&value.v8, statement, next)!
 next = c9.bind_value(&value.v9, statement, next)!
 return next
}
pub fn column_tuple9['a, A, B, C, D, E, F, G, H, I](mut statement sqlezstatement.Statement['a], start int, c1 &Codec['a, A], c2 &Codec['a, B], c3 &Codec['a, C], c4 &Codec['a, D], c5 &Codec['a, E], c6 &Codec['a, F], c7 &Codec['a, G], c8 &Codec['a, H], c9 &Codec['a, I]) !ReadResult[Tuple9[A, B, C, D, E, F, G, H, I]] {
 mut next := start
 r1 := c1.read_value(mut statement, next)!
 next = r1.next_index
 r2 := c2.read_value(mut statement, next)!
 next = r2.next_index
 r3 := c3.read_value(mut statement, next)!
 next = r3.next_index
 r4 := c4.read_value(mut statement, next)!
 next = r4.next_index
 r5 := c5.read_value(mut statement, next)!
 next = r5.next_index
 r6 := c6.read_value(mut statement, next)!
 next = r6.next_index
 r7 := c7.read_value(mut statement, next)!
 next = r7.next_index
 r8 := c8.read_value(mut statement, next)!
 next = r8.next_index
 r9 := c9.read_value(mut statement, next)!
 next = r9.next_index
 return ReadResult[Tuple9[A, B, C, D, E, F, G, H, I]]{ value: Tuple9[A, B, C, D, E, F, G, H, I]{ v1: into_value(r1), v2: into_value(r2), v3: into_value(r3), v4: into_value(r4), v5: into_value(r5), v6: into_value(r6), v7: into_value(r7), v8: into_value(r8), v9: into_value(r9) }, next_index: next }
}

// V supports at most nine type parameters. The ten-element Rust tuple is two
// typed five-element tuples; each half's codec retains the element order.
pub struct Tuple10[L, R] implements Owned { pub: first L last R }
pub fn tuple10_column_count['a, L, R](left &Codec['a, L], right &Codec['a, R]) int { return left.count + right.count }
pub fn bind_tuple10['a, L, R](value &Tuple10[L, R], statement &sqlezstatement.Statement['a], start int, left &Codec['a, L], right &Codec['a, R]) !int {
 next := left.bind_value(&value.first, statement, start)!
 return right.bind_value(&value.last, statement, next)!
}
pub fn column_tuple10['a, L, R](mut statement sqlezstatement.Statement['a], start int, left &Codec['a, L], right &Codec['a, R]) !ReadResult[Tuple10[L, R]] {
 first := left.read_value(mut statement, start)!
 last := right.read_value(mut statement, first.next_index)!
 next := last.next_index
 return ReadResult[Tuple10[L, R]]{ value: Tuple10[L, R]{ first: into_value(first), last: into_value(last) }, next_index: next }
}
