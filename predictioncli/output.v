// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

import os

pub fn rewrite_output(host &Host, examples &[]Example, output_path &[]string, markdown bool) ! {
	if markdown {
		if output_path.len == 0 { return error('--markdown requires -o') }
		directory := output_path[0].clone()
		for i in 0 .. examples.len {
			example := examples[i].clone()
			write_markdown(host, &example, &directory)!
		}
	} else if output_path.len > 0 {
		path := output_path[0].clone()
		mut writer := host.open_file(&path, true, true, false) or { return error('Failed to open output file for rewriting: ${err.msg()}') }
		defer { writer.drop() }
		for i in 0 .. examples.len {
			example := examples[i].clone()
			line := host.encode(&example, false)!
			host.write_line(&writer, &line)!
		}
		host.flush(&writer)!
	} else {
		for i in 0 .. examples.len {
			example := examples[i].clone()
			host.output(.stdout, host.encode(&example, false)!)
		}
	}
}

fn write_markdown(host &Host, example &Example, directory &string) ! {
	filename := host.spec_text(&example.spec, .spec_filename)! + '.md'
	path := os.join_path(*directory, filename)
	markdown := host.spec_text(&example.spec, .spec_markdown)!
	host.effect(Request{ op: .write_text, path: path, text: markdown }) or { return error('Failed to write markdown file: ${err.msg()}') }
}

pub fn handle_error(host &Host, message &string, args &EpArgs, command &Command, app_state &Object, failfast_single bool, example &Example) ! {
	host.effect(Request{ op: .progress_failed })!
	mut msg := ''
	if args.failed != .skip_no_files {
		name := host.spec_text(&example.spec, .spec_filename)!
		failed_path := os.join_path(host.constants().failed_examples_dir, name + '.json')
		pretty := host.encode(example, true)!
		host.effect(Request{ op: .write_text, path: failed_path.clone(), text: pretty, objects: [app_state.clone()] })!
		err_path := os.join_path(host.constants().failed_examples_dir, name + '_err.txt')
		host.effect(Request{ op: .write_text, path: err_path.clone(), text: message.clone(), objects: [app_state.clone()] })!
		failed_jsonl := os.join_path(host.constants().run_dir, 'failed.jsonl')
		mut file := host.open_file(&failed_jsonl, true, false, true) or { panic('Failed to open failed.jsonl: ${err.msg()}') }
		defer { file.drop() }
		line := host.encode(example, false)!
		host.write_line(&file, &line) or { panic('Failed to write to failed.jsonl: ${err.msg()}') }
		cursor := host.spec_text(&example.spec, .repo_cursor_path) or { example.spec.cursor_path.clone() }
		msg = 'While processing "${example.spec.name}":\n\n\x1b[31m${*message}\x1b[0m\n\nExample:        \x1b[36m${failed_path}\x1b[0m\nError file:     \x1b[36m${err_path}\x1b[0m\nCursor file:    \x1b[36m${cursor}\x1b[0m\nRe-run:         cargo run -p edit_prediction_cli -- ${command.display(host)} \x1b[36m${failed_path}\x1b[0m\n'
	} else {
		msg = 'While processing "${example.spec.name}":\n\n    \x1b[31m${*message}\x1b[0m\n'
	}
	if args.failfast || failfast_single {
		host.effect(Request{ op: .progress_finalize })!
		return error(msg)
	}
	host.output(.log_error, msg)
}
