// SPDX-License-Identifier: GPL-3.0-or-later
module splitcommit

pub fn generate_evaluation_example_from_ordered_commit(engine &Engine, commit &string,
	repository_url &string, commit_hash &string, split_point ?SplitPoint, seed ?u64,
	sample_num ?u64) !ExampleSpec {
	if has_submodule_gitlink_hunk(commit) { return error('commit contains submodule/gitlink hunk') }
	mut rng := engine.random_source(seed)!
	mut patch := engine.parse(commit)!
	mut header_lines := []string{}
	for line in rust_lines(&patch.header) {
		if line.starts_with('//') { header_lines << line.clone() }
	}
	patch.header = if header_lines.len == 0 {
		''.to_owned()
	} else {
		header_lines.join('\n') + '\n'
	}
	count := edit_count(&patch)
	if count == 0 { return error('no edits found in commit') }
	generated := if point := split_point {
		match point.tag {
			.fraction {
				split := resolve_split_point_value(SplitPointValue{ tag: .fraction, fraction: point.fraction }, count)
				generate_split_commit_at_split(engine, &patch, split, mut rng)!
			}
			.index {
				split := resolve_split_point_value(SplitPointValue{ tag: .index, index: point.index }, count)
				generate_split_commit_at_split(engine, &patch, split, mut rng)!
			}
			.kind { sample_split_commit_of_kind(engine, &patch, point.kind, mut rng)! }
			.kind_with_split {
				split := resolve_split_point_value(point.value, count)
				candidate := generate_split_commit_at_split(engine, &patch, split, mut rng)!
				actual := classify_generated_split_commit(engine, &candidate)!
				if !actual.present || actual.value != point.kind {
					classification := if actual.present {
						actual.value.str()
					} else {
						'empty-target'.to_owned()
					}
					return error('split point ${split} classified as ${classification}, expected ${point.kind}')
				}
				candidate
			}
		}
	} else {
		split := sample_split_point(engine, &patch, mut rng)!
		generate_split_commit_at_split(engine, &patch, split, mut rng)!
	}
	cursor := generated.cursor.clone()
	mut split_commit := generated.split_commit.clone()
	excerpt := get_cursor_excerpt(engine, &cursor, &split_commit.source_patch, &split_commit.target_patch)!
	if !excerpt.present { return error('failed to generate cursor excerpt') }
	if generated.split == 0 { split_commit.target_patch = ''.to_owned() }
	mut url_end := repository_url.len
	for url_end > 0 && (*repository_url)[url_end - 1] == `/` { url_end-- }
	trimmed := repository_url[..url_end]
	parts := trimmed.split('/')
	repo_name := parts[parts.len - 1].clone()
	sha_end := if commit_hash.len < 8 { commit_hash.len } else { 8 }
	assert floor_char_boundary(commit_hash, u64(sha_end)) == u64(sha_end)
	short_sha := commit_hash[..sha_end]
	name := if number := sample_num {
		'${repo_name}-${short_sha}-${number}'
	} else {
		'${repo_name}-${short_sha}'
	}
	return ExampleSpec{
		name:                                   name
		repository_url:                         repository_url.clone()
		revision:                               '${*commit_hash}~1'
		edit_history:                           split_commit.source_patch.clone()
		cursor_path:                            cursor.file.clone()
		cursor_position:                        excerpt.text.clone()
		expected_patches:                       [split_commit.target_patch.clone()]
		tags:                                   []string{}
		reasoning:                              none
		uncommitted_diff:                       ''.to_owned()
		recently_opened_files:                  []string{}
		recently_viewed_files:                  []string{}
		uncommitted_diff_contains_edit_history: false
		rejected_patch:                         none
		telemetry:                              none
		human_feedback:                         []string{}
		rating:                                 none
	}
}

// OutputTarget borrows the optional output path, corresponding to Option<&PathBuf>.
pub fn run_split_commit(engine &Engine, args &SplitCommitArgs, inputs &[]string,
	output &OutputTarget, failed FailedHandling) ! {
	paths := if inputs.len == 0 { ['-'.to_owned()] } else { inputs.clone() }
	split_point := if value := args.split_point {
		?SplitPoint(parse_split_point(&value)!)
	} else {
		?SplitPoint(none)
	}
	mut output_lines := []string{}
	mut processed := u64(0)
	for input_path in paths {
		mut reader := engine.open_reader(&input_path) or {
			return ContextFailure{ message: 'failed to open input file ${input_path}', cause: err.msg() }
		}
		mut line_number := u64(0)
		for {
			read := reader.next() or { return ContextFailure{ message: 'failed to read line ${line_number + 1}', cause: err.msg() } }
			if read.done { break }
			line_number++
			if trim_unicode(&read.text).len == 0 { continue }
			annotated := engine.api.decode_commit(engine.state.get(), &read.text) or {
				return ContextFailure{ message: 'failed to parse JSON at line ${line_number}', cause: err.msg() }
			}
			if samples := args.num_samples {
				mut seen := map[string]bool{}
				base_seed := args.seed or { engine.api.entropy_seed(engine.state.get())! }
				for index := u64(0); index < samples; index++ {
					// u64 arithmetic wraps, matching Rust wrapping_add for sample seeds.
					sample_seed := base_seed + index
					case := generate_evaluation_example_from_ordered_commit(engine,
						&annotated.reordered_commit, &annotated.repo_url, &annotated.commit_sha,
						split_point, sample_seed, index) or {
						message := 'failed to generate evaluation example for commit ${annotated.commit_sha} at line ${line_number} (sample ${index}): ${err.msg()}'
						if err is NoMatchingSplitPointError {
							text := 'skipping: ${message}\n'
							engine.api.stderr(engine.state.get(), &text, false)!
							continue
						}
						if failed in [.skip, .skip_no_files] {
							text := message + '\n'
							engine.api.stderr(engine.state.get(), &text, false)!
							continue
						}
						return error(message)
					}
					json := engine.api.encode_example(engine.state.get(), &case, args.pretty) or {
						return ContextFailure{ message: 'failed to serialize evaluation case as JSON', cause: err.msg() }
					}
					if json !in seen {
						seen[json.clone()] = true
						output_lines << json.clone()
					}
				}
			} else {
				case := generate_evaluation_example_from_ordered_commit(engine,
					&annotated.reordered_commit, &annotated.repo_url, &annotated.commit_sha,
					split_point, args.seed, none) or {
					message := 'failed to generate evaluation example for commit ${annotated.commit_sha} at line ${line_number}: ${err.msg()}'
					if err is NoMatchingSplitPointError {
						text := 'skipping: ${message}\n'
						engine.api.stderr(engine.state.get(), &text, false)!
						continue
					}
					if failed in [.skip, .skip_no_files] {
						text := message + '\n'
						engine.api.stderr(engine.state.get(), &text, false)!
						continue
					}
					return error(message)
				}
				json := engine.api.encode_example(engine.state.get(), &case, args.pretty) or {
					return ContextFailure{ message: 'failed to serialize evaluation case as JSON', cause: err.msg() }
				}
				output_lines << json.clone()
			}
			processed++
			progress := '\rsplit-commit: processed ${processed} commits, generated ${output_lines.len} examples'
			engine.api.stderr(engine.state.get(), &progress, true) or {
				return ContextFailure{ message: 'failed to flush progress to stderr', cause: err.msg() }
			}
		}
	}
	if processed > 0 {
		newline := '\n'
		engine.api.stderr(engine.state.get(), &newline, false)!
	}
	suffix := if output_lines.len == 0 { '' } else { '\n' }
	content := output_lines.join('\n') + suffix
	if output.to_file {
		engine.api.write_output(engine.state.get(), output.path.clone(), &content) or {
			return ContextFailure{ message: 'failed to write output to ${output.path}', cause: err.msg() }
		}
	} else {
		stdout_path := ?string(none)
		engine.api.write_output(engine.state.get(), stdout_path, &content) or {
			return ContextFailure{ message: 'failed to write to stdout', cause: err.msg() }
		}
	}
}
