// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/config.rs.
module nucleomatcher

// Config controls how a matcher behaves. Start from `Config.default()` (the
// crate's `Config::DEFAULT`) and change the public fields, or call
// `match_paths()` for file paths.
//
// Config holds no heap data, so it is copied by value like the Rust `Clone`.
pub struct Config {
mut:
	// Characters that act as delimiters and provide bonus for matching the
	// following char. Rust stores a `&'static [u8]`; the V version keeps the
	// (at most five) bytes inline so that Config stays a plain value.
	delimiter_chars [5]u8
	delimiter_len   int
	// Extra bonus for word boundary after whitespace character or beginning of the string
	bonus_boundary_white u16
	// Extra bonus for word boundary after slash, colon, semi-colon, and comma
	bonus_boundary_delimiter u16
	initial_char_class       CharClass
pub mut:
	// Whether to normalize latin script characters to ASCII (enabled by default)
	normalize bool
	// whether to ignore casing
	ignore_case bool
	// Whether to provide a bonus to matches by their distance from the start
	// of the haystack. The bonus is fairly small compared to the normal gap
	// penalty to avoid messing with the normal score heuristic. This setting
	// is not turned on by default and only recommended for autocompletion
	// usecases where the expectation is that the user is typing the entire
	// match. For a full fzf-like fuzzy matcher/picker word segmentation and
	// explicit prefix literals should be used instead.
	prefer_prefix bool
}

// Config.default returns the default config for nucleo (Rust `Config::DEFAULT`).
pub fn Config.default() Config {
	mut config := Config{
		bonus_boundary_white:     bonus_boundary + 2
		bonus_boundary_delimiter: bonus_boundary + 1
		initial_char_class:       .whitespace
		normalize:                true
		ignore_case:              true
		prefer_prefix:            false
	}
	config.set_delimiters('/,:;|')
	return config
}

fn (mut config Config) set_delimiters(chars string) {
	config.delimiter_len = chars.len
	for i in 0 .. config.delimiter_chars.len {
		config.delimiter_chars[i] = if i < chars.len { chars[i] } else { 0 }
	}
}

fn (config &Config) is_delimiter(c u8) bool {
	for i in 0 .. config.delimiter_len {
		if config.delimiter_chars[i] == c {
			return true
		}
	}
	return false
}

// set_match_paths configures the matcher with bonuses appropriate for
// matching file paths (Rust `Config::set_match_paths`).
//
// Note that, like the crate, this in-place variant uses `/:` as delimiters
// while `match_paths` uses only `/`.
pub fn (mut config Config) set_match_paths() {
	$if windows {
		config.set_delimiters('/:\\')
	} $else {
		config.set_delimiters('/:')
	}
	config.bonus_boundary_white = bonus_boundary
	config.initial_char_class = .delimiter
}

// match_paths returns a copy of the config with bonuses appropriate for
// matching file paths (Rust `Config::match_paths`).
pub fn (config Config) match_paths() Config {
	mut paths := config
	$if windows {
		paths.set_delimiters('/\\')
	} $else {
		paths.set_delimiters('/')
	}
	paths.bonus_boundary_white = bonus_boundary
	paths.initial_char_class = .delimiter
	return paths
}
