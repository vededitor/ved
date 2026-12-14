module gpuibenchmacro

import strconv

fn fixture_meta(name string, value string) Meta {
	return Meta{path: [name.clone()], form: if name == 'seeds' { .list } else { .assignment }, tokens: TokenStream{text: value}}
}
// The fixture parser returns typed syn results for each request; expansion is
// exercised independently of that external parser's implementation.
fn fixture_parse_meta(input TokenStream) ![]Meta {
	if input.text == 'bad-meta' { return error('meta parser error') }
	if input.text == 'full' {
		return [fixture_meta('fps', '120'), fixture_meta('inputs', 'inputs.iter()'), fixture_meta('input_name', 'sizes'), fixture_meta('group', 'trees'), fixture_meta('sample_size', '25'), fixture_meta('seeds', '3,5'), fixture_meta('iterations', '2')]
	}
	if input.text == 'duplicates' { return [fixture_meta('seed', '1'), fixture_meta('seeds', '2')] }
	if input.text == 'last-wins' { return [fixture_meta('fps', '50'), fixture_meta('fps', '90')] }
	if input.text == 'wrong-shape' { return [Meta{path: ['seed'], form: .list, tokens: TokenStream{text: '2'}}] }
	name := input.text.all_before(':')
	value := input.text.all_after(':')
	return [fixture_meta(name, value)]
}
fn fixture_integer(input TokenStream, _ IntegerWidth) !u64 {
	return strconv.parse_uint(input.text, 10, 64)
}
fn fixture_integers(input TokenStream) ![]u64 {
	if input.text.len == 0 { return []u64{} }
	mut result := []u64{}
	for number in input.text.split(',') { result << strconv.parse_uint(number, 10, 64)! }
	return result
}
fn fixture_expression(input TokenStream) !TokenStream {
	if input.text == 'invalid' { return error('invalid expression') }
	return input
}
fn fixture_string(input TokenStream) !string {
	if input.text == 'invalid' { return error('expected string literal') }
	return input.text.clone()
}
fn fixture_rng() Argument { return Argument{typ: Type{kind: .path, segments: ['rand', 'rngs', 'StdRng']}} }
fn fixture_context() Argument { return Argument{typ: Type{kind: .reference, elements: [Type{kind: .path, segments: ['BenchAppContext']}]}} }
fn fixture_parse_function(input TokenStream) !Function {
	if input.text == 'malformed' { return error('function parser error') }
	mut arguments := []Argument{}
	match input.text {
		'input-rng-first' { arguments = [fixture_rng(), Argument{typ: Type{kind: .reference}}, fixture_context()] }
		'input-rng-middle' { arguments = [Argument{typ: Type{kind: .reference}}, fixture_rng(), fixture_context()] }
		'input-rng-last' { arguments = [Argument{typ: Type{kind: .reference}}, fixture_context(), fixture_rng()] }
		'input' { arguments = [Argument{typ: Type{kind: .reference}}, fixture_context()] }
		'rng' { arguments = [fixture_context(), fixture_rng()] }
		'duplicate-rng' { arguments = [fixture_rng(), fixture_context(), fixture_rng()] }
		'borrowed-rng' { arguments = [Argument{typ: Type{kind: .reference, elements: [Type{kind: .path, segments: ['StdRng']}]}}, fixture_context()] }
		'self' { arguments = [Argument{is_receiver: true}] }
		'empty' {}
		'extra' { arguments = [fixture_context(), fixture_context()] }
		else { arguments = [fixture_context()] }
	}
	return Function{name: 'layout', is_async: input.text == 'async', arguments: arguments, original: input}
}
fn fixture_print(function &Function, name &string) TokenStream {
	assert function.name == 'layout' && *name == '__gpui_bench_layout'
	return TokenStream{text: '#[inline]\nfn ${*name}() { original_body(); }'}
}
fn fixture_syntax() Syntax {
	return Syntax{parse_meta: fixture_parse_meta, parse_integer: fixture_integer, parse_integer_list: fixture_integers, parse_expression: fixture_expression, parse_string: fixture_string, parse_function: fixture_parse_function, print_renamed_function: fixture_print}
}
fn fixture_bench(args string, signature string) TokenStream {
	syntax := fixture_syntax()
	return bench(TokenStream{text: args}, TokenStream{text: signature}, &syntax)
}
fn test_default_benchmark_has_independent_context_teardown_and_original_function() {
	result := fixture_bench('', 'context')
	assert result.text.contains('#[inline]\nfn __gpui_bench_layout() { original_body(); }')
	assert result.text.contains('fn layout(criterion: &mut criterion::Criterion<gpui::BenchMeasurement>)')
	assert result.text.contains('gpui::BenchReport::default()')
	assert result.text.contains('criterion.bench_function(&name, { let report = report.clone(); move |bencher|')
	assert result.text.contains('gpui_platform::current_headless_renderer()')
	assert result.text.contains('gpui_platform::bench_text_system()')
	assert result.text.contains('__gpui_bench_layout(&mut cx);\ncx.teardown();')
	assert result.text.contains('report.print(&name)')
	assert !result.text.contains('calculate_seeds')
	assert !result.text.contains('seed_from_u64')
	assert !result.text.contains('benchmark_group')
}
fn test_inputs_seeds_grouping_and_rng_argument_order() {
	for signature in ['input-rng-first', 'input-rng-middle', 'input-rng-last'] {
		result := fixture_bench('full', signature.clone())
		assert result.text.contains('gpui::BenchReport::with_fps(120)')
		assert result.text.contains('criterion.benchmark_group("trees")')
		assert result.text.contains('group.sample_size(25)')
		assert result.text.contains('for input in inputs.iter()')
		assert result.text.contains('gpui::calculate_seeds(2, &[3, 5]).0')
		assert result.text.contains('format!("{}/seed-{}", input, seed)')
		assert result.text.contains('format!("{}/{}/{}", "trees", "sizes", parameter)')
		assert result.text.contains('group.bench_with_input(criterion::BenchmarkId::new("sizes", &parameter), &input')
		assert result.text.contains('let rng = gpui::private::rand::SeedableRng::seed_from_u64(seed)')
		assert result.text.contains('move |bencher, input|')
		assert result.text.contains('group.finish()')
		expected := match signature {
			'input-rng-first' { '__gpui_bench_layout(rng, input, &mut cx);' }
			'input-rng-middle' { '__gpui_bench_layout(input, rng, &mut cx);' }
			else { '__gpui_bench_layout(input, &mut cx, rng);' }
		}
		assert result.text.contains(expected)
	}
	no_rng := fixture_bench('inputs:values', 'input')
	assert no_rng.text.contains('benchmark_group(stringify!(layout))')
	assert no_rng.text.contains('BenchmarkId::new(stringify!(layout), &parameter)')
	assert no_rng.text.contains('let parameter = input.to_string()')
	assert !no_rng.text.contains('calculate_seeds')
	seeded := fixture_bench('seed:9', 'rng')
	assert seeded.text.contains('calculate_seeds(1, &[9])')
	assert seeded.text.contains('format!("{}/seed-{}", stringify!(layout), seed)')
	empty_seeds := fixture_bench('seeds:', 'rng')
	assert empty_seeds.text.contains('calculate_seeds(1, &[])')
	implicit := fixture_bench('', 'rng')
	assert implicit.text.contains('calculate_seeds(1, &[])')
	last := fixture_bench('last-wins', 'context')
	assert last.text.contains('with_fps(90)') && !last.text.contains('with_fps(50)')
}
fn test_attribute_and_signature_errors_are_emitted() {
	for name in ['iterations', 'fps', 'sample_size'] {
		result := fixture_bench('${name}:0', 'rng')
		assert result.text.contains('`${name}` must be greater than zero')
	}
	for name in ['seed', 'seeds', 'iterations'] {
		result := fixture_bench('${name}:1', 'context')
		assert result.text.contains('require a `StdRng` parameter')
	}
	for name in ['input_name', 'group', 'sample_size'] {
		result := fixture_bench('${name}:1', 'context')
		assert result.text.contains('`${name}` requires `inputs`')
	}
	cases := {
		'async': 'does not support async'
		'self': 'cannot take `self`'
		'duplicate-rng': 'provides one `StdRng`'
		'borrowed-rng': 'provides `StdRng` by value'
		'empty': 'expected `(cx: &mut BenchAppContext)`'
		'extra': 'expected `(cx: &mut BenchAppContext)`'
		'malformed': 'function parser error'
	}
	for signature, expected in cases {
		result := fixture_bench('', signature)
		assert result.text.starts_with('compile_error!(') && result.text.contains(expected)
	}
	assert fixture_bench('duplicates', 'rng').text.contains('accepts one of `seed = N` or `seeds(...)`, once')
	assert fixture_bench('unknown:1', 'context').text.contains('only accepts')
	assert fixture_bench('bad-meta', 'context').text.contains('meta parser error')
	assert fixture_bench('wrong-shape', 'rng').text.contains('expected `=`')
	assert fixture_bench('inputs:invalid', 'input').text.contains('invalid expression')
	assert fixture_bench('group:invalid', 'input').text.contains('expected string literal')
	assert fixture_bench('fps:not-a-number', 'context').text.starts_with('compile_error!(')
	assert fixture_bench('inputs:values', 'context').text.contains('expected `(input: &Input, cx: &mut BenchAppContext)`')
}
