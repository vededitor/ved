// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed crates/util/src/paths.rs. See docs/util_paths_upstream.json.
module utilpaths

import sync
import sync.arc

$if !ownership ? {
	$compile_error('utilpaths requires V -ownership')
}

pub enum PathStyle {
	unix
	windows
}

pub enum Platform {
	linux
	macos
	freebsd
	windows
	other
	wasm
}

pub enum ShellKind {
	posix
	fish
	powershell
	cmd
	other
}

// raw stores encoded OS bytes: arbitrary Unix bytes or validated Windows WTF-8.
pub struct Path implements Owned, IClone {
pub:
	raw   string
	style PathStyle
}

pub struct PathChoice implements Owned {
pub:
	found bool
	path  Path
}

pub struct TextChoice implements Owned {
pub:
	found bool
	text  string
}

pub struct Paths implements Owned, IClone {
pub mut:
	values []Path
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut value NativeLease) drop() { release_native(mut value) }

pub fn release_native(mut value NativeLease) { value.release(value.id) }

pub fn native_lease(id u64, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{ id: id, release: release })
}

pub struct PathHooks {
pub:
	home         fn (&NativeLease, Platform) !Path             = missing_home
	current_dir  fn (&NativeLease, PathStyle) !Path            = missing_cwd
	canonicalize fn (&NativeLease, &Path) !Path                = missing_canonicalize
	simplify     fn (&NativeLease, &Path) !Path                = missing_simplify
	quote        fn (&NativeLease, ShellKind, &string) !string = missing_quote
}

fn missing_home(_ &NativeLease, _ Platform) !Path { return error('missing dirs::home_dir adapter') }

fn missing_cwd(_ &NativeLease, _ PathStyle) !Path {
	return error('missing std::env::current_dir adapter')
}

fn missing_canonicalize(_ &NativeLease, _ &Path) !Path {
	return error('missing std::fs::canonicalize adapter')
}

fn missing_simplify(_ &NativeLease, _ &Path) !Path {
	return error('missing dunce::simplified adapter')
}

fn missing_quote(_ &NativeLease, _ ShellKind, _ &string) !string {
	return error('missing ShellKind::try_quote adapter')
}

struct HomeState implements Drop {
mut:
	mutex sync.Mutex
	paths []Path
}

fn (mut state HomeState) drop() {
	state.paths.clear()
	state.mutex.destroy()
}

pub struct Context implements Owned, IClone {
pub:
	platform   Platform
	crate_test bool
	owner      arc.Arc[NativeLease]
	hooks      PathHooks
mut:
	home arc.Arc[HomeState]
}

pub fn new_context(platform Platform, crate_test bool, owner arc.Arc[NativeLease], hooks PathHooks) Context {
	return Context{ platform: platform, crate_test: crate_test, owner: owner, hooks: hooks, home: arc.new(HomeState{}) }
}

pub fn clone_context(context &Context) Context {
	return Context{ platform: context.platform, crate_test: context.crate_test, owner: context.owner.clone(), hooks: context.hooks, home: context.home.clone() }
}

pub struct PathStorage {
pub:
	path Path
}

pub struct SharedPath implements Owned, IClone {
pub:
	storage arc.Arc[PathStorage]
}

pub struct SanitizedPath implements Owned, IClone {
pub:
	shared SharedPath
}

pub struct RemotePathBuf implements Owned, IClone {
pub:
	style PathStyle
	text  string
}

pub struct NormalizeError {}

pub fn (e NormalizeError) msg() string { return normalize_error_message(&e) }

pub fn (e NormalizeError) code() int { return 0 }

pub const file_row_column_delimiter = `:`

pub struct PathWithPosition implements Owned, IClone {
pub:
	path   Path
	row    ?u32
	column ?u32
}

pub struct GlobHooks {
pub:
	compile fn (&NativeLease, &string, bool) !arc.Arc[NativeLease]   = missing_glob_compile
	combine fn (&NativeLease, &[]CompiledGlob) !arc.Arc[NativeLease] = missing_glob_combine
	matches fn (&NativeLease, &NativeLease, &Path) bool              = missing_glob_match
}

fn missing_glob_compile(_ &NativeLease, _ &string, _ bool) !arc.Arc[NativeLease] {
	return error('missing globset::GlobBuilder adapter')
}

fn missing_glob_combine(_ &NativeLease, _ &[]CompiledGlob) !arc.Arc[NativeLease] {
	return error('missing globset::GlobSetBuilder adapter')
}

fn missing_glob_match(_ &NativeLease, _ &NativeLease, _ &Path) bool {
	panic('missing globset::GlobSet::is_match adapter')
}

pub struct GlobService implements Owned, IClone {
pub:
	owner arc.Arc[NativeLease]
	hooks GlobHooks
}

pub struct CompiledGlob implements Owned, IClone {
pub:
	pattern string
	owner   arc.Arc[NativeLease]
}

pub struct GlobList implements Owned {
pub mut:
	values []CompiledGlob
}

pub struct MatcherSource implements Owned, IClone {
pub:
	pattern            string
	relative           string
	trailing_separator bool
}

pub struct PathMatcher implements Owned, IClone {
pub:
	sources    []MatcherSource
	sets       []arc.Arc[NativeLease]
	service    []GlobService
	path_style PathStyle
}

pub struct Texts implements Owned, IClone {
pub:
	values []string
}

pub enum SortOrder {
	default_order
	upper
	lower
	unicode
	extension
}

pub enum SortMode {
	directories_first
	mixed
	files_first
}

// Full Unicode casing is an external Rust standard-library contract. ASCII fast
// paths stay local; callbacks must use the same Unicode version as the source.
// The lowercase callback returns a fresh string.
pub struct UnicodeHooks {
pub:
	lowercase        fn (&string) string = missing_unicode_lower
	is_lowercase     fn (rune) bool      = missing_unicode_is_lower
	is_uppercase     fn (rune) bool      = missing_unicode_is_upper
	is_decimal_digit fn (rune) bool      = missing_unicode_digit
	is_printable     fn (rune) bool      = missing_unicode_printable
}

fn missing_unicode_lower(_ &string) string { panic('missing Unicode str::to_lowercase adapter') }

fn missing_unicode_is_lower(_ rune) bool { panic('missing Unicode char::is_lowercase adapter') }

fn missing_unicode_is_upper(_ rune) bool { panic('missing Unicode char::is_uppercase adapter') }

fn missing_unicode_digit(_ rune) bool { panic('missing regex Unicode decimal-digit adapter') }

pub struct WslPath implements Owned, IClone {
pub:
	distro string
	path   string
}

pub struct WslPathChoice implements Owned {
pub:
	found bool
	value WslPath
}

// A parsed url::Url snapshot; URL parsing and IDNA normalization stay at the
// external crate boundary. These fields preserve distinctions to_file_path uses.
pub struct ByteBuffer implements Owned {
pub mut:
	data []u8
}

fn missing_reserve(_ int) !ByteBuffer {
	return error('missing fallible Vec/String::try_reserve adapter')
}

pub struct Url implements Owned, IClone {
pub:
	text                  string
	scheme                string
	host_present          bool
	host                  string
	host_is_domain        bool
	path_segments_present bool
	segments              []string
	reserve               fn (int) !ByteBuffer = missing_reserve
}

fn missing_unicode_printable(_ rune) bool {
	panic('missing Rust Unicode Debug printable-character adapter')
}
