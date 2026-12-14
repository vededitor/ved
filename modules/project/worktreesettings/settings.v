// Zed crates/worktree/src/worktree_settings.rs.
module worktreesettings
import modules.foundation.utilpaths
pub struct WorktreeSettings {
pub:
	// Whether to prevent this project from being shared in public channels.
	prevent_sharing_in_public_channels bool
	file_scan_exclusions utilpaths.PathMatcher
	file_scan_inclusions utilpaths.PathMatcher
	// This field contains all ancestors of the file_scan_inclusions. It's used to
	// determine whether to terminate worktree scanning for a given dir.
	parent_dir_scan_inclusions utilpaths.PathMatcher
	scan_symlinks int
	file_scan_depth ?u32
	private_files utilpaths.PathMatcher
	hidden_files utilpaths.PathMatcher
	read_only_files utilpaths.PathMatcher
}
fn matches_ancestor(matcher &utilpaths.PathMatcher,path &string) bool {
	mut current:=path.clone()
	for {
		if utilpaths.matcher_is_match(matcher,&current) {return true}
		if current=='' {return false}
		if i := current.last_index('/') { current=current[..i] } else { current='' }
	}
	return false
}
pub fn (s &WorktreeSettings) is_path_private(path &string) bool {return matches_ancestor(&s.private_files,path)}
pub fn (s &WorktreeSettings) is_path_excluded(path &string) bool {return matches_ancestor(&s.file_scan_exclusions,path)}
pub fn (s &WorktreeSettings) is_path_hidden(path &string) bool {return matches_ancestor(&s.hidden_files,path)}
pub fn (s &WorktreeSettings) is_path_always_included(path &string,is_dir bool) bool {
	return if is_dir {utilpaths.matcher_is_match(&s.parent_dir_scan_inclusions,path)} else {utilpaths.matcher_is_match(&s.file_scan_inclusions,path)}
}
pub fn (s &WorktreeSettings) is_path_read_only(path &string) bool {return utilpaths.matcher_is_match(&s.read_only_files,path)}
pub fn (s &WorktreeSettings) is_std_path_read_only(path &utilpaths.Path) bool {return utilpaths.matcher_is_match_std_path(&s.read_only_files,path)}
pub struct RawSettings {
pub:
	prevent_sharing_in_public_channels bool
	exclusions []string
	inclusions []string
	private_files []string
	hidden_files []string
	read_only_files []string
	scan_symlinks int
	file_scan_depth ?u32
}
pub struct CompileResult {
pub:
	matcher utilpaths.PathMatcher
	invalid_patterns []string
	all_invalid bool
}
pub interface MatcherHost {
	compile_lenient(patterns []string,context &string) CompileResult
}
// Compiler adapter logs each invalid glob and reports its originating pattern.
fn valid_path_matchers(values []string,context &string,host &MatcherHost) utilpaths.PathMatcher {
	mut sorted:=values.clone()
	sorted.sort()
	return host.compile_lenient(sorted,context).matcher
}
pub fn from_settings(raw RawSettings,windows bool,host &MatcherHost) WorktreeSettings {
	mut depth:=?u32(none)
	if d:=raw.file_scan_depth {if d>0 {depth=d}}
	context:='file_scan_inclusions'
	mut values:=raw.inclusions.clone()
	values.sort()
	result:=host.compile_lenient(values.clone(),&context)
	mut parents:=[]string{}
	if !result.all_invalid {
		for i in 0 .. values.len {if values[i] !in result.invalid_patterns {parents << inclusion_parent_patterns(&values[i],windows)}}
	}
	exclusions:='file_scan_exclusions'
	private_key:='private_files'
	hidden_key:='hidden_files'
	read_only_key:='read_only_files'
	return WorktreeSettings{
		prevent_sharing_in_public_channels:raw.prevent_sharing_in_public_channels
		file_scan_exclusions:valid_path_matchers(raw.exclusions,&exclusions,host)
		file_scan_inclusions:result.matcher
		parent_dir_scan_inclusions:valid_path_matchers(parents,&context,host)
		private_files:valid_path_matchers(raw.private_files,&private_key,host)
		hidden_files:valid_path_matchers(raw.hidden_files,&hidden_key,host)
		read_only_files:valid_path_matchers(raw.read_only_files,&read_only_key,host)
		scan_symlinks:raw.scan_symlinks
		file_scan_depth:depth
	}
}
pub fn inclusion_parent_patterns(pattern &string,windows bool) []string {
	mut parents:=[]string{}
	mut open_braces:=0
	mut class_start:=-1
	mut escaped:=false
	for i in 0 .. pattern.len {
		c:=(*pattern)[i]
		separator:=c==47 || (windows && c==92)
		mut split_index:=i
		if class_start<0 {
			if escaped {escaped=false;if !separator {continue};split_index--}
			else if c==92 && !windows {escaped=true;continue}
		}
		if class_start>=0 {
			first:=class_start+1+if class_start+1<pattern.len && (*pattern)[class_start+1] in [u8(33),94] {1} else {0}
			if c==93 && i>first {class_start=-1}
		} else {
			match c {91 {class_start=i} 123 {open_braces++} 125 {if open_braces>0 {open_braces--}} else {}}
		}
		if separator {
			closing:='}'.repeat(open_braces)
			if class_start>=0 {parents << (*pattern)[..class_start]+'*'+closing}
			else if open_braces>0 {parents << (*pattern)[..split_index]+closing}
			else if split_index>0 {parents << (*pattern)[..split_index]}
		}
	}
	parents.sort()
	mut out:=[]string{}
	for i in 0 .. parents.len {if i==0 || parents[i]!=parents[i-1] {out << parents[i].clone()}}
	return out
}
