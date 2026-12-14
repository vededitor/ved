module extensionbuilder

fn known_exists(path &string) !bool { return *path !in ['/missing','/cache/wasi-sdk/bin/clang'] }
fn known_metadata(path &string) !FileMetadata {
	return FileMetadata{is_file:true,modified_ns:match *path { '/target' {10} '/newer' {11} else {9} }}
}
fn version_reader(path &string) !string {
	if path.starts_with('/empty/') { return '' }
	if path.starts_with('/missing/') { return IoError{kind:.not_found,message:'missing'} }
	return '34.0\r\nwasi-libc: abc\r\n'
}
fn test_file_freshness_and_version_line_semantics() {
	host:=Host{try_exists:known_exists,metadata:known_metadata,read_text:version_reader}
	target:='/target';missing:='/missing';older:= ['/older','/missing'];newer:= ['/older','/newer']
	assert file_newer_than_deps(&target,&older,&host) or { panic(err) }
	assert !(file_newer_than_deps(&target,&newer,&host) or { panic(err) })
	assert !(file_newer_than_deps(&missing,&older,&host) or { panic(err) })
	for root in ['/empty','/missing'] { assert installed_wasi_sdk_version(&root,&host)==none }
	root:='/sdk'
	assert installed_wasi_sdk_version(&root,&host) or { '' }=='34.0'
}
fn test_platform_mapping_and_clang_suffixes() {
	for os_name in ['macos','linux','freebsd','windows'] {
		for architecture in ['x86_64','aarch64'] {
			value:=wasi_sdk_platform(&os_name,&architecture) or { panic('supported') }
			assert value.starts_with(if architecture=='aarch64' { 'arm64-' } else { 'x86_64-' })
			assert value.ends_with(if os_name=='freebsd' { 'linux' } else { os_name })
		}
	}
	os_name:='linux';architecture:='riscv64'
	assert wasi_sdk_platform(&os_name,&architecture)==none
	root:='/sdk';suffix:='.exe'
	assert wasi_sdk_clang_path(&root,&suffix)=='/sdk/bin/clang.exe'
	options:=dev()
	assert !options.release && !options.max_concurrency.unbounded && options.max_concurrency.limit==3
	bounded_concurrency(0) or { assert err.msg().contains('nonzero');return }
	assert false
}
fn test_nested_wasm_reencoding_and_custom_allowlist() {
	input:=[u8(7),8,9,10]
	payloads:=[WasmPayload{kind:.version_component},WasmPayload{kind:.module_section},WasmPayload{kind:.version_module},WasmPayload{kind:.custom_section,custom_name:'producers',has_section:true,section_id:0,start:0,end:1},WasmPayload{kind:.custom_section,custom_name:'zed:api-version',has_section:true,section_id:0,start:1,end:3},WasmPayload{kind:.end},WasmPayload{kind:.other,has_section:true,section_id:2,start:3,end:4},WasmPayload{kind:.end}]
	output:=strip_payloads(&input,&payloads) or { panic(err) }
	assert output==[u8(0),97,115,109,13,0,1,0,1,12,0,97,115,109,1,0,0,0,0,2,8,9,2,1,10]
	for name in ['name','component-type:zed','dylink.0','zed:api-version'] { assert keep_custom_section(&name) }
	for name in ['producers','component-type','debug_info'] { assert !keep_custom_section(&name) }
}
fn cache_metadata(path &string) !FileMetadata {
	if path.contains('/bin/clang') { return FileMetadata{is_file:true} }
	return IoError{kind:.not_found,message:'missing'}
}
fn old_version(_ &string) !string { return '33.0\n' }
fn unavailable_create(_ &string) ! { return error('offline') }
fn test_explicit_sdk_and_cached_fallback() {
	explicit:=new_builder(shared_host(Host{wasi_sdk_path:'/custom',metadata:cache_metadata}),'cache')
	assert explicit.install_wasi_sdk_if_needed() or { panic(err) }=='/custom/bin/clang'
	cached:=new_builder(shared_host(Host{os_name:'linux',architecture:'x86_64',metadata:cache_metadata,read_text:old_version,create_dir_all:unavailable_create}),'/cache')
	assert cached.install_wasi_sdk_if_needed() or { panic(err) }=='/cache/wasi-sdk/bin/clang'
}
fn git_process(spec &ProcessSpec) !ProcessOutput {
	if spec.args.len>=4 && spec.args[2]=='remote' { assert spec.env['GIT_CONFIG_GLOBAL']=='/dev/null';return ProcessOutput{success:true,stdout:'https://example.test/grammar\n'.bytes()} }
	if spec.args.len>=3 && spec.args[2]=='fetch' { return ProcessOutput{success:false} }
	if spec.args.len>=3 && spec.args[2]=='checkout' { return ProcessOutput{success:true} }
	return error('unexpected git operation')
}
fn test_existing_repo_fetch_failure_is_tolerated_after_successful_checkout() {
	builder:=new_builder(shared_host(Host{try_exists:known_exists,run:git_process}),'/cache')
	directory:='/repo';url:='https://example.test/grammar';revision:='commit'
	builder.checkout_repo(&directory,&url,&revision) or { panic(err) }
}
fn build_defaults(_ &string, mut _ Manifest) ! {}
fn build_create(_ &string) ! {}
fn build_exists(_ &string) !bool { return true }
fn build_read_text(_ &string) !string { return '[package]\nname="my-extension"' }
fn build_package(_ &string) !string { return 'my-extension' }
fn build_bytes(path &string) ![]u8 { assert path.ends_with('target/wasm32-wasip2/release/my_extension.wasm');return [u8(0),97,115,109,1,0,0,0] }
fn build_payloads(_ &[]u8) ![]WasmPayload { return [WasmPayload{kind:.version_module},WasmPayload{kind:.end}] }
fn build_version(id &string, bytes &[]u8) !string { assert *id=='extension';assert bytes.len==8;return '0.9.0' }
fn build_write(path &string, bytes &[]u8) ! { assert *path=='/extension/extension.wasm';assert bytes.len==8 }
fn build_process(spec &ProcessSpec) !ProcessOutput {
	if spec.command=='rustc' { return ProcessOutput{success:true,stdout:'/target-libdir\n'.bytes()} }
	assert spec.command=='cargo' && spec.args==['build','--target','wasm32-wasip2','--release','--target-dir','/extension/target']
	assert spec.env['RUSTC_WRAPPER']==''
	return ProcessOutput{success:true}
}
fn build_plan(plan CompilationPlan) ![]CompilationResult {
	assert plan.job_count()==1 && plan.options.max_concurrency.limit==3
	return [plan.run_job(0,none)!]
}
fn test_full_rust_build_plan_and_version_transfer() {
	builder:=new_builder(shared_host(Host{populate_defaults:build_defaults,create_dir_all:build_create,run_plan:build_plan,run:build_process,try_exists:build_exists,read_text:build_read_text,parse_cargo_package:build_package,read_bytes:build_bytes,parse_wasm:build_payloads,parse_wasm_version:build_version,write_bytes:build_write}),'/cache')
	mut manifest:=Manifest{id:'extension',library_kind:.rust}
	path:='/extension'
	builder.compile_extension(&path,mut manifest,CompileExtensionOptions{release:true,max_concurrency:CompilationConcurrency{limit:3}}) or { panic(err) }
	assert manifest.version or { '' }=='0.9.0'
	assert builder.host.strong_count()==1
}
