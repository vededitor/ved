module filterlanguages

// Typed metadata for the external clap command registration boundary.
pub struct CliOption implements IClone {
pub:
	long            string
	short           string
	value_delimiter string
	value_name      string
	requires_value  bool
}

pub const cli_about = 'Filter a JSONL dataset by programming language (based on cursor_path extension)'

pub const cli_after_help = "EXAMPLES:
  # Filter to only Rust, Python, and Go examples
  ep filter-languages input.jsonl --languages rust,python,go -o filtered.jsonl

  # Filter by language and also include specific extensions
  ep filter-languages input.jsonl --languages rust,python --extensions txt,md -o filtered.jsonl

  # Filter by extensions only (no language filter)
  ep filter-languages input.jsonl --extensions cs,java,swift -o filtered.jsonl

  # List available languages
  ep filter-languages --list

  # Show statistics about languages in the input
  ep filter-languages input.jsonl --stats

NOTES:
  Language names are case-insensitive.
  Extensions should be specified without the leading dot (e.g., 'txt' not '.txt').
  Use --list to see all available language names.
"

pub const cli_options = [
	CliOption{ long: 'languages', short: 'l', value_delimiter: ',', requires_value: true }
	CliOption{ long: 'extensions', short: 'e', value_delimiter: ',', requires_value: true }
	CliOption{ long: 'list' }
	CliOption{ long: 'stats' }
	CliOption{ long: 'include-unknown' }
	CliOption{ long: 'show-top-excluded', value_name: 'N', requires_value: true }
]
