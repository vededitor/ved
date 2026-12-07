module licensedetection

import strconv
import sync.arc

pub enum OpenSourceLicense { apache2_0 bsd_zero bsd isc mit upl1_0 zlib }
pub fn (license OpenSourceLicense) str() string { return license.spdx_identifier() }
pub fn (license OpenSourceLicense) spdx_identifier() string {
	return match license { .apache2_0 {'apache-2.0'} .bsd_zero {'0bsd'} .bsd {'bsd'} .isc {'isc'} .mit {'mit'} .upl1_0 {'upl-1.0'} .zlib {'zlib'} }
}
pub fn (license OpenSourceLicense) patterns() []string {
	return match license {
		.apache2_0 { [$embed_file('patterns/apache-2.0-pattern').to_string(),$embed_file('patterns/apache-2.0-reference-pattern').to_string()] }
		.bsd_zero { [$embed_file('patterns/0bsd-pattern').to_string()] }
		.bsd { [$embed_file('patterns/bsd-pattern').to_string()] }
		.isc { [$embed_file('patterns/isc-pattern').to_string()] }
		.mit { [$embed_file('patterns/mit-pattern').to_string()] }
		.upl1_0 { [$embed_file('patterns/upl-1.0-pattern').to_string()] }
		.zlib { [$embed_file('patterns/zlib-pattern').to_string()] }
	}
}
pub struct CharRange { pub: start int end int }
pub struct PatternPart implements IClone {
pub mut:
	optional bool
	match_any_chars CharRange
	text string
}
pub struct ParsedPattern { pub: parts []PatternPart approximate_max_length int }
pub struct LicensePattern { pub: license OpenSourceLicense parts []PatternPart }
pub struct LicensePatterns { pub: patterns []LicensePattern approximate_max_length int }
pub fn new_patterns() LicensePatterns {
	mut patterns := []LicensePattern{}
	mut max_length := 0
	for license in [OpenSourceLicense.apache2_0,.bsd_zero,.bsd,.isc,.mit,.upl1_0,.zlib] {
		sources := license.patterns()
		for source in sources {
			parsed := parse_pattern(&source) or { panic(err) }
			if parsed.approximate_max_length > max_length { max_length = parsed.approximate_max_length }
			patterns << LicensePattern{license, parsed.parts.clone()}
		}
	}
	return LicensePatterns{patterns,max_length}
}
pub fn detect_license(text &string) ?OpenSourceLicense {
	patterns := new_patterns()
	return patterns.detect(text)
}
pub fn (patterns &LicensePatterns) detect(text &string) ?OpenSourceLicense {
	canonical := canonicalize_license_text(text)
	for pattern in patterns.patterns {
		if check_pattern(&pattern.parts,&canonical) { return pattern.license }
	}
	return none
}
fn part_is_default(part &PatternPart) bool { return !part.optional && part.match_any_chars == CharRange{} && part.text == '' }

// Directives begin a pattern part; only the number of chunks is significant
// for the optional marker, matching the Rust parser's actual acceptance.
pub fn parse_pattern(pattern_source &string) !ParsedPattern {
	mut parts := []PatternPart{}
	mut part := PatternPart{}
	mut max_length := 0
	for raw_line in pattern_source.split_into_lines() {
		line := raw_line.trim_space()
		if line.starts_with('--') {
			if !part_is_default(&part) { parts << part; part = PatternPart{} }
			chunks := line[2..].fields()
			if chunks.len < 1 || chunks.len > 2 { return error('Invalid pattern directive: '+raw_line) }
			if chunks.len == 2 { part.optional = true }
			ranges := chunks[0].split('..')
			if ranges.len != 2 { return error('Invalid pattern directive: '+raw_line) }
			first := strconv.parse_uint(ranges[0],10,64) or { return error('Invalid pattern directive: '+raw_line) }
			last := strconv.parse_uint(ranges[1],10,64) or { return error('Invalid pattern directive: '+raw_line) }
			if first > last || last > u64(max_int) { return error('Invalid pattern directive: '+raw_line) }
			part.match_any_chars = CharRange{int(first),int(last)}
			max_length += int(last)
			continue
		}
		max_length += raw_line.len + 1
		canonical := canonicalize_license_text(&raw_line)
		if canonical == '' { continue }
		if part.text != '' { part.text += ' ' }
		part.text += canonical
	}
	if !part_is_default(&part) { parts << part }
	return ParsedPattern{parts,max_length}
}
const max_int = 2147483647

// Match from the end so flexible copyright/header ranges cannot steal suffixes.
pub fn check_pattern(pattern &[]PatternPart, input &string) bool {
	mut input_ix := input.len
	mut skip := CharRange{}
	for i := pattern.len - 1; i >= 0; i-- {
		part := &(*pattern)[i]
		if part.text == '' {
			skip = CharRange{skip.start+part.match_any_chars.start,skip.end+part.match_any_chars.end}
			continue
		}
		end := n_chars_before_offset(skip.start,input_ix,input)
		start := n_chars_before_offset(skip.end-skip.start+part.text.len,end,input)
		subject := input[start..end]
		if found := subject.last_index(part.text) {
			input_ix = start + found
			skip = part.match_any_chars
		} else if !part.optional { return false }
	}
	prefix := input[..input_ix]
	return is_char_count_within_range(&prefix,skip)
}
pub fn n_chars_before_offset(char_count int, offset int, text &string) int {
	if char_count == 0 { return offset }
	mut at := offset
	mut count := 0
	for at > 0 && count < char_count {
		at--
		for at > 0 && (*text)[at] & 0xc0 == 0x80 { at-- }
		count++
	}
	return at
}
pub fn is_char_count_within_range(text &string, range CharRange) bool {
	if text.len >= range.start*4 && text.len < range.end { return true }
	if text.len < range.start || text.len >= range.end*4 { return false }
	count := text.runes().len
	return count >= range.start && count < range.end
}
pub fn canonicalize_license_text(license &string) string {
	mut out := []rune{}
	mut pending_space := false
	for ch in license.runes() {
		if ch in [` `,`\t`,`\n`,`\r`,`\v`,`\f`] {
			pending_space = out.len > 0
		} else if rust_is_alphanumeric(ch) {
			if pending_space { out << ` `; pending_space = false }
			out << if ch >= `A` && ch <= `Z` { ch + 32 } else { ch }
		}
	}
	return out.string()
}

// Exact expansion of the source's finite, case-insensitive filename regex.
pub fn license_filename(path &string) bool {
	mut name := path.to_lower()
	if name.ends_with('.txt') || name.ends_with('.md') { name = name[..name.last_index('.') or { name.len }] }
	mut families := ['apache','bsd','0bsd','isc','mit','upl','zlib']
	for separator in ['-','.', '_'] {
		families << 'apache'+separator+'2'
		families << 'apache'+separator+'2.0'
	}
	for bsd in ['bsd','0bsd'] {
		mut versions := [bsd.clone()]
		for separator in ['-','.', '_'] {
			for number in ['0','1','2','3'] { versions << bsd+separator+number }
		}
		for version in versions {
			families << version.clone()
			for separator in ['-','.', '_'] { families << version+separator+'clause' }
		}
	}
	mut bases := ['license','licence']
	for family in families {
		bases << family.clone()
		for prefix in ['license','licence'] {
			for separator in ['','-','.','_'] { bases << prefix+separator+family }
		}
	}
	for base in bases {
		if name == base { return true }
		for suffix in ['license','licence'] {
			for separator in ['','-','.','_'] {
				if name == base+separator+suffix { return true }
			}
		}
	}
	return false
}

pub struct Metadata { pub: exists bool = true is_dir bool len u64 }
pub interface Fs {
mut:
	canonicalize(path &string) !string
	metadata(path &string) !Metadata
	load(path &string) !string
}
pub fn is_path_eligible(mut fs Fs, abs_path string, patterns &LicensePatterns) ?bool {
	// Resolve symlinks so that metadata describes the content actually loaded.
	canonical := fs.canonicalize(&abs_path) or { return none }
	metadata := fs.metadata(&canonical) or { return none }
	if !metadata.exists { return none }
	if metadata.is_dir || metadata.len > u64(patterns.approximate_max_length) { return none }
	text := fs.load(&canonical) or { return none }
	return patterns.detect(&text) != none
}
pub enum WorktreeKind { local single_file remote }
pub struct Entry { pub: path string is_created bool }
pub struct Worktree { pub: kind WorktreeKind root string top_files []Entry }
pub struct Lease implements Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
pub fn (mut lease Lease) drop() { lease.release(lease.id) }
pub struct Worker {
pub:
	root string
	state arc.Atomic[bool]
	patterns LicensePatterns
pub mut:
	eligible map[string]bool
}
pub fn (mut worker Worker) process(path string, mut fs Fs) {
	was := worker.eligible.len > 0
	abs_path := worker.root.trim_right('/')+'/'+path
	if is_path_eligible(mut fs,abs_path,&worker.patterns) or { false } { worker.eligible[path.clone()] = true }
	else { worker.eligible.delete(path) }
	now := worker.eligible.len > 0
	if was != now { worker.state.store(now) }
}
pub type FileFilter = fn (&string) bool
// The runtime owns Worker and pumps matching UpdatedEntries into process.
// start_worker and subscribe_updates share one queue for this runtime instance.
// Lease drop cancels the retained task/subscription; DeletedEntry and unrelated
// worktree events are ignored, exactly as in the source.
pub interface Runtime {
mut:
	start_worker(worker Worker, initial_paths []string) Lease
	subscribe_updates(filter FileFilter) Lease
}
pub struct LicenseDetectionWatcher {
pub:
	kind WorktreeKind
	state arc.Atomic[bool]
	task Lease
	subscription Lease
}
pub fn new(worktree &Worktree, mut runtime Runtime) LicenseDetectionWatcher {
	state := arc.new_atomic(false)
	if worktree.kind != .local { return LicenseDetectionWatcher{kind:worktree.kind,state:state} }
	mut paths := []string{}
	for entry in worktree.top_files { if entry.is_created && license_filename(&entry.path) { paths << entry.path.clone() } }
	subscription := runtime.subscribe_updates(license_filename)
	worker := Worker{root:worktree.root.clone(),state:state.clone(),patterns:new_patterns()}
	task := runtime.start_worker(worker,paths)
	return LicenseDetectionWatcher{kind:.local,state:state,task:task,subscription:subscription}
}
pub fn (watcher &LicenseDetectionWatcher) is_project_open_source() bool {
	return watcher.kind == .local && watcher.state.load()
}
