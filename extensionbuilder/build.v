module extensionbuilder

import os
import encoding.utf8

pub fn (builder &ExtensionBuilder) compile_extension(extension_dir &string, mut manifest Manifest, options CompileExtensionOptions) ! {
	host:=builder.host.get()
	start:=host.monotonic_seconds()
	host.populate_defaults(extension_dir,mut manifest)!
	if !os.is_abs_path(*extension_dir) { return error('extension dir "${*extension_dir}" is not an absolute path') }
	host.create_dir_all(&builder.cache_dir) or { return error('creating cache directory: ${err}') }
	if !options.max_concurrency.unbounded && options.max_concurrency.limit==0 { return error('compilation concurrency must be nonzero') }
	plan:=CompilationPlan{builder:builder.clone(),extension_dir:extension_dir.clone(),manifest:manifest.clone(),options:options}
	if plan.job_count()>0 {
		results:=host.run_plan(plan)!
		for result in results { if version:=result.version { manifest.version=version.clone() } }
	}
	elapsed:=host.monotonic_seconds()-start
	builder.info('finished compiling extension "${*extension_dir}" in ${elapsed:.2f}s')
}

pub fn (builder &ExtensionBuilder) compile_rust_extension(extension_dir &string, manifest &Manifest, options &CompileExtensionOptions) !string {
	host:=builder.host.get()
	builder.install_rust_wasm_target_if_needed()!
	cargo_path:=os.join_path(extension_dir.clone(),'Cargo.toml')
	toml:=host.read_text(&cargo_path)!
	package:=host.parse_cargo_package(&toml)!
	builder.info('compiling Rust crate for extension "${*extension_dir}"')
	mut args:=['build','--target',rust_target]
	if options.release { args<<'--release' }
	args<<'--target-dir';args<<os.join_path(extension_dir.clone(),'target')
	// WASI builds do not work with sccache and just stuck, so disable it.
	spec:=ProcessSpec{command:'cargo',args:args,cwd:extension_dir.clone(),env:{'RUSTC_WRAPPER':''}}
	output:=host.run(&spec) or { return error('running `cargo`: ${err}') }
	if !output.success { return error('failed to build extension ${output.stderr}') }
	builder.info('compiled Rust crate for extension "${*extension_dir}"')
	// The wasm32-wasip2 target normalizes `-` in package names to `_` in the resulting `.wasm` file.
	wasm_path:=os.join_path(extension_dir.clone(),'target',rust_target,if options.release { 'release' } else { 'debug' },package.replace('-','_')+'.wasm')
	builder.info('encoding wasm component for extension "${*extension_dir}"')
	bytes:=host.read_bytes(&wasm_path) or { return error('reading output module "${wasm_path}": ${err}') }
	stripped:=builder.strip_custom_sections(&bytes) or { return error('stripping debug sections from wasm component: ${err}') }
	version:=host.parse_wasm_version(&manifest.id,&stripped) or { return error('compiled wasm did not contain a valid zed extension api version: ${err}') }
	path:=os.join_path(extension_dir.clone(),'extension.wasm')
	host.write_bytes(&path,&stripped) or { return error('writing extension.wasm: ${err}') }
	builder.info('extension "${*extension_dir}" written to "${path}"')
	return version
}

pub fn (builder &ExtensionBuilder) compile_grammar(extension_dir &string, grammar_name &string, grammar &GrammarManifestEntry, clang_path &string) ! {
	host:=builder.host.get()
	repo:=os.join_path(extension_dir.clone(),'grammars',grammar_name.clone())
	wasm:=repo+'.wasm'
	builder.info('checking out ${*grammar_name} parser')
	builder.checkout_repo(&repo,&grammar.repository,&grammar.revision)!
	base:=if path:=grammar.path { os.join_path(repo.clone(),path) } else { repo.clone() }
	src:=os.join_path(base,'src')
	parser:=os.join_path(src.clone(),'parser.c')
	scanner:=os.join_path(src.clone(),'scanner.c')
	dependencies:=[parser.clone(),scanner.clone()]
	// Skip recompiling if the WASM object is already newer than the source files
	if file_newer_than_deps(&wasm,&dependencies,host) or { false } {
		builder.info('skipping compilation of ${*grammar_name} parser because the existing compiled grammar is up to date')
		return
	}
	builder.info('compiling ${*grammar_name} parser')
	mut args:= ['-fPIC','-shared','-Os','-Wl,--export=tree_sitter_${*grammar_name}']
	// An explicit maximum lets a browser loader make this imported memory
	// shared by changing only its flags, without altering its limits.
	args<<'-Wl,--max-memory=4294967296'
	args<<['-o',wasm.clone(),'-I',src.clone(),parser.clone()]
	if host.try_exists(&scanner) or { false } { args<<scanner.clone() }
	spec:=ProcessSpec{command:clang_path.clone(),args:args}
	output:=host.run(&spec) or { return error('running clang: ${err}') }
	if !output.success { return error('failed to compile ${*grammar_name} parser with clang: ${output.stderr}') }
}

pub fn (builder &ExtensionBuilder) checkout_repo(directory &string, url &string, revision &string) ! {
	host:=builder.host.get()
	git_dir:=os.join_path(directory.clone(),'.git')
	if host.try_exists(directory) or { false } {
		spec:=ProcessSpec{command:'git',args:['--git-dir',git_dir.clone(),'remote','get-url','origin'],env:{'GIT_CONFIG_GLOBAL':'/dev/null'}}
		output:=host.run(&spec)!
		text:=output.stdout.clone().bytestr()
		if !output.success || text.trim_space()!=*url { return error("grammar directory \"${*directory}\" already exists, but is not a git clone of '${*url}'") }
	} else {
		host.create_dir_all(directory) or { return error('creating grammar directory "${*directory}": ${err}') }
		init:=ProcessSpec{command:'git',args:['init'],cwd:directory.clone()}
		initialized:=host.run(&init)!
		if !initialized.success { return error('failed to run `git init` in directory "${*directory}"') }
		add:=ProcessSpec{command:'git',args:['--git-dir',git_dir.clone(),'remote','add','origin',url.clone()]}
		added:=host.run(&add) or { return error('executing `git remote add`: ${err}') }
		if !added.success { return error('failed to add remote ${*url} for git repository "${git_dir}"') }
	}
	fetch:=ProcessSpec{command:'git',args:['--git-dir',git_dir.clone(),'fetch','--depth','1','origin',revision.clone()]}
	fetched:=host.run(&fetch) or { return error('executing `git fetch`: ${err}') }
	checkout:=ProcessSpec{command:'git',args:['--git-dir',git_dir.clone(),'checkout',revision.clone()],cwd:directory.clone()}
	checked:=host.run(&checkout) or { return error('executing `git checkout`: ${err}') }
	if !checked.success {
		if !fetched.success { return error('failed to fetch revision ${*revision} in directory "${*directory}"') }
		return error('failed to checkout revision ${*revision} in directory "${*directory}": ${checked.stderr}')
	}
}

pub fn (builder &ExtensionBuilder) install_rust_wasm_target_if_needed() ! {
	host:=builder.host.get()
	spec:=ProcessSpec{command:'rustc',args:['--print','target-libdir','--target',rust_target]}
	output:=host.run(&spec) or { return error('running rustc: ${err}') }
	if !output.success { return error('failed to retrieve the `${rust_target}` target libdir: ${output.stderr}') }
	stdout:=output.stdout.clone().bytestr()
	if !utf8.validate_str(stdout.clone()) { return error('rustc target libdir is not valid UTF-8') }
	target:=stdout.trim_space()
	if host.try_exists(&target) or { false } { return }
	rustup:='rustup'
	_:=host.which(&rustup) or { return error('the `${rust_target}` target is not installed, and `rustup` is not available to install it. Add the target to your Rust toolchain (e.g. `targets = ["${rust_target}"]` for Nix rust-overlay/fenix toolchains) or install it via your package manager') }
	install:=ProcessSpec{command:'rustup',args:['target','add',rust_target],inherit_stdout:true,piped_stderr:true}
	installed:=host.run(&install) or { return error('running `rustup target add`: ${err}') }
	if !installed.success { return error('failed to install the `${rust_target}` target: ${installed.stderr}') }
}
fn (builder &ExtensionBuilder) info(message string) { builder.host.get().log_info(&message) }
fn (builder &ExtensionBuilder) warn(message string) { builder.host.get().log_warn(&message) }
