// SPDX-License-Identifier: GPL-3.0-or-later
module sqlezbindable
import modules.storage.sqlezstatement
import sync.arc

fn test_scalar_numeric_bindings_round_trip_and_casts() {
 connection := sqlezstatement.open_memory()!
 query := 'select ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9'
 mut statement := sqlezstatement.prepare(&connection, &query)!
 value_bool := true
 value_f64 := f64(3.5)
 value_f32 := f32(-1.25)
 value_i32 := -42
 value_i64 := i64(-9000000000)
 value_u64 := ~u64(0)
 value_u32 := ~u32(0)
 value_u16 := ~u16(0)
 value_usize := ~uint(0)
 assert bind_bool(&value_bool, &statement, 1)! == 2
 assert bind_f64(&value_f64, &statement, 2)! == 3
 assert bind_f32(&value_f32, &statement, 3)! == 4
 assert bind_i32(&value_i32, &statement, 4)! == 5
 assert bind_i64(&value_i64, &statement, 5)! == 6
 assert bind_u64(&value_u64, &statement, 6)! == 7
 assert bind_u32(&value_u32, &statement, 7)! == 8
 assert bind_u16(&value_u16, &statement, 8)! == 9
 assert bind_usize(&value_usize, &statement, 9)! == 10
 assert statement.step()! == .row
 assert column_bool(mut statement, 0)!.value
 assert column_f64(mut statement, 1)!.value == value_f64
 assert column_f32(mut statement, 2)!.value == value_f32
 assert column_i32(mut statement, 3)!.value == value_i32
 assert column_i64(mut statement, 4)!.value == value_i64
 assert column_u64(mut statement, 5)!.value == value_u64
 assert column_u32(mut statement, 6)!.value == value_u32
 assert column_u16(mut statement, 7)!.value == value_u16
 assert column_usize(mut statement, 8)!.value == value_usize
}

fn test_owned_columns_survive_statement_and_input_lifetimes() {
 connection := sqlezstatement.open_memory()!
 query := 'select ?1, ?2, ?3, ?4'
 mut statement := sqlezstatement.prepare(&connection, &query)!
 text := 'a\x00b'.to_owned()
 bytes := [u8(0), 255, 42]
 shared_text := arc.new('shared text'.to_owned())
 fixed := fixed_bytes([u8(9), 8, 7], 3)!
 bind_string(&text, &statement, 1)!
 bind_bytes(&bytes, &statement, 2)!
 bind_arc_str(&shared_text, &statement, 3)!
 bind_fixed_bytes(&fixed, &statement, 4)!
 assert text.len == 3
 assert bytes[1] == 255
 assert statement.step()! == .row
 result_text := column_string(mut statement, 0)!
 result_bytes := column_byte_vector(mut statement, 1)!
 result_arc := column_arc_str(mut statement, 2)!
 result_fixed := column_fixed_bytes(mut statement, 3, 3)!
 drop_owned(statement)
 assert result_text.value == text
 assert result_bytes.value == bytes
 assert *result_arc.value.get() == 'shared text'
 assert *result_fixed.value.as_bytes() == [u8(9), 8, 7]
}

fn test_optional_width_array_binding_and_unit() {
 connection := sqlezstatement.open_memory()!
 query := 'select ?1, ?2, ?3'
 mut statement := sqlezstatement.prepare(&connection, &query)!
 codec := i32_codec()
 values := [1, 2, 3]
 assert bind_array(&values, &statement, 1, &codec)! == 4
 assert statement.step()! == .row
 assert column_i32(mut statement, 0)!.value == 1
 statement.reset()
 optional := absent[int]()
 pair_width := Codec[int]{count: 2, bind_value: bind_i32, read_value: column_i32}
 assert bind_optional(&optional, &statement, 1, &pair_width)! == 3
 some_value := some(7)
 assert bind_optional(&some_value, &statement, 3, &codec)! == 4
 assert statement.step()! == .row
 null_result := column_optional(mut statement, 0, &pair_width)!
 assert null_result.value.is_none()
 assert null_result.next_index == 2
 value_result := column_optional(mut statement, 2, &codec)!
 assert value_result.value.values == [7]
 assert bind_unit(&Unit{}, &statement, 27)! == 27
 assert column_unit(mut statement, 27)!.next_index == 27
 assert unit_column_count() == 0
 assert optional_column_count(3) == 3
 assert array_column_count(3, 4) == 12
}

fn test_paths_uuid_and_fixed_byte_length_failure() {
 connection := sqlezstatement.open_memory()!
 query := 'select ?1, ?2'
 mut statement := sqlezstatement.prepare(&connection, &query)!
 path := PathBuf{bytes: [u8(47), 255, 0, 120]}
 uuid := Uuid{bytes: [u8(0), 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]!}
 assert bind_pathbuf(&path, &statement, 1)! == 2
 assert bind_uuid(&uuid, &statement, 2)! == 3
 assert statement.step()! == .row
 decoded_path := column_pathbuf(mut statement, 0, path_from_bytes)!
 assert decoded_path.value.bytes == path.bytes
 decoded_uuid := column_uuid(mut statement, 1)!
 assert decoded_uuid.value.bytes == uuid.bytes
 column_fixed_bytes(mut statement, 0, 5) or { assert err.msg() == 'could not convert slice to array'; return }
 assert false
}

fn test_scalar_binding_errors_preserve_source_context() {
 connection := sqlezstatement.open_memory()!
 query := 'select 1'
 statement := sqlezstatement.prepare(&connection, &query)!
 truth := true
 bind_bool(&truth, &statement, 1) or {
  assert err.msg().contains('Failed to bind bool at index 1')
  assert err.msg().contains('Failed to bind i32 at index 1')
  return
 }
 assert false
}

fn test_tuple_arities_two_through_nine_sequence_every_column() {
 connection := sqlezstatement.open_memory()!
 codec := i32_codec()
 {
  query := 'select ?1, ?2'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple2[int, int]{ v1: 1, v2: 2 }
  assert tuple2_column_count(&codec, &codec) == 2
  assert bind_tuple2(&value, &statement, 1, &codec, &codec)! == 3
  assert statement.step()! == .row
  row := column_tuple2(mut statement, 0, &codec, &codec)!
  assert row.next_index == 2
  assert row.value.v1 == 1
  assert row.value.v2 == 2
 }
 {
  query := 'select ?1, ?2, ?3'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple3[int, int, int]{ v1: 1, v2: 2, v3: 3 }
  assert tuple3_column_count(&codec, &codec, &codec) == 3
  assert bind_tuple3(&value, &statement, 1, &codec, &codec, &codec)! == 4
  assert statement.step()! == .row
  row := column_tuple3(mut statement, 0, &codec, &codec, &codec)!
  assert row.next_index == 3
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
 }
 {
  query := 'select ?1, ?2, ?3, ?4'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple4[int, int, int, int]{ v1: 1, v2: 2, v3: 3, v4: 4 }
  assert tuple4_column_count(&codec, &codec, &codec, &codec) == 4
  assert bind_tuple4(&value, &statement, 1, &codec, &codec, &codec, &codec)! == 5
  assert statement.step()! == .row
  row := column_tuple4(mut statement, 0, &codec, &codec, &codec, &codec)!
  assert row.next_index == 4
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
  assert row.value.v4 == 4
 }
 {
  query := 'select ?1, ?2, ?3, ?4, ?5'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple5[int, int, int, int, int]{ v1: 1, v2: 2, v3: 3, v4: 4, v5: 5 }
  assert tuple5_column_count(&codec, &codec, &codec, &codec, &codec) == 5
  assert bind_tuple5(&value, &statement, 1, &codec, &codec, &codec, &codec, &codec)! == 6
  assert statement.step()! == .row
  row := column_tuple5(mut statement, 0, &codec, &codec, &codec, &codec, &codec)!
  assert row.next_index == 5
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
  assert row.value.v4 == 4
  assert row.value.v5 == 5
 }
 {
  query := 'select ?1, ?2, ?3, ?4, ?5, ?6'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple6[int, int, int, int, int, int]{ v1: 1, v2: 2, v3: 3, v4: 4, v5: 5, v6: 6 }
  assert tuple6_column_count(&codec, &codec, &codec, &codec, &codec, &codec) == 6
  assert bind_tuple6(&value, &statement, 1, &codec, &codec, &codec, &codec, &codec, &codec)! == 7
  assert statement.step()! == .row
  row := column_tuple6(mut statement, 0, &codec, &codec, &codec, &codec, &codec, &codec)!
  assert row.next_index == 6
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
  assert row.value.v4 == 4
  assert row.value.v5 == 5
  assert row.value.v6 == 6
 }
 {
  query := 'select ?1, ?2, ?3, ?4, ?5, ?6, ?7'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple7[int, int, int, int, int, int, int]{ v1: 1, v2: 2, v3: 3, v4: 4, v5: 5, v6: 6, v7: 7 }
  assert tuple7_column_count(&codec, &codec, &codec, &codec, &codec, &codec, &codec) == 7
  assert bind_tuple7(&value, &statement, 1, &codec, &codec, &codec, &codec, &codec, &codec, &codec)! == 8
  assert statement.step()! == .row
  row := column_tuple7(mut statement, 0, &codec, &codec, &codec, &codec, &codec, &codec, &codec)!
  assert row.next_index == 7
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
  assert row.value.v4 == 4
  assert row.value.v5 == 5
  assert row.value.v6 == 6
  assert row.value.v7 == 7
 }
 {
  query := 'select ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple8[int, int, int, int, int, int, int, int]{ v1: 1, v2: 2, v3: 3, v4: 4, v5: 5, v6: 6, v7: 7, v8: 8 }
  assert tuple8_column_count(&codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec) == 8
  assert bind_tuple8(&value, &statement, 1, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec)! == 9
  assert statement.step()! == .row
  row := column_tuple8(mut statement, 0, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec)!
  assert row.next_index == 8
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
  assert row.value.v4 == 4
  assert row.value.v5 == 5
  assert row.value.v6 == 6
  assert row.value.v7 == 7
  assert row.value.v8 == 8
 }
 {
  query := 'select ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9'
  mut statement := sqlezstatement.prepare(&connection, &query)!
  value := Tuple9[int, int, int, int, int, int, int, int, int]{ v1: 1, v2: 2, v3: 3, v4: 4, v5: 5, v6: 6, v7: 7, v8: 8, v9: 9 }
  assert tuple9_column_count(&codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec) == 9
  assert bind_tuple9(&value, &statement, 1, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec)! == 10
  assert statement.step()! == .row
  row := column_tuple9(mut statement, 0, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec, &codec)!
  assert row.next_index == 9
  assert row.value.v1 == 1
  assert row.value.v2 == 2
  assert row.value.v3 == 3
  assert row.value.v4 == 4
  assert row.value.v5 == 5
  assert row.value.v6 == 6
  assert row.value.v7 == 7
  assert row.value.v8 == 8
  assert row.value.v9 == 9
 }
}

fn bind_five['a](value &Tuple5[int, int, int, int, int], statement &sqlezstatement.Statement['a], start int) !int {
 codec := i32_codec()
 return bind_tuple5(value, statement, start, &codec, &codec, &codec, &codec, &codec)!
}
fn read_five['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[Tuple5[int, int, int, int, int]] {
 codec := i32_codec()
 return column_tuple5(mut statement, start, &codec, &codec, &codec, &codec, &codec)!
}
fn test_ten_field_tuple_uses_two_fully_typed_halves() {
 connection := sqlezstatement.open_memory()!
 query := 'select ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10'
 mut statement := sqlezstatement.prepare(&connection, &query)!
 codec := Codec[Tuple5[int, int, int, int, int]]{count: 5, bind_value: bind_five, read_value: read_five}
 value := Tuple10[Tuple5[int, int, int, int, int], Tuple5[int, int, int, int, int]]{
  first: Tuple5[int, int, int, int, int]{1, 2, 3, 4, 5}
  last: Tuple5[int, int, int, int, int]{6, 7, 8, 9, 10}
 }
 assert tuple10_column_count(&codec, &codec) == 10
 assert bind_tuple10(&value, &statement, 1, &codec, &codec)! == 11
 assert statement.step()! == .row
 row := column_tuple10(mut statement, 0, &codec, &codec)!
 assert row.next_index == 10
 assert row.value.first.v1 == 1
 assert row.value.first.v5 == 5
 assert row.value.last.v1 == 6
 assert row.value.last.v5 == 10
}
