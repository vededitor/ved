module licensedetection

import os
import strconv
import sync.arc
import encoding.utf8

pub enum OpenSourceLicense { apache2_0 bsd_zero bsd isc mit upl1_0 zlib }
pub fn (license OpenSourceLicense) str() string { return license.spdx_identifier() }
// SPDX identifiers, except that BSD variants are not distinguished.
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
pub struct CharRange { pub: start u64 end u64 }
pub struct PatternPart implements IClone {
pub mut:
	// Matching text is optional. Its character skip applies only when text matches.
	optional bool
	// The range of character counts that may be skipped before matching text.
	match_any_chars CharRange
	// The text to match; an empty string is permitted.
	text string
}
pub struct ParsedPattern { pub: parts []PatternPart approximate_max_length u64 }
pub struct LicensePattern { pub: license OpenSourceLicense parts []PatternPart }
pub struct LicensePatterns { pub: patterns []LicensePattern approximate_max_length u64 }
pub fn new_patterns() LicensePatterns {
	// TODO: Consider build-time serialization, like databake, to avoid runtime parsing.
	mut patterns := []LicensePattern{}
	mut max_length := u64(0)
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

// A "-- 1..10" directive begins a pattern part with a character skip range;
// adding an optional marker permits the part's text to be absent. A line
// beginning with "--" must satisfy the directive grammar. Other lines form
// the canonicalized text, joining whitespace and retaining alphanumeric text.
// Only the number of chunks is significant for the optional marker, matching
// the Rust parser's actual acceptance.
pub fn parse_pattern(pattern_source &string) !ParsedPattern {
	mut parts := []PatternPart{}
	mut part := PatternPart{}
	mut max_length := u64(0)
	for raw_line in rust_lines(pattern_source) {
		line := trim_unicode_whitespace(&raw_line)
		if line.starts_with('--') {
			if !part_is_default(&part) { parts << part; part = PatternPart{} }
			directive := line[2..]
			chunks := split_unicode_whitespace(&directive)
			if chunks.len < 1 || chunks.len > 2 { return error('Invalid pattern directive: '+raw_line) }
			if chunks.len == 2 { part.optional = true }
			ranges := chunks[0].split('..')
			if ranges.len != 2 { return error('Invalid pattern directive: '+raw_line) }
			first := strconv.parse_uint(ranges[0],10,64) or { return error('Invalid pattern directive: '+raw_line) }
			last := strconv.parse_uint(ranges[1],10,64) or { return error('Invalid pattern directive: '+raw_line) }
			if first > last { return error('Invalid pattern directive: '+raw_line) }
			part.match_any_chars = CharRange{first,last}
			max_length += last
			continue
		}
		max_length += u64(raw_line.len) + 1
		canonical := canonicalize_license_text(&raw_line)
		if canonical == '' { continue }
		if part.text != '' { part.text += ' ' }
		part.text += canonical
	}
	if !part_is_default(&part) { parts << part }
	return ParsedPattern{parts,max_length}
}

// Input must already be canonicalized. Visit pattern parts in reverse order
// and match against the end of an input prefix, so flexible copyright/header
// ranges cannot steal suffixes.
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
		start := n_chars_before_offset(skip.end-skip.start+u64(part.text.len),end,input)
		subject := input[start..end]
		if found := subject.last_index(part.text) {
			input_ix = start + found
			skip = part.match_any_chars
		} else if !part.optional { return false }
	}
	prefix := input[..input_ix]
	return is_char_count_within_range(&prefix,skip)
}
pub fn n_chars_before_offset(char_count u64, offset int, text &string) int {
	if char_count == 0 { return offset }
	mut at := offset
	mut count := u64(0)
	for at > 0 && count < char_count {
		at--
		for at > 0 && (*text)[at] & 0xc0 == 0x80 { at-- }
		count++
	}
	return at
}
pub fn is_char_count_within_range(text &string, range CharRange) bool {
	if u64(text.len) >= range.start*4 && u64(text.len) < range.end { return true }
	if u64(text.len) < range.start || u64(text.len) >= range.end*4 { return false }
	count := u64(text.runes().len)
	return count >= range.start && count < range.end
}
// Remove non-alphanumeric characters, lowercase ASCII, and collapse ASCII
// whitespace. Preserve Unicode alphanumeric characters intentionally: they
// must cause a mismatch outside portions that permit arbitrary license text.
pub fn canonicalize_license_text(license &string) string {
	mut out := []rune{}
	mut pending_space := false
	for ch in license.runes() {
		if ch in [` `,`\t`,`\n`,`\r`,`\f`] {
			pending_space = out.len > 0
		} else if rust_is_alphanumeric(ch) {
			if pending_space { out << ` `; pending_space = false }
			out << if ch >= `A` && ch <= `Z` { ch + 32 } else { ch }
		}
	}
	return out.string()
}

// Match common license locations in US and UK spelling. Expand the source's
// case-insensitive filename grammar, preserving its unescaped dot in "2.0".
pub fn license_filename(path &string) bool {
	mut folded := []rune{}
	for ch in path.runes() {
		// Unicode simple case folding adds long-s to the ASCII letters present
		// in this regex; full Unicode lowercasing would accept extra characters.
		folded << if ch>=`A` && ch<=`Z` {ch+32} else if ch==rune(0x17f) {`s`} else {ch}
	}
	mut name := folded.string()
	if name.ends_with('.txt') || name.ends_with('.md') { name = name[..name.last_index('.') or { name.len }] }
	mut families := ['apache','bsd','0bsd','isc','mit','upl','zlib']
	for separator in ['-','.', '_'] {
		families << 'apache'+separator+'2'
		// Rust regex '.' matches one Unicode scalar other than a newline.
		for ch in name.runes() {if ch!=`\n` {families << 'apache'+separator+'2'+ch.str()+'0'}}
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

// Rust str::lines separates LF/CRLF and preserves a standalone CR.
fn rust_lines(text &string) []string {
	mut result:=[]string{}
	mut start:=0
	for i,ch in text.bytes() {
		if ch==`\n` {
			end:=if i>start && (*text)[i-1]==`\r` {i-1}else{i}
			result<<text[start..end]
			start=i+1
		}
	}
	if start<text.len {result<<text[start..]}
	return result
}
fn trim_unicode_whitespace(text &string) string {
	mut start:=0;mut end:=0;mut offset:=0;mut found:=false
	for ch in text.runes() {
		width:=ch.length_in_bytes()
		if !utf8.is_space(ch) {if !found {start=offset;found=true};end=offset+width}
		offset+=width
	}
	return if found {text[start..end]}else{''.to_owned()}
}
fn split_unicode_whitespace(text &string) []string {
	mut result:=[]string{};mut start:=-1;mut offset:=0
	for ch in text.runes() {
		if utf8.is_space(ch) {if start>=0 {result<<text[start..offset];start=-1}}
		else if start<0 {start=offset}
		offset+=ch.length_in_bytes()
	}
	if start>=0 {result<<text[start..]}
	return result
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
	abs_path := os.join_path(worker.root,path)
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
// Answer false until a matching open-source license has been found.
pub fn (watcher &LicenseDetectionWatcher) is_project_open_source() bool {
	return watcher.kind == .local && watcher.state.load()
}
