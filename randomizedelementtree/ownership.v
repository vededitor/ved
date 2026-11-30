// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

import sync.arc

pub fn new_native(id u64, release fn (u64)) Native {
	$if !ownership ? {
		$compile_error('randomizedelementtree requires V -ownership')
	}
	return Native{ id: id, core: arc.new(NativeCore{ id: id, release: release }) }
}

pub fn native_with_parent(id u64, release fn (u64), parent &Native) Native {
	return Native{ id: id, core: arc.new(NativeCore{ id: id, release: release, keepers: [clone_native(parent)] }) }
}

pub fn clone_native(value &Native) Native {
	return Native{ id: value.id, core: value.core.clone() }
}

pub fn (value &Native) clone() Native { return clone_native(value) }

@[markused]
pub fn (mut value Native) drop() { value.core.drop() }

@[markused]
fn (mut value NativeCore) drop() {
	value.release(value.id)
	value.keepers.clear()
}

pub fn native_strong_count(value &Native) u64 { return value.core.strong_count() }

pub fn downgrade_native(value &Native) WeakNative {
	return WeakNative{ id: value.id, core: value.core.downgrade() }
}

pub fn (value &WeakNative) clone() WeakNative {
	return WeakNative{ id: value.id, core: value.core.clone() }
}

@[markused]
pub fn (mut value WeakNative) drop() { value.core.drop() }

pub fn upgrade_native(value &WeakNative) Natives {
	if core := value.core.upgrade() {
		return Natives{ values: [Native{ id: value.id, core: core }] }
	}
	return Natives{}
}

fn clone_data(data &SharedData) SharedData { return SharedData{ core: data.core.clone() } }

fn (data &SharedData) clone() SharedData { return clone_data(data) }

@[markused]
fn (mut data SharedData) drop() { data.core.drop() }

@[markused]
fn (mut data DataCore) drop() {
	lock data.state {
		data.state.snapshots.clear()
		data.state.scroll_handles.clear()
		data.state.list_states.clear()
		data.state.uniform_handles.clear()
	}
}

fn clone_registry(registry &Registry) Registry { return Registry{ core: registry.core.clone() } }

fn (registry &Registry) clone() Registry { return clone_registry(registry) }

@[markused]
fn (mut registry Registry) drop() { registry.core.drop() }

@[markused]
fn (mut registry RegistryCore) drop() {
	lock registry.state {
		registry.state.entities.clear()
	}
}

fn downgrade_registry(registry &Registry) WeakRegistry {
	return WeakRegistry{ core: registry.core.downgrade() }
}

fn (weak &WeakRegistry) clone() WeakRegistry { return WeakRegistry{ core: weak.core.clone() } }

@[markused]
fn (mut weak WeakRegistry) drop() { weak.core.drop() }

fn upgrade_registry(weak &WeakRegistry) Registries {
	if core := weak.core.upgrade() { return Registries{ values: [Registry{ core: core }] } }
	return Registries{}
}

pub fn clone_entity(entity &ElementEntity) ElementEntity {
	return ElementEntity{ core: entity.core.clone() }
}

pub fn (entity &ElementEntity) clone() ElementEntity { return clone_entity(entity) }

@[markused]
pub fn (mut entity ElementEntity) drop() { entity.core.drop() }

@[markused]
fn (mut core EntityCore) drop() {
	core.native.drop()
	core.registry.drop()
	core.data.drop()
	core.host.owner.drop()
}

fn (cache &CacheEntry) clone() CacheEntry {
	return CacheEntry{ owner: clone_native(&cache.owner), version: cache.version }
}

pub fn clone_host(host &Host) Host {
	return Host{ owner: clone_native(&host.owner), create: host.create, call: host.call, child_phase: host.child_phase }
}

pub fn (host &Host) clone() Host { return clone_host(host) }

pub fn (factory &RngFactory) clone() RngFactory {
	return RngFactory{ owner: clone_native(&factory.owner), seed: factory.seed, draw: factory.draw }
}

fn missing_release(_ u64) { panic('native release adapter is required') }

fn missing_seed(_ u64, _ u64) !Native {
	return error('rand::StdRng::seed_from_u64 adapter is required')
}

fn missing_draw(_ u64, _ DrawRequest) !DrawReply {
	return error('exact rand::StdRng distribution adapter is required')
}

fn missing_create(_ u64, _ ResourceKind, _ u64, _ int) !Native {
	return error('GPUI native resource adapter is required')
}

fn missing_host_call(_ u64, _ HostRequest) !HostReply {
	return error('GPUI host operation adapter is required')
}

pub fn seed_rng(factory &RngFactory, seed u64) OwnedRng {
	state := factory.seed(factory.owner.id, seed) or { panic(err) }
	return OwnedRng{ context: clone_native(&factory.owner), state: retain_native(state, &factory.owner), draw: factory.draw }
}

fn draw(mut rng OwnedRng, request DrawRequest) DrawReply {
	return rng.draw(rng.state.id, request) or { panic(err) }
}

fn random_bool(mut rng OwnedRng, probability f64) bool {
	return draw(mut rng, DrawRequest{ kind: .bool, probability: probability }).boolean
}

fn random_usize(mut rng OwnedRng, low int, high int) int {
	return int(draw(mut rng, DrawRequest{ kind: .usize_exclusive, low_u64: u64(low), high_u64: u64(high) }).integer)
}

fn random_usize_inclusive(mut rng OwnedRng, low int, high int) int {
	return int(draw(mut rng, DrawRequest{ kind: .usize_inclusive, low_u64: u64(low), high_u64: u64(high) }).integer)
}

fn random_i32(mut rng OwnedRng, low int, high int) int {
	return int(draw(mut rng, DrawRequest{ kind: .i32_exclusive, low_u64: u64(low), high_u64: u64(high) }).integer)
}

fn random_u16(mut rng OwnedRng, low u16, high u16) u16 {
	return u16(draw(mut rng, DrawRequest{ kind: .u16_inclusive, low_u64: u64(low), high_u64: u64(high) }).integer)
}

fn random_f32(mut rng OwnedRng, low f32, high f32) f32 {
	return f32(draw(mut rng, DrawRequest{ kind: .f32_exclusive, low_float: f64(low), high_float: f64(high) }).real)
}

fn host_call(host &Host, request HostRequest) HostReply {
	return host.call(host.owner.id, request) or { panic(err) }
}

fn host_create(host &Host, kind ResourceKind, id u64, count int) Native {
	native := host.create(host.owner.id, kind, id, count) or { panic(err) }
	return retain_native(native, &host.owner)
}

fn missing_child_phase(_ u64, _ &RenderPlan, _ HostRequest) !HostReply {
	return error('GPUI child element phase adapter is required')
}

fn host_child_phase(host &Host, child &RenderPlan, request HostRequest) HostReply {
	return host.child_phase(host.owner.id, child, request) or { panic(err) }
}

// The dependency owner survives the native release callback, even when the factory has gone.
fn retain_native(value Native, parent &Native) Native {
	return Native{
		id:   value.id
		core: arc.new(NativeCore{
			id:      value.id
			release: release_owner_container
			keepers: [
				clone_native(&value),
				clone_native(parent),
			]
		})
	}
}

fn release_owner_container(_ u64) {}
