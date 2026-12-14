// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

import sync.arc

// Hover results retain the native language definition, like Arc<Language>.
// The display name is metadata; the final-owner callback releases the host lease.
pub struct LanguageResource {
pub mut:
	name string
	native_id u64
	release fn (u64) = no_release
}
struct LanguagePayload {
	resource LanguageResource
	registration NativeRegistration
}
pub struct LanguageHandle implements Owned, IClone, Drop {
	owner arc.Arc[LanguagePayload]
}
pub fn new_language(resource LanguageResource) LanguageHandle {
	registration := NativeRegistration{id: resource.native_id, release: resource.release}
	return LanguageHandle{owner: arc.new(LanguagePayload{resource: resource, registration: registration})}
}
@[markused]
pub fn (mut language LanguageHandle) drop() { language.owner.drop() }
pub fn (language &LanguageHandle) clone() LanguageHandle { return LanguageHandle{owner: language.owner.clone()} }
// Public metadata is copied; the raw Arc payload reference remains private.
pub fn (language &LanguageHandle) name() string { return language.owner.get().resource.name.clone() }

// A private zero-or-one array preserves optional owning storage without
// unwrapping an owning Option through a borrowed aggregate in the pinned compiler.
pub struct OptionalLanguage implements Owned, IClone {
	handles []LanguageHandle
}
pub fn some_language(language LanguageHandle) OptionalLanguage {
	return OptionalLanguage{handles: [language]}
}
pub fn (slot &OptionalLanguage) clone() OptionalLanguage {
	if slot.handles.len == 0 { return OptionalLanguage{} }
	return some_language(slot.handles[0].clone())
}
pub fn (slot &OptionalLanguage) is_some() bool { return slot.handles.len == 1 }
pub fn (slot &OptionalLanguage) name() string {
	assert slot.is_some()
	return slot.handles[0].owner.get().resource.name.clone()
}
fn clone_buffer_language(buffer &BufferHandle) OptionalLanguage {
	return buffer.snapshot().language.clone()
}
