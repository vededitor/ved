// Zed crates/command_palette_hooks/src/command_palette_hooks.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module commandpalettehooks

// Provides hooks for customizing the behavior of the command palette.

// A filter for the command palette.
pub struct CommandPaletteFilter {
mut:
	hidden_namespaces map[string]bool
	hidden_action_types map[u64]bool
	// Actions that have explicitly been shown. These should be shown even if
	// they are in a hidden namespace.
	shown_action_types map[u64]bool
}

// Returns whether the given Action is hidden by the filter.
pub fn (filter &CommandPaletteFilter) is_hidden(name &string, type_id u64) bool {
	parts := name.split('::')
	namespace := if parts.len > 0 { parts[0].clone() } else { 'malformed action name' }
	// If this action has specifically been shown then it should be visible.
	if type_id in filter.shown_action_types { return false }
	return namespace in filter.hidden_namespaces || type_id in filter.hidden_action_types
}
// Hides all actions in the given namespace.
pub fn (mut filter CommandPaletteFilter) hide_namespace(namespace string) { filter.hidden_namespaces[namespace] = true }
// Shows all actions in the given namespace.
pub fn (mut filter CommandPaletteFilter) show_namespace(namespace &string) { filter.hidden_namespaces.delete(*namespace) }
// Hides all actions with the given types.
pub fn (mut filter CommandPaletteFilter) hide_action_types(types &[]u64) {
	for id in *types { filter.hidden_action_types[id] = true; filter.shown_action_types.delete(id) }
}
// Shows all actions with the given types.
pub fn (mut filter CommandPaletteFilter) show_action_types(types &[]u64) {
	for id in *types { filter.shown_action_types[id] = true; filter.hidden_action_types.delete(id) }
}
// The result of intercepting a command palette command.
pub struct CommandInterceptItem {
pub:
	// The action produced as a result of the interception.
	action_id u64
	// The display string to show in the command palette for this result.
	display string
	// The character positions in the string that match the query.
	// Used for highlighting matched characters in the command palette UI.
	positions []int
}
// The result of intercepting a command palette command.
pub struct CommandInterceptResult {
pub:
	// The items
	results []CommandInterceptItem
	// Whether or not to continue to show the normal matches
	exclusive bool
}
// An interceptor for the command palette.
// The V UI host provides the weak workspace handle and schedules the job.
pub type Interceptor = fn (query &string, workspace u64) CommandInterceptResult

// Application-owned state replaces GPUI globals; a registered callback
// must remain valid for the duration of the dispatch.
pub struct Hooks {
mut:
	filter CommandPaletteFilter
	initialized bool
	interceptor ?Interceptor
}
// Initializes the command palette hooks.
pub fn (mut hooks Hooks) init() { hooks.filter = CommandPaletteFilter{}; hooks.initialized = true }
// Returns the global CommandPaletteFilter, if one is set.
pub fn (hooks &'a Hooks) try_global['a]() ?&'a CommandPaletteFilter {
	if !hooks.initialized { return none }
	return &hooks.filter
}
// Returns a mutable reference to the global CommandPaletteFilter.
// Updates the global CommandPaletteFilter using the given closure.
// A scoped exclusive callback replaces the escaping mutable reference.
pub fn (mut hooks Hooks) update_global(update fn (mut CommandPaletteFilter)) {
	if hooks.initialized { update(mut hooks.filter) }
}
// Sets the global interceptor.
//
// This will override the previous interceptor, if it exists.
pub fn (mut hooks Hooks) set(interceptor Interceptor) { hooks.interceptor = interceptor }
// Clears the global interceptor.
pub fn (mut hooks Hooks) clear() { hooks.interceptor = none }
// Intercepts the given query from the command palette.
pub fn (hooks &Hooks) intercept(query &string, workspace u64) ?CommandInterceptResult {
	if handler := hooks.interceptor { return handler(query, workspace) }
	return none
}
