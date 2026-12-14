module applycodeactiontool

// Source comments: crates/agent/src/tools/apply_code_action_tool.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L13: Applies a code action previously retrieved by get_code_actions.
// L14:
// L15: You must call get_code_actions first to get the list of available actions,
// L16: then use the number from that list to choose which action to apply.
// L17:
// L18: After applying a code action, the list is cleared. If you want to apply
// L19: another action, call get_code_actions again.
// L22: The 1-based index of the code action to apply, from the list
// L23: returned by get_code_actions.
