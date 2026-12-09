// SPDX-License-Identifier: Apache-2.0
// Translated from crates/util_macros/src/util_macros.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module utilmacros

import strconv

pub enum TargetOs { windows other }

// Literal parsing and token emission are explicit typed boundaries for syn,
// quote and proc_macro. Callers pass the parsed literal's contents and receive
// an owned replacement. They do not pass raw quoted source text.
pub fn path(value &string, target TargetOs) string {
	if target != .windows { return value.clone() }
	result := value.replace('/', '\\')
	return if result.starts_with('\\') { 'C:' + result } else { result }
}

pub fn uri(value &string, target TargetOs) string {
	return if target == .windows { value.replace('file:///', 'file:///C:/') } else { value.clone() }
}

pub fn line_endings(value &string, target TargetOs) string {
	return if target == .windows { value.replace('\n', '\r\n') } else { value.clone() }
}

pub enum Importance { critical important average iffy fluff }

pub const suf_normal = '__ZED_PERF_FN'
pub const suf_mdata = '__ZED_PERF_MDATA'
pub const iter_env_var = 'ZED_PERF_ITER'
pub const mdata_line_pref = 'ZED_MDATA_'
pub const weight_default = '50'
pub const mdata_version = '0'

// These field values are expression tokens, not prematurely evaluated numbers.
// The target test emitter resolves expressions in the test's lexical scope.
pub struct PerfArgument implements IClone {
pub:
	name  string
	value ?string
}

pub struct PerfArgs implements IClone {
pub mut:
	iterations ?string
	weight     ?string
	importance Importance = .average
}

pub fn (mut args PerfArgs) parse_into(meta &PerfArgument) ! {
	match meta.name {
		'iterations' { args.iterations = (meta.value or { return error('expected value for iterations') }).clone() }
		'weight' { args.weight = (meta.value or { return error('expected value for weight') }).clone() }
		'critical', 'important', 'average', 'iffy', 'fluff' {
			if meta.value != none { return error('unexpected value after importance') }
			args.importance = match meta.name {
				'critical' { .critical }
				'important' { .important }
				'iffy' { .iffy }
				'fluff' { .fluff }
				else { .average }
			}
		}
		else { return error('unexpected identifier') }
	}
}

pub struct FunctionDefinition implements IClone {
pub:
	attributes      []string
	visibility      string
	name            string
	parameters      string
	return_type     string
	type_parameters []string
	body            string
}

// The protocol identifier retains the upstream harness suffix. V declarations
// use a lowercase spelling; the host emitter registers `name` for `v_name()`.
// This avoids disabling normal V/ownership checks for generated source.
pub fn (function &FunctionDefinition) v_name() string {
	if function.name.ends_with(suf_normal) {
		return function.name[..function.name.len - suf_normal.len] + '__zed_perf_fn'
	}
	if function.name.ends_with(suf_mdata) {
		return function.name[..function.name.len - suf_mdata.len] + '__zed_perf_mdata'
	}
	return function.name.clone()
}

// V has no Rust procedural-macro ABI. This owned AST is the host emitter
// boundary; it preserves every function attribute, signature component and
// body while performing the same transformations as the Rust macro.
pub fn perf(arguments &[]PerfArgument, input FunctionDefinition, enabled bool) ![]FunctionDefinition {
	mut args := PerfArgs{}
	for argument in arguments { args.parse_into(argument)! }
	mut attributes := input.attributes.clone()
	mut has_test := false
	for attribute in attributes {
		if attribute.all_before('(').all_before('=').trim_space().all_after_last('::') == 'test' { has_test = true }
	}
	if !has_test { attributes << 'test' }
	attributes << 'allow(non_snake_case)'
	if !enabled {
		return [FunctionDefinition{
			attributes: attributes
			visibility: input.visibility.clone()
			name: input.name.clone()
			parameters: input.parameters.clone()
			return_type: input.return_type.clone()
			type_parameters: input.type_parameters.clone()
			body: input.body.clone()
		}]
	}
	main_name := input.name + suf_normal
	meta_name := input.name + suf_mdata
	main_body := 'iter_value := os.getenv("${iter_env_var}")\niter_count := utilmacros.parse_iteration_count(&iter_value) or { panic(err) }\nfor _ in u64(0) .. iter_count {\n${input.body}\n}'
	mut metadata := []string{}
	if iterations := args.iterations { metadata << 'println("${mdata_line_pref} iter_count " + (${iterations}).str())' }
	weight := args.weight or { weight_default }
	metadata << 'println("${mdata_line_pref} weight " + (${weight}).str())'
	metadata << 'println("${mdata_line_pref} importance ${args.importance}")'
	metadata << 'println("${mdata_line_pref} version ${mdata_version}")'
	return [
		FunctionDefinition{
			attributes: attributes
			visibility: input.visibility.clone()
			name: main_name
			parameters: input.parameters.clone()
			return_type: input.return_type.clone()
			type_parameters: input.type_parameters.clone()
			body: main_body
		},
		FunctionDefinition{
			attributes: ['test', 'allow(non_snake_case)']
			visibility: input.visibility.clone()
			name: meta_name
			body: metadata.join('\n')
		},
	]
}

// Matches env::var(...).unwrap().parse::<usize>().unwrap() for the target
// harness. Missing, signed-negative, overflowing and nonnumeric values fail.
pub fn parse_iteration_count(value &string) !u64 {
	if value.len == 0 { return error('missing ${iter_env_var}') }
	return strconv.parse_uint(*value, 10, 64)
}
