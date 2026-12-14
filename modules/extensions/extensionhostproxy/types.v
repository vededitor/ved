// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhostproxy

import sync.arc
import sync

pub struct Fs implements Owned {
pub:
	identity string
}

pub struct Extension implements Owned {
pub:
	id string
}

pub struct BinaryStatus implements Owned {
pub:
	state   string
	message string
}

pub enum RegistrationStatus {
	rejected
	accepted
}

pub struct ExtensionLanguagesUpdateOutcome implements Owned {
pub:
	statuses []RegistrationStatus
}

pub fn rejected(count int) ExtensionLanguagesUpdateOutcome {
	return ExtensionLanguagesUpdateOutcome{ statuses: []RegistrationStatus{len: count, init: .rejected} }
}

pub struct SharedStrings implements Owned, Drop {
pub mut:
	values []arc.Arc[string]
}

pub fn shared_strings(values []arc.Arc[string]) SharedStrings {
	return SharedStrings{ values: values }
}

pub fn (mut values SharedStrings) drop() {
	for values.values.len > 0 {
		mut value := values.values.pop()
		value.drop()
	}
	unsafe { values.values.free() }
}

pub struct GrammarRegistration implements Owned, Drop {
pub:
	name arc.Arc[string] @[required]
	path string
}

pub fn (mut registration GrammarRegistration) drop() {
	registration.name.drop()
	unsafe { registration.path.free() }
}

pub struct GrammarRegistrations implements Owned, Drop {
pub mut:
	values []GrammarRegistration
}

pub fn grammar_registrations(values []GrammarRegistration) GrammarRegistrations {
	return GrammarRegistrations{ values: values }
}

pub fn (mut values GrammarRegistrations) drop() {
	for values.values.len > 0 {
		mut value := values.values.pop()
		value.drop()
	}
	unsafe { values.values.free() }
}

pub struct LanguageRegistration implements Owned, Drop {
pub:
	name        string
	grammar     string
	config_json string
}

pub fn (mut registration LanguageRegistration) drop() {
	unsafe {
		registration.name.free()
		registration.grammar.free()
		registration.config_json.free()
	}
}

pub struct LanguageRegistrations implements Owned, Drop {
pub mut:
	values []LanguageRegistration
}

pub fn language_registrations(values []LanguageRegistration) LanguageRegistrations {
	return LanguageRegistrations{ values: values }
}

pub fn (mut values LanguageRegistrations) drop() {
	for values.values.len > 0 {
		mut value := values.values.pop()
		value.drop()
	}
	unsafe { values.values.free() }
}

pub struct LanguageModelProviderRegistration implements Owned, Drop {
pub:
	payload string
	call    fn (string, mut App) ! = missing_registration
}

pub fn (mut registration LanguageModelProviderRegistration) drop() {
	unsafe { registration.payload.free() }
}

pub fn run_registration(registration LanguageModelProviderRegistration, mut app App) ! {
	mut owned := registration
	defer { owned.drop() }
	owned.call(owned.payload.clone(), mut app)!
}

fn missing_registration(payload string, mut _ App) ! {
	drop_owned(payload)
	return error('language model provider registration is not connected')
}

struct MutexOwner implements Drop {
	pointer &sync.Mutex = sync.new_mutex()
mut:
	disposed bool
}

fn (mutex &MutexOwner) lock() { mutex.pointer.lock() }

fn (mutex &MutexOwner) unlock() { mutex.pointer.unlock() }

fn (mut mutex MutexOwner) drop() {
	if mutex.disposed { return }
	mutex.disposed = true
	mutex.pointer.destroy()
	unsafe { free(mutex.pointer) }
}

pub struct App implements Owned, Drop {
mut:
	global_proxy []ExtensionHostProxy
pub mut:
	notifications int
}

pub fn (mut app App) drop() {
	for app.global_proxy.len > 0 {
		mut proxy := app.global_proxy.pop()
		proxy.drop()
	}
	unsafe { app.global_proxy.free() }
}

pub fn global(app &App) !ExtensionHostProxy {
	if app.global_proxy.len == 0 {
		return error('global extension host proxy has not been initialized')
	}
	return app.global_proxy[0].clone()
}

pub fn default_global(mut app App) ExtensionHostProxy {
	if app.global_proxy.len == 0 { app.global_proxy << new_proxy() }
	return app.global_proxy[0].clone()
}

pub struct ExtensionHostProxy implements Owned, IClone, Drop {
	inner arc.Arc[ProxyState] @[required]
}

pub fn new_proxy() ExtensionHostProxy { return ExtensionHostProxy{ inner: arc.new(ProxyState{}) } }

pub fn (proxy &ExtensionHostProxy) clone() ExtensionHostProxy {
	return ExtensionHostProxy{ inner: proxy.inner.clone() }
}

pub fn (mut proxy ExtensionHostProxy) drop() { proxy.inner.drop() }
