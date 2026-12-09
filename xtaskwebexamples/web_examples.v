module xtaskwebexamples

const examples_directory = 'crates/gpui/examples'
const cargo_variable = 'CARGO'
const bindgen_program = 'wasm-bindgen'
const bindgen_install_hint = 'cargo install wasm-bindgen-cli'

// Translated from tooling/xtask/src/tasks/web_examples.rs (top1000 rank 916).
// Process arguments and generated documents are owners. Host operations borrow
// paths and consume commands/documents, matching Rust Command and Write inputs.
pub struct WebExamplesArgs {
pub:
	release  bool
	port     u16 = 8080
	no_serve bool
}

pub struct Command {
pub:
	program     string
	arguments   []string
	environment map[string]string
}

pub struct DirectoryEntry {
pub:
	name         string
	valid_unicode bool = true
}

pub struct BuildReport {
pub:
	succeeded []string
	failed    []string
	served    bool
}

// These operations belong to std::env, std::fs and std::process in Rust.
// The host keeps their effects injectable; unavailable operations return errors.
pub interface Host {
mut:
	environment(name &string) ?string
	output(command Command) !int
	read_directory(path &string) ![]DirectoryEntry
	create_directory(path &string) !
	exists(path &string) bool
	write_file(path &string, contents string) !
	run(command Command) !int
	log(message string)
}

pub fn check_program(binary &string, install_hint &string, mut host Host) ! {
	status := host.output(Command{
		program: binary.clone()
		arguments: ['--version']
	}) or { return error('`${*binary}` not found. Install with: ${*install_hint}') }
	if status != 0 {
		return error('`${*binary}` not found. Install with: ${*install_hint}')
	}
}

pub fn discover_examples(mut host Host) ![]string {
	entries := host.read_directory(&examples_directory) or {
		return error('failed to read crates/gpui/examples: ${err.msg()}')
	}
	mut names := []string{}
	for entry in entries {
		if !entry.valid_unicode || !entry.name.ends_with('.rs') {
			continue
		}
		// Rust Path::file_stem does not consider a leading dot an extension.
		base := entry.name.all_after_last('/')
		if base == '.rs' {
			continue
		}
		names << base[..base.len - 3].to_owned()
	}
	if names.len == 0 {
		return error('no examples found in crates/gpui/examples')
	}
	names.sort()
	return names
}

pub fn run_web_examples(args WebExamplesArgs, mut host Host) !BuildReport {
	cargo := host.environment(&cargo_variable) or { 'cargo'.to_owned() }
	profile := if args.release { 'release' } else { 'debug' }
	out_dir := 'target/web-examples'
	check_program(&bindgen_program, &bindgen_install_hint, mut host)!
	examples := discover_examples(mut host)!
	host.log('Building ${examples.len} example(s) for wasm32-unknown-unknown (${profile})...\n')
	host.create_directory(&out_dir) or {
		return error('failed to create output directory: ${err.msg()}')
	}
	host.log('Building all examples...')
	mut cargo_arguments := ['build', '--target', 'wasm32-unknown-unknown', '-p', 'gpui', '--keep-going']
	for name in examples {
		cargo_arguments << '--example'
		cargo_arguments << name.clone()
	}
	if args.release {
		cargo_arguments << '--release'
	}
	// 🙈
	// A nonzero cargo status is intentionally tolerated: inspect each artifact.
	host.run(Command{
		program: cargo
		arguments: cargo_arguments
		environment: {'RUSTC_BOOTSTRAP': '1'}
	}) or { return error('failed to run cargo build: ${err.msg()}') }

	// Run wasm-bindgen on each .wasm that was produced.
	mut succeeded := []string{}
	mut failed := []string{}
	for name in examples {
		wasm_path := 'target/wasm32-unknown-unknown/${profile}/examples/${name}.wasm'
		if !host.exists(&wasm_path) {
			host.log('[${name}] SKIPPED (build failed)')
			failed << name.clone()
			continue
		}
		host.log('[${name}] Running wasm-bindgen...')
		example_dir := '${out_dir}/${name}'
		host.create_directory(&example_dir) or {
			return error('failed to create ${example_dir}: ${err.msg()}')
		}
		// 🙈
		status := host.run(Command{
			program: 'wasm-bindgen'
			arguments: [wasm_path, '--target', 'web', '--no-typescript', '--out-dir',
				example_dir.clone(), '--out-name', name.clone()]
			environment: {'RUSTC_BOOTSTRAP': '1'}
		}) or { return error('failed to run wasm-bindgen: ${err.msg()}') }
		if status != 0 {
			host.log('[${name}] SKIPPED (wasm-bindgen failed)')
			failed << name.clone()
			continue
		}
		// Write per-example index.html.
		html_path := '${example_dir}/index.html'
		host.write_file(&html_path, make_example_html(&name)) or {
			return error('failed to write ${html_path}: ${err.msg()}')
		}
		host.log('[${name}] OK')
		succeeded << name.clone()
	}
	if succeeded.len == 0 {
		return error('all ${examples.len} examples failed to build')
	}
	index_path := '${out_dir}/index.html'
	host.write_file(&index_path, make_gallery_html(&succeeded)) or {
		return error('failed to write index.html: ${err.msg()}')
	}
	if args.no_serve {
		return BuildReport{succeeded: succeeded, failed: failed}
	}
	// Serve with COEP/COOP headers required for WebGPU / SharedArrayBuffer.
	host.log('Serving on http://127.0.0.1:${args.port}...')
	server_script := make_server_script(&out_dir, args.port)
	status := host.run(Command{
		program: 'python3'
		arguments: ['-c', server_script]
	}) or { return error('failed to run python3 http server (is python3 installed?): ${err.msg()}') }
	if status != 0 {
		return error('python3 http server exited with: ${status}')
	}
	return BuildReport{succeeded: succeeded, failed: failed, served: true}
}

fn make_server_script(out_dir &string, port u16) string {
	return '\nimport http.server\nclass Handler(http.server.SimpleHTTPRequestHandler):\n    def __init__(self, *args, **kwargs):\n        super().__init__(*args, directory="${*out_dir}", **kwargs)\n    def end_headers(self):\n        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")\n        self.send_header("Cross-Origin-Opener-Policy", "same-origin")\n        super().end_headers()\nhttp.server.HTTPServer(("127.0.0.1", ${port}), Handler).serve_forever()\n'
}

pub fn (report BuildReport) into_succeeded() []string {
	return report.succeeded
}
