// SPDX-License-Identifier: GPL-3.0-or-later
module golang

import net.urllib
import os
import encoding.utf8

pub fn (a &Adapter) client_command(command &string, arguments &[]Json, style PathStyle) ?TaskTemplate {
	if *command != 'gopls.run_tests' || arguments.len == 0 { return none }
	arg := (*arguments)[0].clone()
	return go_test_task_template(&arg, style)
}

pub fn go_test_task_template(arg &Json, style PathStyle) ?TaskTemplate {
	tests_key := 'Tests'
	benchmarks_key := 'Benchmarks'
	tests := json_string_array(arg, &tests_key)
	benchmarks := json_string_array(arg, &benchmarks_key)
	if tests.len == 0 && benchmarks.len == 0 { return none }
	mut args := ['test', '-test.fullpath=true']
	if tests.len == 0 {
		args << '-benchmem'
		args << '-run=^$'
	} else {
		args << '-timeout'
		args << '30s'
		args << '-run'
		args << if tests.len == 1 { '^${tests[0]}$' } else { '^(${tests.clone().join('|')})$' }
	}
	if benchmarks.len > 0 {
		args << '-bench'
		args << if benchmarks.len == 1 {
			'^${benchmarks[0]}$'
		} else {
			'^(${benchmarks.clone().join('|')})$'
		}
	}
	args << '.'
	label := if tests.len > 0 {
		'go test ${tests.join(', ')}'
	} else {
		'go bench ${benchmarks.join(', ')}'
	}
	values := fields(&arg.raw)
	uri_raw := (values['URI'] or { 'null' }).clone()
	mut cwd := Text{}
	if uri := text_value(&uri_raw) {
		if uri.starts_with('file://') {
			tail := uri[7..]
			slash := tail.index('/') or { -1 }
			authority := if slash >= 0 { tail[..slash] } else { tail.clone() }
			encoded_path := if slash >= 0 { tail[slash..] } else { '' }
			decoded := urllib.path_unescape(encoded_path) or { '' }
			if decoded.len > 0 && (style == .windows || authority == '' || authority == 'localhost') {
				mut path := decoded.clone()
				if style == .windows {
					if path.len > 2 && path[0] == `/` && path[2] == `:` { path = path[1..] }
					path = path.replace('/', '\\')
					if authority != '' && authority != 'localhost' {
						path = '\\\\${authority}${path}'
					}
				}
				sep := if style == .windows { '\\' } else { '/' }
				if pos := path.last_index(sep) {
					cwd = Text{ present: true, value: if pos == 0 { sep } else { path[..pos] } }
				}
			}
		}
	}
	return TaskTemplate{ label: label, args: args, cwd: cwd }
}

pub fn (r &RunnableResolver) resolve(local &[]Capture, shared &[]Capture, buffer &string) ?ResolvedRunnable {
	// A row may declare several string fields (e.g. `{ name: "x", label: "y" }`), so
	// the query emits one `@_field_name` + `@run` pair per field, in source order.
	//
	// When the loop body calls `t.Run(tc.<field>, ...)`, `@_field_check` names that
	// field; pick the pair whose `@_field_name` matches it. Without a `@_field_check`
	// (e.g. map-keyed tables) the first pair wins.
	mut reference := Text{}
	for capture in shared {
		if capture.name == '_field_check' {
			reference = Text{ present: true, value: buffer[capture.range.start..capture.range.end] }
			break
		}
	}
	mut pair := 0
	if reference.present {
		mut found := false
		for capture in local {
			if capture.name != '_field_name' { continue }
			if buffer[capture.range.start..capture.range.end] == reference.value {
				found = true
				break
			}
			pair++
		}
		if !found { return none }
	}
	// `@run` and `@_table_test_case_name` tag the same string literal, so the chosen
	// run's text is the case name.
	mut index := 0
	for capture in local {
		if !capture.is_run { continue }
		if index == pair {
			return ResolvedRunnable{
				run_range:      capture.range
				extra_captures: {
					'_table_test_case_name': buffer[capture.range.start..capture.range.end]
				}
			}
		}
		index++
	}
	return none
}

pub fn (p &ContextProvider) build_context(variables &map[string]string, local_abs_path &Text) !map[string]string {
	mut result := map[string]string{}
	if local_abs_path.present {
		buffer_dir := os.dir(local_abs_path.value)
		root := (variables['ZED_WORKTREE_ROOT'] or { variables['WorktreeRoot'] or { '' } }).clone()
		// Prefer the relative form `./my-nested-package/is-here` over
		// absolute path, because it's more readable in the modal, but
		// the absolute path also works.
		result['GO_PACKAGE'] = if root.len > 0 && buffer_dir == root {
			'.'
		} else if root.len > 0 && buffer_dir.starts_with(root + os.path_separator) {
			'./' + buffer_dir[root.len + 1..]
		} else {
			buffer_dir.clone()
		}
		// Walk dirtree up until getting the first go.mod file
		mut dir := buffer_dir.clone()
		mut module_dir := '.'.to_owned()
		for {
			check := call(&p.host, &Request{ op: .is_file, path: os.join_path(dir, 'go.mod') })!
			if check.present {
				module_dir = dir.clone()
				break
			}
			parent := os.dir(dir.clone())
			if parent == dir { break }
			dir = parent.clone()
		}
		result['GO_MODULE_ROOT'] = module_dir.clone()
	}
	for from, to in {
		'_subtest_name':         'GO_SUBTEST_NAME'
		'_table_test_case_name': 'GO_TABLE_TEST_CASE_NAME'
		'_suite_name':           'GO_SUITE_NAME'
	} {
		if value := variables[from] {
			if name := extract_subtest_name(&value) { result[to] = name.clone() }
		} else if from == '_subtest_name' {
			result[to] = ''
		}
	}
	return result
}

pub fn (p &ContextProvider) associated_tasks() []TaskTemplate {
	pkg := '$ZED_CUSTOM_GO_PACKAGE'
	sym := '$ZED_SYMBOL'
	suite := '$ZED_CUSTOM_GO_SUITE_NAME'
	table := '$ZED_CUSTOM_GO_TABLE_TEST_CASE_NAME'
	sub := '$ZED_CUSTOM_GO_SUBTEST_NAME'
	cwd := Text{ present: true, value: '$ZED_DIRNAME' }
	module_cwd := Text{ present: true, value: '$ZED_CUSTOM_GO_MODULE_ROOT' }
	return [
		TaskTemplate{
			label: 'go test ${pkg} -v -run Test${suite}/${sym}'
			args:  [
				'test',
				'-v',
				'-run',
				'\\^Test${suite}\\$/\\^${sym}\\$',
			]
			cwd:   cwd.clone()
			tags:  ['go-testify-suite']
		},
		TaskTemplate{
			label: 'go test ${pkg} -v -run ${sym}/${table}'
			args:  [
				'test',
				'-v',
				'-run',
				'\\^${sym}\\$/\\^${table}\\$',
			]
			cwd:   cwd.clone()
			tags:  [
				'go-table-test-case',
				'go-table-test-case-without-explicit-variable',
			]
		},
		TaskTemplate{
			label: 'go test ${pkg} -run ${sym}'
			args:  [
				'test',
				'-run',
				'\\^${sym}\\$',
			]
			cwd:   cwd.clone()
			tags:  ['go-test']
		},
		TaskTemplate{
			label: 'go test ${pkg} -run ${sym}'
			args:  [
				'test',
				'-run',
				'\\^${sym}\\$',
			]
			cwd:   cwd.clone()
			tags:  ['go-example']
		},
		TaskTemplate{ label: 'go test ${pkg}', args: ['test'], cwd: cwd.clone() },
		TaskTemplate{ label: 'go test ${pkg}', args: ['test'], cwd: cwd.clone(), tags: ['go-package-test'] },
		TaskTemplate{
			label: 'go test ./...'
			args:  [
				'test',
				'./...',
			]
			cwd:   module_cwd.clone()
		},
		TaskTemplate{
			label: 'go test ${pkg} -v -run ${sym}/${sub}'
			args:  [
				'test',
				'-v',
				'-run',
				'\\^${sym}\\$/\\^${sub}\\$',
			]
			cwd:   cwd.clone()
			tags:  ['go-subtest']
		},
		TaskTemplate{
			label: 'go test ${pkg} -bench ${sym}'
			args:  [
				'test',
				'-benchmem',
				"-run='^$'",
				'-bench',
				'\\^${sym}\\$',
			]
			cwd:   cwd.clone()
			tags:  ['go-benchmark']
		},
		TaskTemplate{
			label: 'go test ${pkg} -fuzz=Fuzz -run ${sym}'
			args:  [
				'test',
				'-fuzz=Fuzz',
				'-run',
				'\\^${sym}\\$',
			]
			cwd:   cwd.clone()
			tags:  ['go-fuzz']
		},
		TaskTemplate{
			label: 'go run ${pkg}'
			args:  [
				'run',
				'.',
			]
			cwd:   cwd.clone()
			tags:  ['go-main']
		},
		TaskTemplate{ label: 'go generate ${pkg}', args: ['generate'], cwd: cwd.clone(), tags: ['go-generate'] },
		TaskTemplate{
			label: 'go generate ./...'
			args:  [
				'generate',
				'./...',
			]
			cwd:   module_cwd.clone()
		},
	]
}

pub fn (p &ContextProvider) runnable_resolver() RunnableResolver { return RunnableResolver{} }

pub fn extract_subtest_name(input &string) ?string {
	content := if input.starts_with('`') && input.ends_with('`') {
		input.trim('`')
	} else {
		input.trim('"')
	}
	mut result := ''
	for c in content.runes() {
		ch := if utf8.is_space(c) { `_` } else { c }
		if ch in [`.`, `*`, `+`, `?`, `^`, `$`, `{`, `}`, `(`, `)`, `|`, `[`, `]`, `\\`, `"`, `'`] {
			result += '\\'
		}
		result += ch.str()
	}
	return result
}
