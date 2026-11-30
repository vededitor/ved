// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

// A command owns its optional call item, including the buffer registration.
// Private zero-or-one storage keeps aggregate cleanup and explicit cloning
// consistent with OptionalLocation and OptionalLanguage in ownership mode.
pub struct OptionalCallHierarchyItem implements Owned, IClone {
	values []CallHierarchyItem
}

pub fn some_call_hierarchy_item(item CallHierarchyItem) OptionalCallHierarchyItem {
	return OptionalCallHierarchyItem{values: [item]}
}

pub fn (slot &OptionalCallHierarchyItem) is_some() bool {
	return slot.values.len == 1
}

pub fn (slot &OptionalCallHierarchyItem) clone() OptionalCallHierarchyItem {
	if slot.values.len == 0 { return OptionalCallHierarchyItem{} }
	return some_call_hierarchy_item(slot.values[0].clone())
}

pub fn (slot &OptionalCallHierarchyItem) copy_value() ?CallHierarchyItem {
	if slot.values.len == 0 { return none }
	return slot.values[0].clone()
}
