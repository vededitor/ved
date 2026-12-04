// vtest vflags: -ownership
module readfiletool

import strings
import sync.arc

fn numbered(text string, start u32) string { return format_with_line_numbers(&text, start) }

fn test_range_clamping_and_cat_numbering() {
	start, end := resolve_line_range(u32(0), u32(0))
	assert start == 1 && end == 1
	start2, end2 := resolve_line_range(u32(9), u32(3))
	assert start2 == 9 && end2 == 9
	assert numbered('', 1) == ''
	assert numbered('a\r\nb\n', 7) == '     7\ta\r\n     8\tb\n'
	assert numbered('a\n\nlast', 1) == '     1\ta\n     2\t\n     3\tlast'
	assert numbered('a\nb', u32(0xffffffff)) == '4294967295\ta\n4294967295\tb'
}

fn test_chunk_boundaries_and_unicode_truncation() {
	mut output := strings.new_builder(128)
	chunks := ['abc', 'def\ng', 'hi', '\n']
	write_lines_numbered(mut output, &chunks, 3)
	assert output.str() == '     3\tabcdef\n     4\tghi\n'
	text := '界'.repeat(2000) + '界\nshort'
	expected := '     1\t' + '界'.repeat(2000) + line_truncation_marker + '\n     2\tshort'
	assert numbered(text, 1) == expected
	assert !numbered('x'.repeat(2000), 1).contains(line_truncation_marker)
	mut split_output := strings.new_builder(4096)
	parts := ['x'.repeat(1999), 'ab', 'ignored\nnext']
	write_lines_numbered(mut split_output, &parts, 1)
	assert split_output.str() == '     1\t' + 'x'.repeat(1999) + 'a' + line_truncation_marker + '\n     2\tnext'
}

fn fixture(_state &string, request &Request) !Reply {
	state := _state.clone()
	match request.op {
		.find_short_project_path { return Reply{ present: true, path: 'root/file.rs' } }
		.resolve_global_skill {
			return Reply{ present: state == 'global', path: '/home/user/.agents/skills/skill/SKILL.md' }
		}
		.load_global_skill {
			assert state == 'global'
			return Reply{ text: 'first\r\nsecond\r\nthird\n' }
		}
		.canonicalize_worktree_roots {
			assert state != 'global'
			return Reply{ roots: ['/root'] }
		}
		.resolve_project_path {
			assert request.roots == ['/root']
			return Reply{ path: 'file.rs', canonical_target: if state == 'symlink' {
				?string('/outside/file.rs')
			} else {
				?string(none)
			} }
		}
		.absolute_path { return Reply{ present: true, path: '/root/file.rs' } }
		.global_excluded { return Reply{ flag: state == 'excluded' } }
		.global_private, .worktree_excluded, .worktree_private { return Reply{} }
		.is_directory { return Reply{ flag: state == 'directory' } }
		.authorize_symlink {
			assert state == 'symlink'
			assert request.canonical_target == '/outside/file.rs'
			return error('symlink denied')
		}
		.update_location {
			assert request.line or { 1 } >= 1
			return Reply{}
		}
		.is_image { return Reply{ flag: state == 'image' } }
		.open_image { return Reply{ image: arc.new('png-data') } }
		.process_image {
			assert request.content.kind == .image
			return Reply{ image: arc.new('converted-png') }
		}
		.open_buffer_or_cancel {
			return Reply{ flag: state == 'cancelled', buffer: BufferSnapshot{ id: 3, exists: state != 'missing', text: 'first\n  second\nthird\n' } }
		}
		.buffer_outline {
			return Reply{ flag: state == 'outline', text: if state == 'outline' {
				'[L1-3] symbol'
			} else {
				'first\n  second\nthird\n'
			} }
		}
		.buffer_read {
			assert request.buffer_id == 3
			return Reply{}
		}
		.set_agent_location {
			assert request.buffer_id == 3
			if state == 'range' {
				assert request.position == Point{ row: 1, column: 2 }
			}
			return Reply{}
		}
		.update_content {
			if state == 'outline' {
				assert request.content.text.starts_with('```\n')
				assert !request.content.text.starts_with('```root/')
			}
			if state == 'image' {
				assert request.tag == 'image/png'
				assert request.content.kind == .image
			}
			return Reply{}
		}
		.receive_input { return Reply{} }
	}
}

fn fixture_read(state string, input ReadFileToolInput) !ResultContent {
	project := host(state.clone(), fixture)
	log := host(state.clone(), fixture)
	events := host(state, fixture)
	tool := arc.new(new(project, log, true))
	task := run(tool, InputPayload{ input: input }, events)
	return task.complete()!
}

fn test_global_skills_keep_crlf_and_line_range() {
	result := fixture_read('global', ReadFileToolInput{ path: '~/.agents/skills/skill/SKILL.md', start_line: 2, end_line: 2 }) or { panic(err) }
	assert result.text == '     2\tsecond\r\n'
}

fn test_buffer_ranges_and_whole_file() {
	result := fixture_read('range', ReadFileToolInput{ path: 'root/file.rs', start_line: 2, end_line: 2 }) or { panic(err) }
	assert result.text == '     2\t  second\n'
	whole := fixture_read('whole', ReadFileToolInput{ path: 'root/file.rs' }) or { panic(err) }
	assert whole.text == '     1\tfirst\n     2\t  second\n     3\tthird\n'
}

fn test_outline_and_image_branches() {
	outline := fixture_read('outline', ReadFileToolInput{ path: 'root/file.rs' }) or { panic(err) }
	assert outline.text.contains('SUCCESS: File outline retrieved.')
	assert outline.text.contains('[L1-3] symbol')
	image := fixture_read('image', ReadFileToolInput{ path: 'root/file.png' }) or { panic(err) }
	assert image.kind == .image
	data := image.image or { panic('missing image') }
	assert *data.get() == 'converted-png'
}

fn test_exclusions_directory_symlink_cancellation_and_missing() {
	for state in ['excluded', 'directory', 'symlink', 'cancelled', 'missing'] {
		_ := fixture_read(state.clone(), ReadFileToolInput{ path: 'root/file.rs' }) or {
			assert match state {
				'excluded' { err.msg().contains('global `file_scan_exclusions`') }
				'directory' { err.msg().contains('is a directory, not a file') }
				'symlink' { err.msg() == 'symlink denied' }
				'cancelled' { err.msg() == 'File read cancelled by user' }
				else { err.msg() == 'root/file.rs not found' }
			}
			continue
		}
		assert false, 'expected error for ${state}'
	}
}

fn test_initial_titles_replay_and_missing_placeholder() {
	tool := new(host('title', fixture), host('title', fixture), false)
	payload := InputPayload{ input: ReadFileToolInput{ path: 'root/file.rs', start_line: 2, end_line: 4 } }
	assert tool.initial_title(&payload) == 'Read file `root/file.rs` (lines 2-4)'
	events := host('replay', fixture)
	tool.replay(ReadFileToolInput{ path: 'root/file.rs' }, ResultContent{ text: 'body' }, &events) or { panic(err) }
	placeholder := arc.new(new(placeholder_host(), placeholder_host(), false))
	task := run(placeholder, InputPayload{ input: ReadFileToolInput{ path: 'root/file' } }, placeholder_host())
	_ := task.complete() or {
		assert err.msg().contains('resolve_global_skill')
		return
	}
	assert false
}
