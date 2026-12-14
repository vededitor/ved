// SPDX-License-Identifier: GPL-3.0-or-later
module sqlezbindable

import modules.storage.sqlezstatement
import sync.arc

pub struct ReadResult[T] implements Owned {
pub:
 value T
 next_index int
}
pub fn into_value[T](result ReadResult[T]) T { return result.value }

/// Define the number of columns that a type occupies in a query/database
pub fn column_count() int { return 1 }
pub fn optional_column_count(inner_count int) int { return inner_count }
pub fn array_column_count(inner_count int, count int) int { return inner_count * count }
pub fn unit_column_count() int { return 0 }
pub fn uuid_column_count() int { return 1 }

/// Bind values of different types to placeholders in a prepared SQL statement.
pub struct Codec['a, T] {
pub:
 count int = 1
 bind_value fn (&T, &sqlezstatement.Statement['a], int) !int @[required]
 read_value fn (mut sqlezstatement.Statement['a], int) !ReadResult[T] @[required]
}
pub fn bind['a, T](value &T, statement &sqlezstatement.Statement['a], start int, codec &Codec['a, T]) !int {
 return codec.bind_value(value, statement, start)!
}
pub fn column['a, T](mut statement sqlezstatement.Statement['a], start int, codec &Codec['a, T]) !ReadResult[T] {
 return codec.read_value(mut statement, start)!
}

pub fn bind_bool['a](value &bool, statement &sqlezstatement.Statement['a], start int) !int {
 number := if *value { 1 } else { 0 }
 return bind_i32(&number, statement, start) or { return error('Failed to bind bool at index ${start}: ${err.msg()}') }
}
pub fn column_bool['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[bool] {
 value := column_i32(mut statement, start) or { return error('Failed to read bool at index ${start}: ${err.msg()}') }
 return ReadResult[bool]{ value: value.value != 0, next_index: value.next_index }
}

pub fn bind_f64['a](value &f64, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_double(start, *value) or { return error('Failed to bind f64 at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_f64['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[f64] {
 value := statement.column_double(start) or { return error('Failed to parse f64 at index ${start}: ${err.msg()}') }
 return ReadResult[f64]{ value: f64(value), next_index: start + 1 }
}

pub fn bind_f32['a](value &f32, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_double(start, f64(*value)) or { return error('Failed to bind f64 at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_f32['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[f32] {
 value := statement.column_double(start) or { return error('Failed to parse f32 at index ${start}: ${err.msg()}') }
 return ReadResult[f32]{ value: f32(value), next_index: start + 1 }
}

pub fn bind_i32['a](value &int, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_int(start, *value) or { return error('Failed to bind i32 at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_i32['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[int] {
 value := statement.column_int(start)!
 return ReadResult[int]{ value: int(value), next_index: start + 1 }
}

pub fn bind_i64['a](value &i64, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_int64(start, *value) or { return error('Failed to bind i64 at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_i64['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[i64] {
 value := statement.column_int64(start)!
 return ReadResult[i64]{ value: i64(value), next_index: start + 1 }
}

pub fn bind_u64['a](value &u64, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_int64(start, i64(*value)) or { return error('Failed to bind i64 at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_u64['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[u64] {
 value := statement.column_int64(start)!
 return ReadResult[u64]{ value: u64(value), next_index: start + 1 }
}

pub fn bind_u32['a](value &u32, statement &sqlezstatement.Statement['a], start int) !int {
 number := i64(*value)
 return bind_i64(&number, statement, start) or { return error('Failed to bind usize at index ${start}: ${err.msg()}') }
}
pub fn column_u32['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[u32] {
 value := statement.column_int64(start)!
 return ReadResult[u32]{ value: u32(value), next_index: start + 1 }
}

pub fn bind_u16['a](value &u16, statement &sqlezstatement.Statement['a], start int) !int {
 number := i64(*value)
 return bind_i64(&number, statement, start) or { return error('Failed to bind usize at index ${start}: ${err.msg()}') }
}
pub fn column_u16['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[u16] {
 value := statement.column_int64(start)!
 return ReadResult[u16]{ value: u16(value), next_index: start + 1 }
}

pub fn bind_usize['a](value &uint, statement &sqlezstatement.Statement['a], start int) !int {
 number := i64(*value)
 return bind_i64(&number, statement, start) or { return error('Failed to bind usize at index ${start}: ${err.msg()}') }
}
pub fn column_usize['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[uint] {
 value := statement.column_int64(start)!
 return ReadResult[uint]{ value: uint(value), next_index: start + 1 }
}

pub fn bind_bytes['a](value &[]u8, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_blob(start, value) or { return error('Failed to bind &[u8] at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn bind_byte_vector['a](value &[]u8, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_blob(start, value) or { return error('Failed to bind Vec<u8> at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_byte_vector['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[[]u8] {
 snapshot := statement.column_blob(start) or { return error('Failed to read Vec<u8> at index ${start}: ${err.msg()}') }
 return ReadResult[[]u8]{ value: sqlezstatement.into_column(snapshot), next_index: start + 1 }
}

// Runtime-sized boundary for Rust's const-generic byte array. Construction checks
// the fixed extent; callers cannot mutate its length through this type.
pub struct FixedBytes implements Owned {
 bytes []u8
}
pub fn fixed_bytes(bytes []u8, count int) !FixedBytes {
 if bytes.len != count { return error('could not convert slice to array') }
 return FixedBytes{ bytes: bytes }
}
pub fn (value &FixedBytes) len() int { return value.bytes.len }
pub fn (value &'a FixedBytes) as_bytes['a]() &'a []u8 { return &value.bytes }
pub fn bind_fixed_bytes['a](value &FixedBytes, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_blob(start, &value.bytes) or { return error('Failed to bind &[u8; C] at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_fixed_bytes['a](mut statement sqlezstatement.Statement['a], start int, count int) !ReadResult[FixedBytes] {
 snapshot := statement.column_blob(start)!
 value := fixed_bytes(sqlezstatement.into_column(snapshot), count)!
 return ReadResult[FixedBytes]{ value: value, next_index: start + 1 }
}

pub fn bind_string['a](value &string, statement &sqlezstatement.Statement['a], start int) !int {
 statement.bind_text(start, value)!
 return start + 1
}
pub fn bind_str['a](value &string, statement &sqlezstatement.Statement['a], start int) !int { return bind_string(value, statement, start)! }
pub fn bind_arc_str['a](value &arc.Arc[string], statement &sqlezstatement.Statement['a], start int) !int { return bind_string(value.get(), statement, start)! }
pub fn column_string['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[string] {
 snapshot := statement.column_text(start)!
 return ReadResult[string]{ value: sqlezstatement.into_column(snapshot), next_index: start + 1 }
}
pub fn column_arc_str['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[arc.Arc[string]] {
 snapshot := statement.column_text(start)!
 return ReadResult[arc.Arc[string]]{ value: arc.new(sqlezstatement.into_column(snapshot)), next_index: start + 1 }
}

pub struct Optional[T] implements Owned {
pub:
 values []T
}
pub fn some[T](value T) Optional[T] { return Optional[T]{ values: [value] } }
pub fn absent[T]() Optional[T] { return Optional[T]{} }
pub fn (value &Optional[T]) is_none[T]() bool { return value.values.len == 0 }
pub fn bind_optional['a, T](value &Optional[T], statement &sqlezstatement.Statement['a], start int, codec &Codec['a, T]) !int {
 if value.values.len > 1 { return error('optional binding contains more than one value') }
 if value.values.len == 1 { return codec.bind_value(&value.values[0], statement, start)! }
 mut next := start
 for _ in 0 .. codec.count { statement.bind_null(next)!; next++ }
 return next
}
pub fn column_optional['a, T](mut statement sqlezstatement.Statement['a], start int, codec &Codec['a, T]) !ReadResult[Optional[T]] {
 if statement.column_type(start)! == .null { return ReadResult[Optional[T]]{ value: absent[T](), next_index: start + codec.count } }
 value := codec.read_value(mut statement, start)!
 next := value.next_index
 return ReadResult[Optional[T]]{ value: some(into_value(value)), next_index: next }
}
pub fn bind_array['a, T](values &[]T, statement &sqlezstatement.Statement['a], start int, codec &Codec['a, T]) !int {
 mut next := start
 for index := 0; index < values.len; index++ { next = codec.bind_value(&values[index], statement, next)! }
 return next
}

// Encoded OS paths stay bytes, including non-UTF-8 Unix filenames.
pub struct PathBuf implements Owned {
pub:
 bytes []u8
}
pub fn bind_path['a](value &PathBuf, statement &sqlezstatement.Statement['a], start int) !int { return bind_bytes(&value.bytes, statement, start)! }
pub fn bind_pathbuf['a](value &PathBuf, statement &sqlezstatement.Statement['a], start int) !int { return bind_path(value, statement, start)! }
pub fn bind_arc_path['a](value &arc.Arc[PathBuf], statement &sqlezstatement.Statement['a], start int) !int { return bind_path(value.get(), statement, start)! }
pub fn path_from_bytes(bytes &[]u8) !PathBuf {
 $if windows { return error('missing Windows path::try_from_bytes adapter') }
 return PathBuf{ bytes: bytes.clone() }
}
pub fn column_pathbuf['a](mut statement sqlezstatement.Statement['a], start int, decoder fn (&[]u8) !PathBuf) !ReadResult[PathBuf] {
 snapshot := statement.column_blob(start)!
 defer { drop_owned(snapshot) }
 return ReadResult[PathBuf]{ value: decoder(&snapshot.value)!, next_index: start + 1 }
}
pub fn column_arc_path['a](mut statement sqlezstatement.Statement['a], start int, decoder fn (&[]u8) !PathBuf) !ReadResult[arc.Arc[PathBuf]] {
 snapshot := statement.column_blob(start)!
 defer { drop_owned(snapshot) }
 return ReadResult[arc.Arc[PathBuf]]{ value: arc.new(decoder(&snapshot.value)!), next_index: start + 1 }
}
pub struct Uuid implements Copy { pub: bytes [16]u8 }
pub fn bind_uuid['a](value &Uuid, statement &sqlezstatement.Statement['a], start int) !int {
 bytes := value.bytes[..]
 statement.bind_blob(start, &bytes) or { return error('Failed to bind &[u8; C] at index ${start}: ${err.msg()}') }
 return start + 1
}
pub fn column_uuid['a](mut statement sqlezstatement.Statement['a], start int) !ReadResult[Uuid] {
 value := column_fixed_bytes(mut statement, start, 16)!
 defer { drop_owned(value) }
 mut bytes := [16]u8{}
 for index in 0 .. 16 { bytes[index] = value.value.bytes[index] }
 return ReadResult[Uuid]{ value: Uuid{ bytes: bytes }, next_index: value.next_index }
}
pub struct Unit implements Copy {}
/// Unit impls do nothing. This simplifies query macros
pub fn bind_unit['a](_ &Unit, _ &sqlezstatement.Statement['a], start int) !int { return start }
pub fn column_unit['a](mut _ sqlezstatement.Statement['a], start int) !ReadResult[Unit] { return ReadResult[Unit]{ value: Unit{}, next_index: start } }

pub fn bool_codec['a]() Codec['a, bool] { return Codec['a, bool]{ count: 1, bind_value: bind_bool, read_value: column_bool } }

pub fn f64_codec['a]() Codec['a, f64] { return Codec['a, f64]{ count: 1, bind_value: bind_f64, read_value: column_f64 } }

pub fn f32_codec['a]() Codec['a, f32] { return Codec['a, f32]{ count: 1, bind_value: bind_f32, read_value: column_f32 } }

pub fn i32_codec['a]() Codec['a, int] { return Codec['a, int]{ count: 1, bind_value: bind_i32, read_value: column_i32 } }

pub fn i64_codec['a]() Codec['a, i64] { return Codec['a, i64]{ count: 1, bind_value: bind_i64, read_value: column_i64 } }

pub fn u64_codec['a]() Codec['a, u64] { return Codec['a, u64]{ count: 1, bind_value: bind_u64, read_value: column_u64 } }

pub fn u32_codec['a]() Codec['a, u32] { return Codec['a, u32]{ count: 1, bind_value: bind_u32, read_value: column_u32 } }

pub fn u16_codec['a]() Codec['a, u16] { return Codec['a, u16]{ count: 1, bind_value: bind_u16, read_value: column_u16 } }

pub fn usize_codec['a]() Codec['a, uint] { return Codec['a, uint]{ count: 1, bind_value: bind_usize, read_value: column_usize } }

pub fn string_codec['a]() Codec['a, string] { return Codec['a, string]{ count: 1, bind_value: bind_string, read_value: column_string } }

pub fn byte_vector_codec['a]() Codec['a, []u8] { return Codec['a, []u8]{ count: 1, bind_value: bind_byte_vector, read_value: column_byte_vector } }

pub fn unit_codec['a]() Codec['a, Unit] { return Codec['a, Unit]{ count: 0, bind_value: bind_unit, read_value: column_unit } }

pub fn uuid_codec['a]() Codec['a, Uuid] { return Codec['a, Uuid]{ count: 1, bind_value: bind_uuid, read_value: column_uuid } }
