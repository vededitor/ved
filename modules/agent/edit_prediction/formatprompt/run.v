// SPDX-License-Identifier: GPL-3.0-or-later
module formatprompt

import sync.arc

pub fn resolved_excerpt_ranges_for_format(input &PromptInput, format ZetaFormat, host &Host) !(ByteRange, ByteRange) {
	resolved := host.resolve_cursor_region(input, format)!
	return ByteRange{resolved.context.start + resolved.editable_in_context.start, resolved.context.start + resolved.editable_in_context.end}, resolved.context
}

pub fn run_format_prompt(mut example Example, args &FormatPromptArgs, app_state arc.Arc[AppState], progress &ExampleProgress, app AsyncApp, host &Host) ! {
	host.retrieve_context(mut example, app_state.clone(), progress, [.lsp], false, app)!
	// Teacher jumps addresses edits through related-file excerpts and requires
	// the cursor file to be covered. Settled samples have cursor_excerpt but no
	// current-file retrieval, so synthesize it when absent (a no-op for properly
	// retrieved current-file context).
	if args.provider.kind in [.teacher_jumps, .teacher_jumps_non_batching] && example.has_prompt_inputs {
		host.ensure_cursor_excerpt(mut example.prompt_inputs)!
	}
	step := host.start_step(progress, .format_prompt)!
	if !example.has_prompt_inputs {
		return error('prompt_inputs must be set after context retrieval')
	}
	match args.provider.kind {
		.teacher, .teacher_non_batching {
			status := 'formatting teacher prompt'
			host.set_substatus(&step, &status)!
			editable, context := resolved_excerpt_ranges_for_format(&example.prompt_inputs, args.provider.format, host)!
			prompt := teacher_format_prompt(&example, editable, context, args.provider.format == .v0420_diagnostics, host)!
			example.prompt = ExamplePrompt{ input: prompt, provider: args.provider }
			example.has_prompt = true
		}
		.teacher_jumps, .teacher_jumps_non_batching {
			status := 'formatting teacher jumps prompt'
			host.set_substatus(&step, &status)!
			prompt := jumps_format_prompt(&example, args.related_files_budget, host)!
			example.prompt = ExamplePrompt{ input: prompt, provider: args.provider }
			example.has_prompt = true
		}
		.zeta2 {
			status := 'formatting zeta2 prompt'
			host.set_substatus(&step, &status)!
			prompt := host.format_zeta_prompt(&example.prompt_inputs, args.provider.format)!
			prefill := host.get_prefill(&example.prompt_inputs, args.provider.format)!
			mut expected := OptionalString{}
			if example.spec.expected_patches.len > 0 {
				patch := &example.spec.expected_patches[0]
				if output := host.format_expected_output(&example.prompt_inputs, args.provider.format, &patch.patch, patch.cursor_offset) {
					expected = OptionalString{ found: true, text: output.clone() }
				}
			}
			mut rejected := OptionalString{}
			if example.spec.rejected_patch.found {
				if output := host.format_expected_output(&example.prompt_inputs, args.provider.format, &example.spec.rejected_patch.text, ?int(none)) {
					rejected = OptionalString{ found: true, text: output.clone() }
				}
			}
			example.has_prompt = prompt.found
			if prompt.found {
				example.prompt = ExamplePrompt{
					input:           prompt.text.clone()
					expected_output: expected
					rejected_output: rejected
					provider:        args.provider
					prefill:         OptionalString{ found: true, text: prefill }
				}
			} else {
				example.prompt = ExamplePrompt{}
			}
		}
		.unsupported { panic('Cannot format prompt for ${args.provider.kind}') }
	}
}
