module bm25context

import unicode

const rust_whitespace = ' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'


pub fn lines(text &string) []string {
 mut result := []string{cap: text.count('\n') + 1}
 mut start := 0
 for position, value in text.bytes() {
  if value == `\n` { result << text[start..position+1]; start = position + 1 }
 }
 if start < text.len { result << text[start..] }
 return result
}

pub fn text_for_line_range(text &string, range RowRange) string {
 values := lines(text)
 mut result := ''
 for position in range.start .. int_min(range.end, values.len) {
  result += values[position]
 }
 return result
}

pub fn chunk_line_ranges(values &[]string, target int, overlap int) []RowRange {
 if values.len == 0 || target == 0 { return []RowRange{} }
 mut ranges := []RowRange{cap: values.len}
 mut start := 0
 for start < values.len {
  ideal_end := int_min(saturating_add(start, target), values.len)
  mut end := ideal_end
  if ideal_end < values.len {
   if boundary := empty_line_boundary_near(values, start, ideal_end, overlap) { end = boundary }
  }
  if end <= start { end = ideal_end }
  if end <= start { break }
  ranges << RowRange{start, end}
  if end == values.len { break }
  next_start := int_max(0, end - overlap)
  start = if next_start <= start { end } else { next_start }
 }
 return ranges
}

pub fn empty_line_boundary_near(values &[]string, start int, ideal_end int, overlap int) ?int {
 search_start := int_max(int_max(0, ideal_end - overlap), saturating_add(start, 1))
 search_end := int_min(saturating_add(ideal_end, overlap), values.len)
 mut best := -1
 mut best_distance := 2147483647
 for row in search_start .. search_end {
  if values[row].trim(rust_whitespace).len == 0 {
   distance := if row >= ideal_end { row - ideal_end } else { ideal_end - row }
   if distance < best_distance { best = row; best_distance = distance }
  }
 }
 if best < 0 { return none }
 return best + 1
}

pub fn tokenize(text &string) []string {
 mut tokens := []string{}
 mut segment := ''
 for character in text.runes() {
  if unicode.is_alphabetic(character) || unicode.is_number(character) || character == `_` || character == `-` {
   segment += character.str()
  } else {
   push_segment_tokens(&segment, mut tokens)
   segment = ''
  }
 }
 push_segment_tokens(&segment, mut tokens)
 return tokens
}

pub fn push_segment_tokens(segment &string, mut tokens []string) {
 if segment.len == 0 { return }
 mut segment_tokens := []string{}
 push_token(segment, mut segment_tokens)
 mut start := 0
 for index in 0 .. segment.len + 1 {
  if index == segment.len || (*segment)[index] == `_` || (*segment)[index] == `-` {
   if index > start {
    part := segment[start..index]
    push_token(&part, mut segment_tokens)
    for camel_part in camel_case_parts(&part) { push_token(&camel_part, mut segment_tokens) }
   }
   start = index + 1
  }
 }
 mut unique := []string{cap: segment_tokens.len}
 for token in segment_tokens {
  if token !in unique { unique << token.clone() }
 }
 for token in unique { tokens << token.clone() }
}

pub fn camel_case_parts(text &string) []string {
 mut parts := []string{}
 mut start := 0
 mut byte_index := 0
 mut previous := rune(0)
 mut has_previous := false
 for character in text.runes() {
  if byte_index > 0 && unicode.is_upper(character) && has_previous && (unicode.is_lower(previous) || unicode.is_number(previous)) {
   parts << text[start..byte_index]
   start = byte_index
  }
  previous = character
  has_previous = true
  byte_index += character.str().len
 }
 if start < text.len { parts << text[start..] }
 return parts
}

fn cased(value rune) bool {
 return unicode.is_upper(value) || unicode.is_lower(value) || unicode.category(value) == unicode.cat_lt
}
fn case_ignorable(value rune) bool {
 category := unicode.category(value)
 return category == unicode.cat_mn || category == unicode.cat_me || category == unicode.cat_cf || category == unicode.cat_lm || category == unicode.cat_sk
}
// Rust str::to_lowercase uses the default full Unicode mapping, including dotted
// capital I expansion and the context-sensitive Greek final sigma. Token inputs
// contain only alphanumeric runes, '_' and '-', so other Case_Ignorable word-
// break punctuation cannot occur here.
fn lowercase(text &string) string {
 values := text.runes()
 mut result := []rune{cap: values.len * 2}
 for index, character in values {
  if character == rune(0x130) { result << [`i`, rune(0x307)]; continue }
  if character == rune(0x3a3) {
   mut preceded := false
   mut cursor := index - 1
   for cursor >= 0 {
    if !case_ignorable(values[cursor]) { preceded = cased(values[cursor]); break }
    cursor--
   }
   mut followed := false
   cursor = index + 1
   for cursor < values.len {
    if !case_ignorable(values[cursor]) { followed = cased(values[cursor]); break }
    cursor++
   }
   result << if preceded && !followed { rune(0x3c2) } else { rune(0x3c3) }
  } else { result << unicode.to_lower(character) }
 }
 return result.string()
}

pub fn push_token(token &string, mut tokens []string) {
 lower := lowercase(token)
 if lower.len <= 1 || lower.len > 128 { return }
 for character in lower.runes() {
  if unicode.is_alphabetic(character) { tokens << lower.clone(); return }
 }
}

fn int_min(left int, right int) int { return if left < right { left } else { right } }
fn int_max(left int, right int) int { return if left > right { left } else { right } }
fn saturating_add(left int, right int) int {
 if right > 2147483647 - left { return 2147483647 }
 return left + right
}
