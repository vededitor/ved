// Windows prefix parsing adapted from the Rust standard library
// (rust-lang/rust's library/std/src/sys/path/windows_prefix.rs, revision 315ecf4a9).
// The code is a near-verbatim copy of upstream; the only notable changes are
// PathStyle-related: the separator helpers delegate to PathStyle::Windows.
// Zed crates/path/src/windows_prefix.rs.
module windowsprefix

pub enum Kind { disk unc verbatim verbatim_disk verbatim_unc device_ns }
pub struct Prefix { pub: kind Kind drive u8 server string share string name string }
// V strings retain the original encoded bytes. Components are independent
// owned copies; only ASCII separator bytes are inspected or modified.
fn get_prefix(path &string) string {
	n:=if path.len<8 {path.len} else {8}
	// SAFETY: Only ASCII characters are modified.
	return (*path)[..n].replace('/','\\')
}
fn is_verbatim_sep(b u8) bool {return b==92}
fn is_sep_byte(b u8) bool {return b==92 || b==47}
// Parses a drive prefix, e.g. "C:" and "C:\whatever"
fn parse_drive(path &string) ?u8 {
	// In most DOS systems, it is not possible to have more than 26 drive letters.
	// See https://en.wikipedia.org/wiki/Drive_letter_assignment#Common_assignments.
	if path.len<2 || (*path)[1]!=58 {return none}
	b:=(*path)[0]
	if b>=65 && b<=90 {return b}
	if b>=97 && b<=122 {return b-32}
	return none
}
// Parses a drive prefix exactly, e.g. "C:"
fn parse_drive_exact(path &string) ?u8 {
	// only parse two bytes: the drive letter and the drive separator
	if path.len>2 && !is_verbatim_sep((*path)[2]) {return none}
	return parse_drive(path)
}
pub struct Component {pub: name string rest string}
// Parse the next path component.
//
// Returns the next component and the rest of the path excluding the component and separator.
// Does not recognize / as a separator character on Windows if verbatim is true.
pub fn parse_next_component(path &string,verbatim bool) Component {
	for i in 0 .. path.len {
		b:=(*path)[i]
		if (verbatim && is_verbatim_sep(b)) || (!verbatim && is_sep_byte(b)) {
			// Panic safe: the max separator_end is bytes.len().
			// SAFETY: path is a valid WTF-8 encoded slice; ASCII separators
			// are single bytes and thus on code point boundaries.
			return Component{name:(*path)[..i],rest:(*path)[i+1..]}
		}
	}
	return Component{name:path.clone()}
}
pub fn parse_prefix(path &string,cygwin bool) ?Prefix {
	normalized:=get_prefix(path)
	if normalized.starts_with('\\\\') {
		// It's a POSIX path.
		if cygwin && !path.contains('\\') {return none}
		// The meaning of verbatim paths can change when they use a different separator.
		// Cygwin allows / in verbatim paths.
		if normalized.starts_with('\\\\?\\') && (cygwin || !(*path)[..4].contains('/')) {
			// \\?\UNC\server\share
			if normalized.starts_with('\\\\?\\UNC\\') {
				rest:=(*path)[8..]
				server:=parse_next_component(&rest,true)
				share:=parse_next_component(&server.rest,true)
				return Prefix{kind:.verbatim_unc,server:server.name,share:share.name}
			}
			rest:=(*path)[4..]
			// in verbatim paths only recognize an exact drive prefix
			if drive:=parse_drive_exact(&rest) {return Prefix{kind:.verbatim_disk,drive:drive}}
			// \\?\prefix
			component:=parse_next_component(&rest,true)
			return Prefix{kind:.verbatim,name:component.name}
		}
		if normalized.starts_with('\\\\.\\') {
			// \\.\COM42
			rest:=(*path)[4..]
			component:=parse_next_component(&rest,false)
			return Prefix{kind:.device_ns,name:component.name}
		}
		rest:=(*path)[2..]
		server:=parse_next_component(&rest,false)
		share:=parse_next_component(&server.rest,false)
		if server.name!='' && share.name!='' {
			// \\server\share
			return Prefix{kind:.unc,server:server.name,share:share.name}
		}
		// no valid prefix beginning with "\\" recognized
		return none
	}
	// If it has a drive like C: then it's a disk.
	// Otherwise there is no prefix.
	drive:=parse_drive(path) or {return none}
	return Prefix{kind:.disk,drive:drive}
}
