// SPDX-License-Identifier: Apache-2.0
// Port of crates/zlog/src/filter.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module zlogfilter

import math
import sync
import sync.arc

pub const scope_depth_max = 4
pub const level_enabled_max_default = LevelFilter.info

pub enum LevelFilter as u8 {
	off
	error
	warn
	info
	debug
	trace
}

pub enum EnabledStatus {
	enabled
	disabled
	not_configured
}

// These owned fields are the missing env_config::EnvFilter boundary. The
// parallel arrays deliberately keep Rust's zip behavior for unequal lengths.
pub struct EnvFilter implements IClone {
pub:
	level_global     ?LevelFilter
	directive_names  []string
	directive_levels []LevelFilter
}

pub struct Directive implements IClone {
pub:
	scope string
	level LevelFilter
}

pub struct ScopeMapEntry implements IClone {
pub:
	scope string
pub mut:
	enabled           ?LevelFilter
	descendants_start int
	descendants_end   int
}

pub struct ScopeMap implements IClone {
pub mut:
	entries    []ScopeMapEntry
	modules    []Directive
	root_count int
}

struct ScopeItem implements IClone {
	scope [4]string
mut:
	level LevelFilter
}

struct ProcessQueueEntry {
	parent_index int
	depth        int
	start        int
	end          int
}

// The Rust process-wide statics live in this explicitly retained context.
// Clones share one state, one once-only environment and one RwLock.
pub struct Filter implements IClone {
	state arc.Arc[FilterState]
}

@[heap]
struct FilterState implements Owned {
mut:
	lock            arc.Arc[FilterRwLock]
	env             EnvFilter
	env_initialized bool
	scope_map       ScopeMap
	// The maximum log level of verbosity that is enabled by default.
	// More verbose messages need an explicit scope/module configuration.
	level_static arc.Atomic[u8]
	// A cache of the true maximum log level that _could_ be printed.
	// It is always at least the default level, and permits the fast path.
	level_config arc.Atomic[u8]
}

// Only the native resource has a custom destructor. FilterState retains the
// generated recursive destructor for its environment, map and atomic owners.
// A separate lock lease also lets ownership tests observe its final release.
struct FilterRwLock implements Owned, Drop {
mut:
	raw sync.RwMutex
}

fn (mut guard FilterRwLock) drop() {
	guard.raw.destroy()
}

fn (guard &FilterRwLock) lock() {
	mut resource := unsafe { &FilterRwLock(guard) }
	resource.raw.lock()
}

fn (guard &FilterRwLock) unlock() {
	mut resource := unsafe { &FilterRwLock(guard) }
	resource.raw.unlock()
}

fn (guard &FilterRwLock) rlock() {
	mut resource := unsafe { &FilterRwLock(guard) }
	resource.raw.rlock()
}

fn (guard &FilterRwLock) runlock() {
	mut resource := unsafe { &FilterRwLock(guard) }
	resource.raw.runlock()
}

pub fn new_filter() Filter {
	return Filter{
		state: arc.new(FilterState{
			lock:         arc.new(FilterRwLock{})
			scope_map:    empty()
			level_static: arc.new_atomic(u8(level_enabled_max_default))
			level_config: arc.new_atomic(u8(level_enabled_max_default))
		})
	}
}

pub fn (filter &Filter) clone() Filter {
	return Filter{ state: filter.state.clone() }
}

pub fn (filter &Filter) init_env_filter(env EnvFilter) {
	// Rust's RwLock/OnceLock allow interior mutation through a shared owner.
	// All mutable data accesses occur under the native lock and the Arc borrow
	// keeps the state alive. The lock wrapper synchronizes its own native state.
	mut state := unsafe { &FilterState(filter.state.get()) }
	state.lock.get().lock()
	defer { state.lock.get().unlock() }
	if level := env.level_global {
		state.level_static.store(u8(level))
	}
	if state.env_initialized {
		panic('Environment filter cannot be initialized twice')
	}
	state.env = env
	state.env_initialized = true
}

pub fn (filter &Filter) is_possibly_enabled_level(level LevelFilter) bool {
	return u8(level) <= filter.state.get().level_config.load()
}

pub fn (filter &Filter) is_scope_enabled(scope &[4]string, module_path ?string, level LevelFilter) bool {
	// TODO: is_always_allowed_level that checks against LEVEL_ENABLED_MIN_CONFIG
	if !filter.is_possibly_enabled_level(level) {
		// [FAST PATH]
		// if the message is above the maximum enabled log level
		// (where error < warn < info etc) then disable without checking
		// scope map
		return false
	}
	mut state := unsafe { &FilterState(filter.state.get()) }
	is_enabled_by_default := u8(level) <= state.level_static.load()
	state.lock.get().rlock()
	defer { state.lock.get().runlock() }
	if state.scope_map.is_empty() {
		// if no scopes are enabled, return false because it's not <= LEVEL_ENABLED_MAX_STATIC
		return is_enabled_by_default
	}
	return match state.scope_map.is_enabled(scope, module_path, level) {
		.not_configured { is_enabled_by_default }
		.enabled { true }
		.disabled { false }
	}
}

pub fn (filter &Filter) refresh_from_settings(settings &map[string]string) {
	mut state := unsafe { &FilterState(filter.state.get()) }
	state.lock.get().lock()
	defer { state.lock.get().unlock() }
	defaults := default_filters()
	mut new_map := scope_map_from_state(state, settings, &defaults)
	mut max_level := state.level_static.load()
	for entry in new_map.entries {
		if level := entry.enabled { max_level = u8(math.max(int(max_level), int(level))) }
	}
	for entry in new_map.modules { max_level = u8(math.max(int(max_level), int(entry.level))) }
	state.level_config.store(max_level)
	state.scope_map = new_map
	// The missing zlog trace sink receives this notification in the native host.
}

// Store OnceLock's initialization bit separately so the installed environment
// can be borrowed in place, without moving an option or promoting its header.
fn scope_map_from_state(state &FilterState, settings &map[string]string, defaults &[]Directive) ScopeMap {
	if state.env_initialized {
		return new_from_settings_and_env(settings, &state.env, defaults)
	}
	return new_from_settings_and_env(settings, none, defaults)
}

pub fn default_filters() []Directive {
	mut filters := []Directive{}
	$if linux || freebsd {
		filters << Directive{'zbus', .warn}
	}
	$if linux || freebsd || windows {
		filters << Directive{'naga::back::spv::writer', .warn}
	}
	// usvg and its CSS parser print a lot of warnings on rendering an SVG with
	// partial errors, which can happen a lot with the SVG preview.
	filters << Directive{'usvg::parser', .error}
	filters << Directive{'simplecss::selector', .error}
	filters << Directive{'pet', .warn}
	return filters
}

pub fn level_filter_from_str(text &string) ?LevelFilter {
	match text.to_lower() {
		'', 'trace' { return .trace }
		'debug' { return .debug }
		'info' { return .info }
		'warn' { return .warn }
		'error' { return .error }
		'off' { return .off }
		'disable', 'no', 'none', 'disabled' {
			eprintln('Invalid log level "${text}", to disable logging set to "off". Defaulting to "off".')
			return .off
		}
		else {
			eprintln('Invalid log level "${text}", ignoring')
			return none
		}
	}
}

pub fn scope_alloc_from_scope_str(text &string) ?[4]string {
	mut scope := [4]string{}
	parts := text.split('.')
	mut index := 0
	mut cursor := 0
	for index < scope_depth_max && cursor < parts.len {
		part := parts[cursor].clone()
		cursor++
		if part.len == 0 { continue }
		scope[index] = part
		index++
	}
	if index == 0 { return none }
	// Match split().next() exactly: even a trailing empty fifth component is
	// invalid when all four slots have already been filled.
	if cursor < parts.len {
		eprintln("Invalid scope key, too many nested scopes: '${text}'. Max depth is ${scope_depth_max}")
		return none
	}
	return scope
}

fn append_directive(mut items []ScopeItem, mut modules []Directive, scope_text &string, level LevelFilter) {
	if scope_text.contains('::') {
		for i in 0 .. modules.len {
			if modules[i].scope == *scope_text {
				modules[i] = Directive{scope_text.clone(), level}
				return
			}
		}
		modules << Directive{scope_text.clone(), level}
		return
	}
	scope := scope_alloc_from_scope_str(scope_text) or { return }
	for i in 0 .. items.len {
		if items[i].scope == scope {
			items[i].level = level
			return
		}
	}
	items << ScopeItem{scope, level}
}

fn compare_items(a &ScopeItem, b &ScopeItem) int {
	for depth in 0 .. scope_depth_max {
		if a.scope[depth] < b.scope[depth] { return -1 }
		if a.scope[depth] > b.scope[depth] { return 1 }
	}
	return 0
}

pub fn new_from_settings_and_env(settings &map[string]string, env ?&EnvFilter, defaults &[]Directive) ScopeMap {
	mut items := []ScopeItem{}
	mut modules := []Directive{}
	for directive in defaults {
		append_directive(mut items, mut modules, &directive.scope, directive.level)
	}
	if config := env {
		for i in 0 .. math.min(config.directive_names.len, config.directive_levels.len) {
			append_directive(mut items, mut modules, &config.directive_names[i], config.directive_levels[i])
		}
	}
	for key, value in settings {
		level := level_filter_from_str(value) or { continue }
		append_directive(mut items, mut modules, &key, level)
	}
	items.sort_with_compare(compare_items)
	modules.sort(a.scope < b.scope)
	mut result := ScopeMap{ modules: modules }
	mut queue := [ProcessQueueEntry{-1, 0, 0, items.len}]
	mut queue_cursor := 0
	for queue_cursor < queue.len {
		work := queue[queue_cursor]
		queue_cursor++
		mut cursor := work.start
		start := result.entries.len
		for cursor < work.end {
			first := cursor
			cursor++
			scope_name := items[first].scope[work.depth].clone()
			for cursor < work.end && items[cursor].scope[work.depth] == scope_name { cursor++ }
			if scope_name.len == 0 {
				assert first + 1 == cursor
				assert work.depth != 0 && work.parent_index != -1
				assert result.entries[work.parent_index].enabled == none
				result.entries[work.parent_index].enabled = items[first].level
				continue
			}
			mut enabled := ?LevelFilter(none)
			if work.depth + 1 == scope_depth_max {
				assert first + 1 == cursor
				enabled = items[first].level
			} else {
				queue << ProcessQueueEntry{result.entries.len, work.depth + 1, first, cursor}
			}
			result.entries << ScopeMapEntry{ scope: scope_name, enabled: enabled }
		}
		if work.parent_index != -1 {
			result.entries[work.parent_index].descendants_start = start
			result.entries[work.parent_index].descendants_end = result.entries.len
		} else {
			result.root_count = result.entries.len
		}
	}
	return result
}

pub fn (scopes &ScopeMap) is_empty() bool {
	return scopes.entries.len == 0 && scopes.modules.len == 0
}

pub fn (scopes &ScopeMap) search(scope &[4]string) ?LevelFilter {
	mut enabled := ?LevelFilter(none)
	mut start := 0
	mut end := scopes.root_count
	mut depth := 0
	for start < end && depth < scope_depth_max && scope[depth] != '' {
		mut found := false
		for index in start .. end {
			entry := &scopes.entries[index]
			if entry.scope == scope[depth] {
				if value := entry.enabled { enabled = value }
				start = entry.descendants_start
				end = entry.descendants_end
				depth++
				found = true
				break
			}
		}
		if !found { break }
	}
	return enabled
}

pub fn (scopes &ScopeMap) is_enabled(scope &[4]string, module_path ?string, level LevelFilter) EnabledStatus {
	mut enabled := scopes.search(scope)
	if path := module_path {
		// Adapter for private::extract_crate_name_from_module_path.
		crate_name := path.all_before('::')
		if enabled == none && scope[0] == '' {
			crate_scope := [crate_name.clone(), '', '', '']!
			enabled = scopes.search(&crate_scope)
		}
		if scopes.modules.len > 0 {
			is_scope_just_crate_name := scope[0] == crate_name && scope[1] == ''
			if enabled == none || is_scope_just_crate_name {
				for directive in scopes.modules {
					if directive.scope == path {
						enabled = directive.level
						break
					}
				}
			}
		}
	}
	if limit := enabled { return if u8(level) <= u8(limit) { .enabled } else { .disabled } }
	return .not_configured
}

pub fn empty() ScopeMap { return ScopeMap{} }
