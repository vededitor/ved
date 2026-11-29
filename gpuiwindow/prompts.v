// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct NativePromptReceiver {
pub mut:
	receiver_id ?u64
}

// Returns the identity of the single-use receiver. Completion is supplied by
// the platform or a custom prompt via App.complete_prompt and can be taken once.
pub fn (mut window Window) prompt(level PromptLevel, message string, detail ?string, answers []PromptButton, mut cx App) !u64 {
	builder := cx.input.prompt_builder or { panic('Re-entrant window prompting is not supported by GPUI') }
	cx.input.prompt_builder = none
	input := PromptInput{ level: level, message: message, detail: detail, answers: answers.clone() }
	if !builder.custom {
		platform := cx.native_value[NativePromptReceiver](HostRequest{ kind: 'platform_window.prompt', window_id: window.window_id_value(), payload: json2.encode(input.clone()) }) or {
			cx.input.prompt_builder = builder
			return err
		}
		if receiver := platform.receiver_id {
			if receiver !in cx.input.prompt_results {
				cx.input.prompt_channels[receiver] = true
				cx.input.prompt_owners[receiver] = window.window_id_value()
			}
			cx.input.prompt_builder = builder
			return receiver
		}
	}
	receiver := window.build_custom_prompt(builder, input, mut cx) or {
		cx.input.prompt_builder = builder
		return err
	}
	cx.input.prompt_builder = builder
	return receiver
}

fn (mut window Window) build_custom_prompt(builder PromptBuilder, requested PromptInput, mut cx App) !u64 {
	receiver := cx.new_prompt_receiver()
	cx.input.prompt_owners[receiver] = window.window_id_value()
	mut input := requested.clone()
	input.receiver_id = receiver
	cx.emit(HostEffect{ kind: 'prompt.channel.create', id: receiver, window_id: window.window_id_value() })
	mut handle := RenderablePromptHandle{}
	if builder.custom {
		answer := window.invoke_callback(builder.callback_id, CallbackInput{ prompt: input.clone() }, mut cx) or {
			cx.cancel_prompt_receiver(receiver)
			return err
		}
		handle = answer.prompt or {
			cx.cancel_prompt_receiver(receiver)
			return error('custom prompt builder did not return a renderable prompt handle')
		}
	} else {
		handle = cx.native_value[RenderablePromptHandle](HostRequest{ kind: 'prompt_builder.default', window_id: window.window_id_value(), payload: json2.encode(input) }) or {
			cx.cancel_prompt_receiver(receiver)
			return err
		}
	}
	// The source builder receives this exact oneshot sender; the receiver stays
	// independent of the rendered handle and is completed by its prompt action.
	handle.receiver_id = receiver
	window.release_rendered_prompt(mut cx)
	window.input.prompt = handle
	return receiver
}

pub fn (window &Window) has_active_prompt() bool { return window.input.prompt != none }

pub fn (mut cx App) new_prompt_receiver() u64 {
	receiver := cx.allocate_id()
	cx.input.prompt_channels[receiver] = true
	return receiver
}

pub fn (mut cx App) cancel_prompt_receiver(receiver u64) {
	cx.input.prompt_channels.delete(receiver)
	cx.input.prompt_owners.delete(receiver)
	cx.input.prompt_results.delete(receiver)
	cx.emit(HostEffect{ kind: 'prompt.channel.cancel', id: receiver })
}

pub fn (mut cx App) complete_prompt(receiver u64, result PromptResult) {
	if receiver in cx.input.prompt_channels {
		cx.input.prompt_channels.delete(receiver)
		cx.input.prompt_owners.delete(receiver)
		cx.input.prompt_results[receiver] = result.clone()
	}
}

pub fn (mut cx App) cancel_prompt_sender(receiver u64) {
	if receiver in cx.input.prompt_channels {
		cx.input.prompt_channels.delete(receiver)
		cx.input.prompt_owners.delete(receiver)
		cx.input.prompt_results[receiver] = PromptResult{ failure: 'prompt sender was dropped' }
		cx.emit(HostEffect{ kind: 'prompt.channel.cancel', id: receiver })
	}
}

fn (mut window Window) release_rendered_prompt(mut cx App) {
	prompt := window.input.prompt or { return }
	window.input.prompt = none
	cx.emit(HostEffect{ kind: 'prompt_handle.release', window_id: window.window_id_value(), entity_id: prompt.view_id, handler_id: prompt.receiver_id })
	cx.cancel_prompt_sender(prompt.receiver_id)
}

pub fn (host &InputHost) prompt_result(receiver u64) ?PromptResult {
	if result := host.prompt_results[receiver] { return result.clone() }
	return none
}

pub fn (mut cx App) take_prompt_result(receiver u64) ?PromptResult {
	result := (&cx.input).prompt_result(receiver) or { return none }
	cx.input.prompt_results.delete(receiver)
	return result
}
