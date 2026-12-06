module containeroci

import json2

struct JsonMember { key string; start int; end int }
struct JsonSpan { start int; end int }
fn json_space(c u8) bool { return c in [u8(` `),`\t`,`\r`,`\n`] }
fn skip_json_space(input &string,start int) int {
 mut index := start
 for index < input.len && json_space((*input)[index]) { index++ }
 return index
}
// Called after the strict JSON parser accepted the text. Offsets retain the
// original member sequence, including duplicate names lost by map decoders.
fn json_value_end(input &string,start int) int {
 mut index := start
 mut depth := 0
 mut quoted := false
 mut escaped := false
 for index < input.len {
  c := (*input)[index]
  if quoted {
   if escaped { escaped = false } else if c == `\\` { escaped = true } else if c == `"` { quoted = false; if depth == 0 { return index + 1 } }
   index++; continue
  }
  if c == `"` { quoted = true }
  else if c in [u8(`{`),`[`] { depth++ }
  else if c in [u8(`}`),`]`] { if depth == 0 { return index }; depth--; if depth == 0 { return index + 1 } }
  else if depth == 0 && (c == `,` || json_space(c)) { return index }
  index++
 }
 return index
}
fn object_members(input &string) ![]JsonMember {
 mut index := skip_json_space(input,0)
 if index >= input.len || (*input)[index] != `{` { return []JsonMember{} }
 index++
 mut members := []JsonMember{}
 for {
  index = skip_json_space(input,index)
  if index >= input.len || (*input)[index] == `}` { break }
  key_end := json_value_end(input,index)
  key_text := (*input)[index..key_end]
  key := json2.decode[string](key_text,strict:true)!
  index = skip_json_space(input,key_end)
  assert (*input)[index] == `:`
  start := skip_json_space(input,index+1)
  end := json_value_end(input,start)
  members << JsonMember{key:key,start:start,end:end}
  index = skip_json_space(input,end)
  if index < input.len && (*input)[index] == `,` { index++ }
 }
 return members
}
fn array_members(input &string) []JsonSpan {
 mut index := skip_json_space(input,0)
 if index >= input.len || (*input)[index] != `[` { return []JsonSpan{} }
 index++
 mut spans := []JsonSpan{}
 for {
  index = skip_json_space(input,index)
  if index >= input.len || (*input)[index] == `]` { break }
  end := json_value_end(input,index)
  spans << JsonSpan{start:index,end:end}
  index = skip_json_space(input,end)
  if index < input.len && (*input)[index] == `,` { index++ }
 }
 return spans
}
// serde struct deserialization rejects duplicate recognized fields; unknown
// properties remain ignored. Recurse through decoded structs and arrays while
// preserving the stricter duplicate rule that json2 alone does not provide.
fn validate_decoded_fields[T](value &T,input &string) ! {
 $if T is $struct {
  members := object_members(input)!
  $for field in T.fields {
   key := decoded_field_key(field.name,field.attrs)
   mut skipped := false
   for attr in field.attrs {
    if attr == 'skip' { skipped = true }
   }
   if key == '-' { skipped = true }
   if !skipped {
    fragments := recognized_field(&members,&key,input)!
    if fragments.len > 0 { validate_decoded_fields(&value.$(field.name),&fragments[0])! }
   }
  }
 } $else $if T is $array {
  spans := array_members(input)
  for index in 0..spans.len {
   fragment := (*input)[spans[index].start..spans[index].end]
   validate_decoded_fields(&(*value)[index],&fragment)!
  }
 }
}

fn recognized_field(members &[]JsonMember,key &string,input &string) ![]string {
 mut fragments := []string{}
 for member in *members {
  if member.key == *key {
   if fragments.len > 0 { return error('duplicate field `${*key}`') }
   fragments << (*input)[member.start..member.end]
  }
 }
 return fragments
}

fn decoded_field_key(default_key string,attributes []string) string {
 for attr in attributes {
  if attr.starts_with('json:') {
   text := attr.all_after('json:').trim_space()
   if text.len > 1 && ((text[0] == `'` && text[text.len-1] == `'`) || (text[0] == `"` && text[text.len-1] == `"`)) {
    return text[1..text.len-1]
   }
   return text.clone()
  }
 }
 return default_key.clone()
}
