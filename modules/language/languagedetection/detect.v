// Zed crates/language_detection/src/language_detection.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module languagedetection

pub const sample_block_size = 4096
pub const min_language_detection_confidence = f32(0.2)
pub const min_language_detection_confidence_gap = f32(0.2)
pub const min_language_switch_confidence_gap = f32(0.5)

pub fn language_registry_key(language &string) ?string {
	return match *language {
		'Asm' { 'Assembly' }
		'C' { 'C' }
		'Clojure' { 'Clojure' }
		'CMake' { 'CMake' }
		'Cobol' { 'COBOL' }
		'Cpp' { 'C++' }
		'Cs' { 'CSharp' }
		'Css' { 'CSS' }
		'Dart' { 'Dart' }
		'Dockerfile' { 'Dockerfile' }
		'Elixir' { 'Elixir' }
		'Erlang' { 'Erlang' }
		'Gemfile', 'Gemspec', 'Ruby' { 'Ruby' }
		'Go' { 'Go' }
		'Gradle', 'Groovy' { 'Groovy' }
		'Haskell' { 'Haskell' }
		'Html' { 'HTML' }
		'Ini' { 'ini' }
		'Java' { 'Java' }
		'JavaScript' { 'JavaScript' }
		'Json' { 'JSON' }
		'Julia' { 'Julia' }
		'Kotlin' { 'Kotlin' }
		'Lua' { 'Lua' }
		'Markdown' { 'Markdown' }
		'ObjectiveC' { 'Objective-C' }
		'Ocaml' { 'OCaml' }
		'Perl' { 'Perl' }
		'Php' { 'PHP' }
		'Powershell' { 'PowerShell' }
		'Python' { 'Python' }
		'R' { 'R' }
		'Rust' { 'Rust' }
		'Scala' { 'Scala' }
		'Shell' { 'Shell Script' }
		'Sql' { 'SQL' }
		'Swift' { 'Swift' }
		'Toml' { 'TOML' }
		'TypeScript' { 'TypeScript' }
		'Verilog' { 'SystemVerilog' }
		'Xml' { 'XML' }
		'Yaml' { 'YAML' }
		else { none }
	}
}

pub struct Candidate {
pub:
	score f32
	language string
}
pub struct Language {
pub:
	id u64
	name string
}
// Missing detector/registry/scheduler integrations. The host owns loaded
// languages; this snapshot contains an owned name and stable ID.
pub interface DetectionHost {
	detect(source []u8) []Candidate
	available_language_for_name(name &string) ?Language
	load_language(id u64) ?Language
}
pub struct BufferSnapshot {
pub:
	bytes []u8
	current_language_name ?string
}

pub fn extract_sample(buffer &BufferSnapshot) []u8 {
	n := buffer.bytes.len
	if n <= sample_block_size * 2 { return buffer.bytes.clone() }
	mut source := buffer.bytes[..sample_block_size].clone()
	source << buffer.bytes[n - sample_block_size..]
	return source
}

// Run on the host's background executor; inputs are owned by the job.
pub fn detect_language(buffer BufferSnapshot, host &DetectionHost) ?Language {
	source := extract_sample(&buffer)
	detection := host.detect(source)
	mut pending_start := 0
	mut confirmed_end := 0
	// As in VS Code, retain only high-confidence candidate groups followed by a clear confidence gap.
	for i, candidate in detection {
		if i > pending_start && detection[i - 1].score - candidate.score >= min_language_detection_confidence_gap {
			confirmed_end = i
			pending_start = i
		}
		if candidate.score < min_language_detection_confidence { break }
	}
	for i in 0 .. confirmed_end {
		key := language_registry_key(&detection[i].language) or { continue }
		language := host.available_language_for_name(&key) or { continue }
		if current := buffer.current_language_name {
			if current == language.name { return none }
			// Prefer the current language unless another candidate has a clear confidence advantage.
			for j in 0 .. detection.len {
				other := language_registry_key(&detection[j].language) or { continue }
				if other == current {
					if detection[i].score <= detection[j].score + min_language_switch_confidence_gap { return none }
					break
				}
			}
		}
		return host.load_language(language.id)
	}
	return none
}
