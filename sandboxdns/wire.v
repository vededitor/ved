// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxdns

pub struct Question implements Owned {
pub:
 name string
 record_type u16
 class u16
 /// Where the question ends in the query.
 end int
}
pub struct AnswerRecord implements Owned {
pub:
 record_type u16
 data []u8
}
fn read_u16(bytes &[]u8, offset int) ?u16 {
 if offset < 0 || offset > bytes.len - 2 { return none }
 return (u16(bytes[offset]) << 8) | u16(bytes[offset + 1])
}
fn append_u16(mut bytes []u8, value u16) { bytes << u8(value >> 8); bytes << u8(value) }
fn append_u32(mut bytes []u8, value u32) { bytes << u8(value >> 24); bytes << u8(value >> 16); bytes << u8(value >> 8); bytes << u8(value) }

/// The response to one query, if it is one.
pub fn answer(sandbox &Sandbox, query &[]u8) ?[]u8 {
 flags := read_u16(query, 2) or { return none }
 if flags & 0x8000 != 0 { return none }
 opcode := (flags >> 11) & 0xf
 count := read_u16(query, 4) or { return none }
 if opcode != 0 { return response(query, not_implemented, none, none) }
 if count != 1 { return response(query, format_error, none, none) }
 question := parse_question(query, sandbox.state.get().host.normalize) or { return response(query, format_error, none, none) }
 defer { drop_owned(question) }
 echoed := query[12 .. question.end]
 if question.class != class_in { return response(query, not_implemented, &echoed, none) }
 if question.record_type == type_ptr {
  name := reverse_lookup(sandbox, &question.name) or { return response(query, name_error, &echoed, none) }
  record := AnswerRecord{record_type: type_ptr, data: encode_name(&name)}
  return response(query, 0, &echoed, &record)
 }
 address := resolve(sandbox, &question.name) or { return response(query, name_error, &echoed, none) }
 if question.record_type == type_a || question.record_type == type_any {
  record := AnswerRecord{record_type: type_a, data: address.octets()}
  return response(query, 0, &echoed, &record)
 }
 // The name exists, but has no records of this type.
 return response(query, 0, &echoed, none)
}

pub fn parse_question(query &[]u8, normalize fn (&string) string) ?Question {
 mut position := 12
 mut labels := []string{}
 for {
  if position >= query.len { return none }
  length := int(query[position])
  position++
  if length == 0 { break }
  // Longer "labels" are compression pointers, which questions don't use.
  if length > 63 || position > query.len - length { return none }
  label := query[position .. position + length]
  position += length
  if u8(`.`) in label { return none }
  labels << utf8_lossy(&label)
 }
 record_type := read_u16(query, position) or { return none }
 class := read_u16(query, position + 2) or { return none }
 joined := labels.join('.')
 return Question{name: normalize(&joined), record_type: record_type, class: class, end: position + 4}
}

pub fn response(query &[]u8, code u16, question ?&[]u8, record ?&AnswerRecord) []u8 {
 assert query.len >= 4
 query_flags := (u16(query[2]) << 8) | u16(query[3])
 // A response, with the query's opcode and "recursion desired", and
 // recursion available.
 flags := u16(0x8000) | (query_flags & 0x7800) | (query_flags & 0x0100) | 0x0080 | code
 mut message := query[0 .. 2].clone()
 append_u16(mut message, flags)
 append_u16(mut message, if question != none { u16(1) } else { u16(0) })
 append_u16(mut message, if record != none { u16(1) } else { u16(0) })
 message << [u8(0), 0, 0, 0]
 if bytes := question { message << *bytes }
 if answer_record := record {
  // The name: a pointer to the question's, right after the header.
  message << [u8(0xc0), 12]
  append_u16(mut message, answer_record.record_type)
  append_u16(mut message, class_in)
  append_u32(mut message, ttl)
  append_u16(mut message, u16(answer_record.data.len))
  message << answer_record.data
 }
 return message
}
pub fn encode_name(name &string) []u8 {
 mut encoded := []u8{}
 for label in name.split('.') {
  if label.len == 0 { continue }
  encoded << u8(label.len)
  encoded << label.bytes()
 }
 encoded << u8(0)
 return encoded
}

// Rust String::from_utf8_lossy replaces each maximal malformed UTF-8 prefix.
// In particular a truncated valid prefix produces one replacement character.
fn utf8_lossy(bytes &[]u8) string {
 mut output := []u8{}
 mut index := 0
 for index < bytes.len {
  first := bytes[index]
  if first < 0x80 { output << first; index++; continue }
  mut width := 0
  mut lower := u8(0x80)
  mut upper := u8(0xbf)
  if first >= 0xc2 && first <= 0xdf { width = 2 }
  else if first >= 0xe0 && first <= 0xef {
   width = 3
   if first == 0xe0 { lower = 0xa0 }
   if first == 0xed { upper = 0x9f }
  } else if first >= 0xf0 && first <= 0xf4 {
   width = 4
   if first == 0xf0 { lower = 0x90 }
   if first == 0xf4 { upper = 0x8f }
  }
  mut consumed := 1
  mut valid := width != 0
  for part := 1; valid && part < width; part++ {
   if index + part >= bytes.len { valid = false; break }
   next := bytes[index + part]
   low := if part == 1 { lower } else { u8(0x80) }
   high := if part == 1 { upper } else { u8(0xbf) }
   if next < low || next > high { valid = false; break }
   consumed++
  }
  if valid { output << bytes[index .. index + width] }
  else { output << [u8(0xef), 0xbf, 0xbd] }
  index += consumed
 }
 return output.bytestr()
}
