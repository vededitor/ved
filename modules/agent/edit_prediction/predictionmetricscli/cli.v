module predictionmetricscli

import json2
import os
import modules.agent.edit_prediction.predictionjumps
import modules.agent.edit_prediction.reorderpatch
import strconv

pub struct FilesInput {
pub:
	base_path           string
	expected_patch_path string
	actual_patch_path   string
}

pub struct JsonInput {
pub:
	json_path        string
	prediction_index u64
}

pub struct HelpInput {}

pub type CliInput = FilesInput | HelpInput | JsonInput

// The collected argument vector owns its strings. The explicit destructor also
// releases the collected vector when its last lexical owner leaves scope.
pub struct Arguments implements Drop {
	values []string
}

pub struct ArgumentValue implements Owned {
pub:
	text string
}

pub fn new_arguments(values []string) Arguments {
	return Arguments{ values: values }
}

pub fn (mut args Arguments) drop() {
	drop_argument_values(args.values)
}

fn drop_argument_values(values []string) { _ = values.len }

pub struct JsonExample {
pub:
	prompt_inputs    PromptInputs @[required]
	cursor_path      string       @[required]
	expected_patches []string     @[required]
	predictions      []Prediction
}

pub struct PromptInputs {
pub:
	cursor_excerpt    string @[required]
	excerpt_start_row u32    @[required]
	related_files     ?[]RelatedFile
}

pub struct RelatedFile {
pub:
	path     string           @[required]
	max_row  u32              @[required]
	excerpts []RelatedExcerpt @[required]
}

pub struct RelatedExcerpt {
pub:
	row_range JsonRowRange @[required]
	text      string       @[required]
}

pub struct JsonRowRange {
pub:
	start u32 @[required]
	end   u32 @[required]
}

pub struct Prediction {
pub:
	actual_patch string @[required]
}

pub interface CliIo {
	read_file(path &string) !string
mut:
	stdout(text &string)
	stderr(text &string)
}

pub struct OsIo {}

pub fn (_ &OsIo) read_file(path &string) !string { return os.read_file(*path)! }

pub fn (mut io OsIo) stdout(text &string) { print(*text) }

pub fn (mut io OsIo) stderr(text &string) { eprint(*text) }

pub fn main_entry(args &[]string, mut io CliIo) int {
	run(args, mut io) or {
		message := 'error: ${err.msg()}\n'
		io.stderr(&message)
		return 1
	}
	return 0
}

pub fn run(args &[]string, mut io CliIo) ! {
	if args.len == 0 {
		usage := print_usage()
		io.stderr(&usage)
		return error('missing arguments')
	}
	input := parse(args)!
	match input {
		HelpInput {
			usage := print_usage()
			io.stderr(&usage)
		}
		FilesInput {
			base := read_input(&io, &input.base_path)!
			expected_patch := read_input(&io, &input.expected_patch_path)!
			actual_patch := read_input(&io, &input.actual_patch_path)!
			expected := apply_patch_to_excerpt(&base, &expected_patch, 0, none)!
			actual := apply_patch_to_excerpt(&base, &actual_patch, 0, none)!
			context := []predictionjumps.Excerpt{}
			report := new_report(base, expected_patch, actual_patch, expected, actual, &context)
			output := print_report(&report)
			io.stdout(&output)
		}
		JsonInput {
			text := read_input(&io, &input.json_path)!
			example := json2.decode[JsonExample](text) or { return error('failed to parse ${input.json_path}: ${err.msg()}') }
			report := report_from_json_example(example, input.prediction_index)!
			output := print_report(&report)
			io.stdout(&output)
		}
	}
}

fn read_input(io &CliIo, path &string) !string {
	return io.read_file(path) or { return error('failed to read ${*path}: ${err.msg()}') }
}

pub fn parse(input &[]string) !CliInput {
	args := new_arguments(input.clone())
	return parse_arguments(&args)!
}

pub fn parse_arguments(args &Arguments) !CliInput {
	mut base := ?string(none)
	mut expected := ?string(none)
	mut actual := ?string(none)
	mut json_path := ?string(none)
	mut prediction_index := u64(0)
	mut index := 0
	for index < args.values.len {
		flag := &args.values[index]
		match *flag {
			'--base' {
				index++
				base = path_arg(args, index, flag)!
			}
			'--expected-patch' {
				index++
				expected = path_arg(args, index, flag)!
			}
			'--actual-patch' {
				index++
				actual = path_arg(args, index, flag)!
			}
			'--json' {
				index++
				json_path = path_arg(args, index, flag)!
			}
			'--prediction-index' {
				index++
				raw := args.string_arg(index, flag)!
				if raw.text.len == 0 || raw.text.trim_space() != raw.text || raw.text.starts_with('-') {
					return error('invalid value for --prediction-index (${raw.text}): invalid digit found in string')
				}
				prediction_index = strconv.parse_uint(raw.text, 10, 64) or { return error('invalid value for --prediction-index (${raw.text}): ${err.msg()}') }
			}
			'--help', '-h' { return HelpInput{} }
			else { return error('unrecognized argument: ${*flag}') }
		}
		index++
	}
	if path := json_path {
		if base != none || expected != none || actual != none {
			return error('--json cannot be combined with --base/--expected-patch/--actual-patch')
		}
		return JsonInput{ json_path: path, prediction_index: prediction_index }
	}
	if base_path := base {
		if expected_path := expected {
			if actual_path := actual {
				return FilesInput{ base_path: base_path, expected_patch_path: expected_path, actual_patch_path: actual_path }
			}
		}
	}
	return error('expected either --json <file> or all of --base, --expected-patch, and --actual-patch')
}

pub fn path_arg(args &Arguments, index int, flag &string) !string {
	value := args.string_arg(index, flag)!
	return value.text.clone()
}

pub fn (args &Arguments) string_arg(index int, flag &string) !ArgumentValue {
	if index < 0 || index >= args.values.len { return error('missing value for ${*flag}') }
	return ArgumentValue{ text: args.values[index].clone() }
}

pub fn print_usage() string {
	return 'Usage:\n  edit-prediction-metrics --base <base.txt> --expected-patch <expected.diff> --actual-patch <actual.diff>\n  edit-prediction-metrics --json <example.json> [--prediction-index <n>]\n'
}

pub fn get_cursor_excerpt(example &JsonExample) predictionjumps.Excerpt {
	content := example.prompt_inputs.cursor_excerpt.clone()
	start := example.prompt_inputs.excerpt_start_row
	rows := u32(reorderpatch.source_lines(&content).len)
	return predictionjumps.Excerpt{ path: example.cursor_path.clone(), row_range: predictionjumps.RowRange{ start: start, end: start + rows }, content: content }
}

pub fn get_context_excerpts(example &JsonExample) []predictionjumps.Excerpt {
	mut context := [get_cursor_excerpt(example)]
	if related := example.prompt_inputs.related_files {
		for file in related {
			for excerpt in file.excerpts {
				context << predictionjumps.Excerpt{ path: file.path.clone(), row_range: predictionjumps.RowRange{ start: excerpt.row_range.start, end: excerpt.row_range.end }, content: excerpt.text.clone() }
			}
		}
	}
	return context
}

pub fn report_from_json_example(example JsonExample, prediction_index u64) !EvaluationReport {
	context := get_context_excerpts(&example)
	if example.expected_patches.len == 0 {
		return error('JSON input is missing expected_patches[0]')
	}
	if example.predictions.len > 0 && prediction_index >= u64(example.predictions.len) {
		return error('JSON input does not contain predictions[${prediction_index}]')
	}
	base := example.prompt_inputs.cursor_excerpt.clone()
	expected_patch := example.expected_patches[0].clone()
	actual_patch := if example.predictions.len == 0 {
		''.to_owned()
	} else {
		example.predictions[int(prediction_index)].actual_patch.clone()
	}
	start := example.prompt_inputs.excerpt_start_row
	expected := apply_patch_to_excerpt(&base, &expected_patch, start, &example.cursor_path)!
	actual := apply_patch_to_excerpt(&base, &actual_patch, start, &example.cursor_path)!
	return new_report(base, expected_patch, actual_patch, expected, actual, &context)
}
