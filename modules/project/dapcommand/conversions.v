// SPDX-License-Identifier: GPL-3.0-or-later
module dapcommand

fn variables_to_proto(input []Variable, conversions &ProtoConversions) []ProtoVariable {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoVariable{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.variable_to_proto(item)
	}
	values = []Variable{}
	return result
}

fn variables_from_proto(input []ProtoVariable, conversions &ProtoConversions) []Variable {
	mut values := input
	values.reverse_in_place()
	mut result := []Variable{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.variable_from_proto(item)
	}
	values = []ProtoVariable{}
	return result
}

fn modules_to_proto(input []DebugModule, conversions &ProtoConversions) []ProtoModule {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoModule{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.module_to_proto(item)
	}
	values = []DebugModule{}
	return result
}

fn modules_from_proto(input []ProtoModule, conversions &ProtoConversions) []DebugModule {
	mut values := input
	values.reverse_in_place()
	mut result := []DebugModule{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.module_from_proto(item) or {
			drop_owned(err)
			continue
		}
	}
	values = []ProtoModule{}
	return result
}

fn sources_to_proto(input []Source, conversions &ProtoConversions) []ProtoSource {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoSource{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.source_to_proto(item)
	}
	values = []Source{}
	return result
}

fn sources_from_proto(input []ProtoSource, conversions &ProtoConversions) []Source {
	mut values := input
	values.reverse_in_place()
	mut result := []Source{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.source_from_proto(item)
	}
	values = []ProtoSource{}
	return result
}

fn frames_to_proto(input []StackFrame, conversions &ProtoConversions) []ProtoStackFrame {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoStackFrame{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.frame_to_proto(item)
	}
	values = []StackFrame{}
	return result
}

fn frames_from_proto(input []ProtoStackFrame, conversions &ProtoConversions) []StackFrame {
	mut values := input
	values.reverse_in_place()
	mut result := []StackFrame{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.frame_from_proto(item)
	}
	values = []ProtoStackFrame{}
	return result
}

fn scopes_to_proto(input []Scope, conversions &ProtoConversions) []ProtoScope {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoScope{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.scope_to_proto(item)
	}
	values = []Scope{}
	return result
}

fn scopes_from_proto(input []ProtoScope, conversions &ProtoConversions) []Scope {
	mut values := input
	values.reverse_in_place()
	mut result := []Scope{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.scope_from_proto(item)
	}
	values = []ProtoScope{}
	return result
}

fn completions_to_proto(input []CompletionItem, conversions &ProtoConversions) []ProtoCompletionItem {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoCompletionItem{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.completion_to_proto(item)
	}
	values = []CompletionItem{}
	return result
}

fn completions_from_proto(input []ProtoCompletionItem, conversions &ProtoConversions) []CompletionItem {
	mut values := input
	values.reverse_in_place()
	mut result := []CompletionItem{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.completion_from_proto(item)
	}
	values = []ProtoCompletionItem{}
	return result
}

fn threads_to_proto(input []DebugThread, conversions &ProtoConversions) []ProtoThread {
	mut values := input
	values.reverse_in_place()
	mut result := []ProtoThread{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.thread_to_proto(item)
	}
	values = []DebugThread{}
	return result
}

fn threads_from_proto(input []ProtoThread, conversions &ProtoConversions) []DebugThread {
	mut values := input
	values.reverse_in_place()
	mut result := []DebugThread{cap: values.len}
	for values.len > 0 {
		item := values.pop()
		result << conversions.thread_from_proto(item)
	}
	values = []ProtoThread{}
	return result
}

fn context_to_proto(value ?EvaluateContext, conversions &ProtoConversions) ?i32 {
	if context := value { return conversions.evaluate_context_to_proto(context) }
	return none
}
