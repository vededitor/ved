module gpuibenchmacro

pub struct TokenStream implements IClone {
pub:
	text string
}
pub enum MetaForm { assignment list }
pub struct Meta {
pub:
	path []string
	form MetaForm
	tokens TokenStream
}
pub enum IntegerWidth { u64_value usize_value }
pub enum TypeKind { path reference other }
pub struct Type implements IClone {
pub:
	kind TypeKind
	segments []string
	elements []Type
}
pub struct Argument implements IClone {
pub:
	is_receiver bool
	typ Type
}
pub struct Function implements IClone {
pub:
	name string
	is_async bool
	arguments []Argument
	original TokenStream
}
// Parsing and printing are boundaries to syn/quote. Attribute interpretation,
// validation and complete benchmark expansion stay in this V module.
pub struct Syntax {
pub:
	@[required]
	parse_meta fn (TokenStream) ![]Meta
	@[required]
	parse_integer fn (TokenStream, IntegerWidth) !u64
	@[required]
	parse_integer_list fn (TokenStream) ![]u64
	@[required]
	parse_expression fn (TokenStream) !TokenStream
	@[required]
	parse_string fn (TokenStream) !string
	@[required]
	parse_function fn (TokenStream) !Function
	@[required]
	print_renamed_function fn (&Function, &string) TokenStream
}
struct Options {
mut:
	fps ?u64
	has_inputs bool
	inputs string
	has_input_name bool
	input_name string
	has_group bool
	group string
	sample_size ?u64
	has_explicit_seeds bool
	explicit_seeds []u64
	iterations ?u64
}

pub fn bench(args TokenStream, function TokenStream, syntax &Syntax) TokenStream {
	options := parse_options(args, syntax) or { return error_to_stream(err.msg()) }
	// The frame budget math lives in `BenchReport` so `bench_context` is the
	// single source of truth; `default()` supplies the default frame rate.
	report_expr := if fps := options.fps { 'gpui::BenchReport::with_fps(${fps})' } else { 'gpui::BenchReport::default()' }
	inner := syntax.parse_function(function) or { return error_to_stream(err.msg()) }
	if inner.is_async { return error_to_stream('#[gpui::bench] does not support async benchmark functions yet') }
	inner_name := '__gpui_bench_${inner.name}'
	expected := if options.has_inputs { '`(input: &Input, cx: &mut BenchAppContext)`' } else { '`(cx: &mut BenchAppContext)`' }
	mut call_arguments := []string{}
	mut takes_rng := false
	mut positional_count := 0
	for index in 0 .. inner.arguments.len {
		argument := &inner.arguments[index]
		if argument.is_receiver { return error_to_stream('#[gpui::bench] functions cannot take `self`') }
		if is_std_rng(&argument.typ) {
			if takes_rng { return error_to_stream('#[gpui::bench] provides one `StdRng`') }
			takes_rng = true
			call_arguments << 'rng'
			continue
		}
		if argument.typ.kind == .reference && argument.typ.elements.len == 1 && is_std_rng(&argument.typ.elements[0]) {
			return error_to_stream('#[gpui::bench] provides `StdRng` by value; take `rng: StdRng`')
		}
		if options.has_inputs && positional_count == 0 { call_arguments << 'input' }
		else if (options.has_inputs && positional_count == 1) || (!options.has_inputs && positional_count == 0) { call_arguments << '&mut cx' }
		else { return signature_error(&expected) }
		positional_count++
	}
	if positional_count != if options.has_inputs { 2 } else { 1 } { return signature_error(&expected) }
	if !takes_rng && (options.has_explicit_seeds || options.iterations != none) {
		return error_to_stream('#[gpui::bench] `seed`, `seeds`, and `iterations` require a `StdRng` parameter')
	}
	// Criterion calls the routine several times (warm-up, then each sample), so the
	// context and the RNG are rebuilt on every call: each one measures the same seed.
	rng := if takes_rng { 'let rng = gpui::private::rand::SeedableRng::seed_from_u64(seed);' } else { '' }
	routine := '${rng}\nlet mut cx = gpui::BenchAppContext::new_with_platform_and_report(gpui::bench_platform(Some(Box::new(|| { gpui_platform::current_headless_renderer() })), gpui_platform::bench_text_system()), Some(stringify!(${inner.name})), bencher, report.clone());\n${inner_name}(${call_arguments.join(', ')});\ncx.teardown();'
	mut benchmark := ''
	if options.has_inputs {
		input_name := if options.has_input_name { rust_string(&options.input_name) } else { 'stringify!(${inner.name})' }
		group_name := if options.has_group { rust_string(&options.group) } else { 'stringify!(${inner.name})' }
		sample_size := if size := options.sample_size { 'group.sample_size(${size});' } else { '' }
		parameter := if takes_rng { 'format!("{}/seed-{}", input, seed)' } else { 'input.to_string()' }
		run := '// One report per benchmark: per-iteration metrics differ across\n// inputs and seeds, so blending them would make the summary meaningless.\nlet report = ${report_expr};\nlet parameter = ${parameter};\nlet report_name = format!("{}/{}/{}", ${group_name}, ${input_name}, parameter);\ngroup.bench_with_input(criterion::BenchmarkId::new(${input_name}, &parameter), &input, { let report = report.clone(); move |bencher, input| { ${routine} } });\nreport.print(&report_name);'
		loop_body := for_each_seed(&run, takes_rng, &options)
		benchmark = 'let mut group = criterion.benchmark_group(${group_name});\n${sample_size}\nfor input in ${options.inputs} {\n${loop_body}\n}\ngroup.finish();'
	} else {
		if options.has_input_name { return error_to_stream('#[gpui::bench] `input_name` requires `inputs`') }
		if options.has_group { return error_to_stream('#[gpui::bench] `group` requires `inputs`') }
		if options.sample_size != none { return error_to_stream('#[gpui::bench] `sample_size` requires `inputs`') }
		name := if takes_rng { 'format!("{}/seed-{}", stringify!(${inner.name}), seed)' } else { 'stringify!(${inner.name}).to_string()' }
		run := 'let report = ${report_expr};\nlet name = ${name};\ncriterion.bench_function(&name, { let report = report.clone(); move |bencher| { ${routine} } });\nreport.print(&name);'
		benchmark = for_each_seed(&run, takes_rng, &options)
	}
	renamed := syntax.print_renamed_function(&inner, &inner_name)
	return TokenStream{text: '${renamed.text}\nfn ${inner.name}(criterion: &mut criterion::Criterion<gpui::BenchMeasurement>) {\n${benchmark}\n}'}
}

fn parse_options(args TokenStream, syntax &Syntax) !Options {
	mut options := Options{}
	if args.text.len == 0 { return options }
	metadata := syntax.parse_meta(args)!
	for meta in metadata {
		if meta.path == ['seed'] || meta.path == ['seeds'] {
			if options.has_explicit_seeds { return error('#[gpui::bench] accepts one of `seed = N` or `seeds(...)`, once') }
			if meta.path == ['seed'] {
				if meta.form != .assignment { return error('expected `=`') }
				options.explicit_seeds = [syntax.parse_integer(meta.tokens.clone(), .u64_value)!]
			} else {
				if meta.form != .list { return error('expected parentheses') }
				options.explicit_seeds = syntax.parse_integer_list(meta.tokens.clone())!
			}
			options.has_explicit_seeds = true
		} else if meta.path == ['iterations'] {
			if meta.form != .assignment { return error('expected `=`') }
			value := syntax.parse_integer(meta.tokens.clone(), .u64_value)!
			if value == 0 { return error('#[gpui::bench] `iterations` must be greater than zero') }
			options.iterations = value
		} else if meta.path == ['fps'] {
			if meta.form != .assignment { return error('expected `=`') }
			value := syntax.parse_integer(meta.tokens.clone(), .u64_value)!
			if value == 0 { return error('#[gpui::bench] `fps` must be greater than zero') }
			options.fps = value
		} else if meta.path == ['inputs'] {
			if meta.form != .assignment { return error('expected `=`') }
			value := syntax.parse_expression(meta.tokens.clone())!
			options.inputs = value.text.clone()
			options.has_inputs = true
		} else if meta.path == ['input_name'] {
			if meta.form != .assignment { return error('expected `=`') }
			options.input_name = syntax.parse_string(meta.tokens.clone())!
			options.has_input_name = true
		} else if meta.path == ['group'] {
			if meta.form != .assignment { return error('expected `=`') }
			options.group = syntax.parse_string(meta.tokens.clone())!
			options.has_group = true
		} else if meta.path == ['sample_size'] {
			if meta.form != .assignment { return error('expected `=`') }
			value := syntax.parse_integer(meta.tokens.clone(), .usize_value)!
			if value == 0 { return error('#[gpui::bench] `sample_size` must be greater than zero') }
			options.sample_size = value
		} else {
			return error('#[gpui::bench] only accepts `fps = N`, `inputs = EXPR`, `input_name = "..."`, `group = "..."`, `sample_size = N`, `seed = N`, `seeds(...)`, and `iterations = N`')
		}
	}
	return options
}
fn for_each_seed(run &string, takes_rng bool, options &Options) string {
	if !takes_rng { return run.clone() }
	iterations := options.iterations or { u64(1) }
	mut seeds := []string{}
	for seed in options.explicit_seeds { seeds << seed.str() }
	return 'for seed in gpui::calculate_seeds(${iterations}, &[${seeds.join(', ')}]).0 {\n${*run}\n}'
}
fn signature_error(expected &string) TokenStream {
	return error_to_stream('#[gpui::bench] expected ${*expected}, optionally with a `StdRng`')
}
pub fn is_std_rng(typ &Type) bool { return typ.kind == .path && typ.segments.len > 0 && typ.segments.last() == 'StdRng' }
pub fn error_to_stream(message string) TokenStream { return TokenStream{text: 'compile_error!(${rust_string(&message)});'} }
fn rust_string(value &string) string {
	mut out := '"'
	for ch in value.runes() {
		match ch {
			`\\` { out += '\\\\' }
			`"` { out += '\\"' }
			`\n` { out += '\\n' }
			`\r` { out += '\\r' }
			`\t` { out += '\\t' }
			else { if ch < 32 || ch == 127 { out += '\\u{${u32(ch).hex()}}' } else { out += ch.str() } }
		}
	}
	return out + '"'
}
