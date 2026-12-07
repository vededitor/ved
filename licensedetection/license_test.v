module licensedetection
import sync.arc
fn test_patterns_and_unicode_canonicalization() {
	input := '  HELLO,  World!\nＡβ7 á ҂\u0345'
	assert canonicalize_license_text(&input)=='hello world Ａβ7 á \u0345'
	mut mit := ''
	for line in OpenSourceLicense.mit.patterns()[0].split_into_lines() {
		if !line.trim_space().starts_with('--') { mit += line+'\n' }
	}
	detected := detect_license(&mit) or { panic('license not detected') }
	assert detected == .mit
	bad := mit.replace('Permission','Permissioñ')
	assert detect_license(&bad) == none
	assert OpenSourceLicense.bsd_zero.str()=='0bsd'
}
fn test_directives_and_reverse_optional_matching() {
	text := '-- 0..2\nhello\n-- 0..2 optional:\nworld\n-- 0..2\n'
	pattern := parse_pattern(&text) or { panic(err) }
	valid := 'hello world'
	assert check_pattern(&pattern.parts,&valid)
	short := 'hello'
	assert check_pattern(&pattern.parts,&short)
	long := 'xxxhello'
	assert !check_pattern(&pattern.parts,&long)
	bad := '-- 9..2'
	if _ := parse_pattern(&bad) { assert false }
	bad2 := '-- 0..1 a b'
	if _ := parse_pattern(&bad2) { assert false }
}
fn test_utf8_byte_offsets_and_count_bounds() {
	s := 'a界β'
	assert n_chars_before_offset(0,s.len,&s)==6
	assert n_chars_before_offset(1,s.len,&s)==4
	assert n_chars_before_offset(2,s.len,&s)==1
	assert n_chars_before_offset(9,s.len,&s)==0
	assert is_char_count_within_range(&s,CharRange{3,4})
	assert !is_char_count_within_range(&s,CharRange{0,3})
}
fn test_filename_regex_boundaries() {
	for name in ['LICENSE','licence.md','Apache-2.0.txt','LICENSE_0BSD-3-Clause','mit-license','licenseapache2','LICENSE.apache.2.0.license.md'] {
		if name == 'licenseapache2' { assert !license_filename(&name) } else { assert license_filename(&name) }
	}
	for name in ['src/LICENSE','README','LICENSE-MIT.backup','gpl-license','LICENSE-4BSD','MIT.txt.md'] { assert !license_filename(&name) }
}
struct FakeFs {
mut:
	files map[string]string
	size u64
}
fn (mut fs FakeFs) canonicalize(path &string) !string { if *path !in fs.files { return error('missing') }; return path.clone() }
fn (mut fs FakeFs) metadata(path &string) !Metadata { return Metadata{len:fs.size} }
fn (mut fs FakeFs) load(path &string) !string { return fs.files[*path].clone() }
fn test_worker_updates_and_metadata_size_guard() {
	mut mit := ''
	for line in OpenSourceLicense.mit.patterns()[0].split_into_lines() { if !line.trim_space().starts_with('--') { mit += line+'\n' } }
	mut fs := FakeFs{files:{'/root/LICENSE':mit}}
	state := arc.new_atomic(false)
	mut worker := Worker{root:'/root',state:state.clone(),patterns:new_patterns()}
	assert !state.load()
	worker.process('LICENSE',mut fs)
	assert state.load()
	assert worker.eligible.len==1
	fs.files['/root/LICENSE']='not a license'
	worker.process('LICENSE',mut fs)
	assert !state.load()
	assert worker.eligible.len==0
	fs.size=~u64(0)
	assert is_path_eligible(mut fs,'/root/LICENSE',&worker.patterns)==none
}

fn test_directive_bounds_keep_usize_width() {
	text := '-- 0..4294967296\nhello'
	parsed := parse_pattern(&text) or { panic(err) }
	assert parsed.parts[0].match_any_chars.end == u64(4294967296)
	assert parsed.approximate_max_length > u64(4294967296)
}

fn test_rust_whitespace_lines_and_regex_case_semantics() {
	vertical_tab:='a\vb'
	assert canonicalize_license_text(&vertical_tab)=='ab'
	text:='\u2003--\u00a00..2\u2002optional:\u2003\nhi\rthere\n'
	parsed:=parse_pattern(&text) or {panic(err)}
	assert parsed.parts.len==1 && parsed.parts[0].optional
	assert parsed.parts[0].text=='hi there'
	assert parsed.approximate_max_length==u64(11)
	for path in ['apache-2x0','apache_2😀0','licenſe','BSD-2-CLAUSE.txt'] {
		assert license_filename(&path)
	}
	for path in ['apache-2\n0','LİCENSE','apache-2000'] {assert !license_filename(&path)}
}
