// SPDX-License-Identifier: MIT
// Quoting compatibility adapted from shlex, used at version 2.0.1 by Zed.
// Copyright 2015 Nicholas Allegra (comex).
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
module devcontainer

// Compatibility with shlex 2.0.1's public quoting rules. A token may need
// differently quoted chunks: caret, backslash, apostrophe and dollar cannot
// all share one quoting strategy across POSIX shells, Fish and shlex readers.
// Reference: https://docs.rs/shlex/latest/src/shlex/bytes.rs.html
pub fn shlex_quote(input string) !string {
	if input.len == 0 { return "''" }
	if input.bytes().contains(u8(0)) {
		return error('cannot shell-quote string containing nul byte')
	}
	mut result := []u8{}
	mut start := 0
	for start < input.len {
		mut available := u8(7)
		mut end := start
		if input[start] == `^` {
			available = 2
			end++
		}
		for end < input.len {
			value := input[end]
			mut allowed := available
			if value >= 0x80 {
				allowed &= ~u8(1)
			} else {
				if !feature_unquoted_byte(value) { allowed &= ~u8(1) }
				if value in [`'`, `^`, `\\`] { allowed &= ~u8(2) }
				if value in [`\u0060`, `$`, `!`, `^`] { allowed &= ~u8(4) }
			}
			if allowed == 0 { break }
			available = allowed
			end++
		}
		chunk := input[start..end]
		if available & 1 != 0 {
			result << chunk.bytes()
		} else if available & 2 != 0 {
			result << `'`
			result << chunk.bytes()
			result << `'`
		} else {
			result << `"`
			for value in chunk {
				if value in [`$`, `\u0060`, `"`, `\\`] { result << `\\` }
				result << value
			}
			result << `"`
		}
		start = end
	}
	return result.bytestr()
}

fn feature_unquoted_byte(value u8) bool {
	return (value >= `0` && value <= `9`) || (value >= `A` && value <= `Z`)
		|| (value >= `a` && value <= `z`) || value in [`+`, `-`, `.`, `/`, `:`, `@`, `]`, `_`]
}
