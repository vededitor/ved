// Zed crates/edit_prediction_metrics/src/tokenize.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1156.
module predictiontokenize

import unicode

enum CharClass { identifier newline whitespace punctuation }
const multi_char_punctuation = ['>>>=','<<=','>>=','...','..=','??=','**=','>>>','::','->','=>','==','!=','<=','>=','&&','||','<<','>>','..','+=','-=','*=','/=','%=','&=','|=','^=','++','--','**','??','?.',':=','<-','//','/*','*/']
fn char_class(c rune) CharClass {
	if c == 10 || c == 13 { return .newline }
	if unicode.is_space(c) { return .whitespace }
	if unicode.is_alphabetic(c) || unicode.is_number(c) || c == 95 { return .identifier }
	return .punctuation
}
fn is_identifier_boundary(previous rune, current rune, next ?rune) bool {
	if !unicode.is_upper(current) { return false }
	if unicode.is_lower(previous) || unicode.is_number(previous) { return true }
	if n := next { return unicode.is_upper(previous) && unicode.is_lower(n) }
	return false
}
struct Character { offset int; value rune }
fn char_indices(text &string) []Character {
	mut result := []Character{}
	mut offset := 0
	for c in text.runes() {
		result << Character{offset: offset, value: c}
		offset += c.str().len
	}
	return result
}
fn push_identifier_tokens(identifier &string, mut tokens []string) {
	characters := char_indices(identifier)
	mut segment_start := 0
	mut index := 0
	for index < characters.len {
		byte_index := characters[index].offset
		c := characters[index].value
		if c == 95 {
			if segment_start < byte_index { tokens << (*identifier)[segment_start..byte_index].clone() }
			mut underscore_end := byte_index + 1
			index++
			for index < characters.len && characters[index].value == 95 {
				underscore_end = characters[index].offset + 1
				index++
			}
			tokens << (*identifier)[byte_index..underscore_end].clone()
			segment_start = underscore_end
			continue
		}
		if byte_index > segment_start {
			previous := characters[index-1].value
			next := if index+1 < characters.len { ?rune(characters[index+1].value) } else { none }
			if is_identifier_boundary(previous, c, next) {
				tokens << (*identifier)[segment_start..byte_index].clone()
				segment_start = byte_index
			}
		}
		index++
	}
	if segment_start < identifier.len { tokens << (*identifier)[segment_start..].clone() }
}
fn push_punctuation_token(text &string, start int, c rune, mut tokens []string) int {
	remaining := (*text)[start..]
	for punctuation in multi_char_punctuation {
		if remaining.starts_with(punctuation) {
			tokens << remaining[..punctuation.len].clone()
			return punctuation.len
		}
	}
	tokens << (*text)[start..start+c.str().len].clone()
	return 1
}
// The Rust tokens borrow the input; this V API accepts a borrow and returns
// independent owned token strings to avoid escaping range lifetimes.
pub fn tokenize(text &string) []string {
	mut tokens := []string{}
	characters := char_indices(text)
	mut index := 0
	for index < characters.len {
		start := characters[index].offset
		c := characters[index].value
		class := char_class(c)
		if class == .punctuation {
			index += push_punctuation_token(text, start, c, mut tokens)
			continue
		}
		mut end := start + c.str().len
		index++
		for index < characters.len && char_class(characters[index].value) == class {
			end = characters[index].offset + characters[index].value.str().len
			index++
		}
		if class == .identifier {
			identifier := (*text)[start..end]
			push_identifier_tokens(&identifier, mut tokens)
		} else { tokens << (*text)[start..end].clone() }
	}
	return tokens
}
