// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import modules.llm.providers.openaiclient as wire
import sync.arc

fn imported_failure(err IError) Failure {
	if err is Failure { return Failure{ message: err.message.clone(), chain: err.chain.clone(), native: err.native.clone() } }
	return Failure{ message: err.msg() }
}

pub fn parse_discovered_models(catalog &string, subscription Subscription, mut host Host) ![]DiscoveredModel {
	return host.parse_model_catalog(catalog, subscription, none)!
}

pub fn catalog_results(catalog &CatalogOutcome, mut host Host) DiscoveryResults {
	mut results := []DiscoveryResult{}
	for subscription in [Subscription.zen, .go] {
		mut outcome := DiscoveryResult{ subscription: subscription }
		if catalog.ok {
			if models := parse_discovered_models(&catalog.catalog, subscription, mut host) {
				outcome = DiscoveryResult{ subscription: subscription, ok: true, models: models }
			} else {
				outcome = DiscoveryResult{ subscription: subscription, error_value: imported_failure(err) }
			}
		} else {
			outcome = DiscoveryResult{ subscription: subscription, error_value: Failure{ message: catalog.error_value.full() } }
		}
		if !outcome.ok { host.log_warning('Failed to fetch OpenCode ${subscription.display_name()} models: ${outcome.error_value.full()}') }
		results << outcome
	}
	return DiscoveryResults{ entries: results }
}

pub struct CacheLoadWork implements Drop {
mut:
	filesystems []arc.Arc[Resource]
	executors []arc.Arc[Resource]
	operations []arc.Arc[Resource]
	path string
	started bool
	released bool
}

pub fn load_cached_catalog(fs arc.Arc[Resource], path string, executor arc.Arc[Resource]) CacheLoadWork {
	return CacheLoadWork{ filesystems: [fs], executors: [executor], path: path }
}

pub fn (mut work CacheLoadWork) poll(mut host Host) Poll[CachedCatalog] {
	if !work.started {
		work.operations << host.load_cached(work.filesystems[0].clone(), work.path.clone(), work.executors[0].clone())
		work.started = true
	}
	mut result := host.poll_cached(owner_at(&work.operations))
	if result.state != .ready { return result }
	if result.values[0].present {
		for subscription in [Subscription.zen, .go] {
			models := parse_discovered_models(&result.values[0].catalog, subscription, mut host) or {
				return Poll[CachedCatalog]{ state: .failed, error_value: imported_failure(err) }
			}
			drop_owned(models)
		}
	}
	return result
}

@[markused]
pub fn (mut work CacheLoadWork) drop() {
	if work.released { return }
	work.released = true
	release_resources(mut work.filesystems)
	release_resources(mut work.executors)
	release_resources(mut work.operations)
	unsafe { work.filesystems.free(); work.executors.free(); work.operations.free(); work.path.free() }
}

pub struct StoreWork implements Drop {
mut:
	filesystems []arc.Arc[Resource]
	operations []arc.Arc[Resource]
	path string
	catalog string
	started bool
	released bool
}

pub fn store_cached_catalog(fs arc.Arc[Resource], path string, catalog string) StoreWork {
	return StoreWork{ filesystems: [fs], path: path, catalog: catalog }
}

pub fn (mut work StoreWork) poll(mut host Host) Poll[Unit] {
	if !work.started {
		parsed := host.decode_catalog_object(&work.catalog) or { return Poll[Unit]{ state: .failed, error_value: imported_failure(err) } }
		mut filtered := map[string]wire.JsonValue{}
		for provider in ['opencode', 'opencode-go'] {
			if provider in parsed { filtered[provider] = parsed[provider].clone() }
		}
		encoded := host.encode_catalog_object(&filtered) or { return Poll[Unit]{ state: .failed, error_value: imported_failure(err) } }
		work.operations << host.store_cached(owner_at(&work.filesystems), work.path.clone(), encoded)
		work.started = true
	}
	return host.poll_unit(owner_at(&work.operations))
}

@[markused]
pub fn (mut work StoreWork) drop() {
	if work.released { return }
	work.released = true
	release_resources(mut work.filesystems)
	release_resources(mut work.operations)
	unsafe { work.filesystems.free(); work.operations.free(); work.path.free(); work.catalog.free() }
}

pub struct RefreshWork implements Drop {
mut:
	clients []arc.Arc[Resource]
	executors []arc.Arc[Resource]
	filesystems []arc.Arc[Resource]
	operations []arc.Arc[Resource]
	stores []StoreWork
	results []arc.Arc[DiscoveryResults]
	path string
	phase int
	released bool
}

pub fn refresh_catalog(client arc.Arc[Resource], executor arc.Arc[Resource], fs arc.Arc[Resource], path string) RefreshWork {
	return RefreshWork{ clients: [client], executors: [executor], filesystems: [fs], path: path }
}

fn all_successful(results &DiscoveryResults) bool {
	for entry in results.entries { if !entry.ok { return false } }
	return true
}

pub fn (mut work RefreshWork) poll(mut host Host) Poll[DiscoveryResults] {
	if work.phase == 0 {
		url := rich_model_catalog_url
		work.operations << host.fetch_catalog(owner_at(&work.clients), owner_at(&work.executors), &url)
		work.phase = 1
	}
	if work.phase == 1 {
		mut result := host.poll_catalog(owner_at(&work.operations))
		if result.state == .pending { return Poll[DiscoveryResults]{} }
		catalog := if result.state == .ready { CatalogOutcome{ ok: true, catalog: result.values[0].clone() } } else { CatalogOutcome{ error_value: result.error_value.clone() } }
		catalog_models := catalog_results(&catalog, mut host)
		all_ok := all_successful(&catalog_models)
		work.results << arc.new(catalog_models)
		release_resources(mut work.operations)
		if all_ok && catalog.ok {
			work.stores << store_cached_catalog(work.filesystems[0].clone(), work.path.clone(), catalog.catalog.clone())
			work.phase = 2
		} else { work.phase = 3 }
	}
	if work.phase == 2 {
		result := work.stores[0].poll(mut host)
		if result.state == .pending { return Poll[DiscoveryResults]{} }
		if result.state == .failed { host.log_warning('Failed to cache OpenCode model catalog: ${result.error_value.full()}') }
		drop_owned(work.stores.pop())
		work.phase = 3
	}
	if work.phase == 3 {
		work.phase = 4
		mut result_owner := work.results.pop()
		completed := result_owner.get().clone()
		result_owner.drop()
		return Poll[DiscoveryResults]{ state: .ready, values: [completed] }
	}
	return Poll[DiscoveryResults]{}
}

@[markused]
pub fn (mut work RefreshWork) drop() {
	if work.released { return }
	work.released = true
	release_resources(mut work.clients)
	release_resources(mut work.executors)
	release_resources(mut work.filesystems)
	release_resources(mut work.operations)
	for work.stores.len > 0 { drop_owned(work.stores.pop()) }
	for work.results.len > 0 { mut owner := work.results.pop(); owner.drop() }
	unsafe { work.clients.free(); work.executors.free(); work.filesystems.free(); work.operations.free(); work.stores.free(); work.results.free(); work.path.free() }
}

pub struct DiscoveryWork implements Drop {
mut:
	target WeakCell[State]
	clients []arc.Arc[Resource]
	filesystems []arc.Arc[Resource]
	executors []arc.Arc[Resource]
	timers []arc.Arc[Resource]
	loads []CacheLoadWork
	refreshes []RefreshWork
	path string
	periodic bool
	phase int
	done bool
	released bool
}

fn (mut work DiscoveryWork) clear_initial_task() {
	if mut state := work.target.upgrade() {
		mut guard := state.read()
		mut value := unsafe { guard.get() }
		release_resources(mut value.fetch_models_task)
		guard.drop()
		state.drop()
	}
}

fn (mut work DiscoveryWork) apply(results DiscoveryResults, clear_task bool, mut host Host) bool {
	mut state := work.target.upgrade() or { return false }
	defer { state.drop() }
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	apply_discovery_results(mut value.discovered_models, results)
	if clear_task { release_resources(mut value.fetch_models_task) }
	id := value.id
	guard.drop()
	host.notify(id)
	return true
}

pub fn (mut work DiscoveryWork) poll(mut host Host) bool {
	if work.done { return true }
	if work.phase == 0 {
		if work.periodic {
			work.timers << host.timer(owner_at(&work.executors), model_catalog_refresh_interval_seconds)
			work.phase = 1
		} else {
			work.loads << load_cached_catalog(work.filesystems[0].clone(), work.path.clone(), work.executors[0].clone())
			work.phase = 2
		}
	}
	if work.phase == 1 {
		result := host.poll_unit(owner_at(&work.timers))
		if result.state == .pending { return false }
		// The imported executor timer cannot fail; cancellation drops this work.
		if result.state == .failed { panic('native executor timer returned an error') }
		release_resources(mut work.timers)
		work.phase = 3
	}
	if work.phase == 2 {
		mut result := work.loads[0].poll(mut host)
		if result.state == .pending { return false }
		drop_owned(work.loads.pop())
		if result.state == .ready && result.values[0].present {
			outcome := CatalogOutcome{ ok: true, catalog: result.values[0].catalog.clone() }
			work.apply(catalog_results(&outcome, mut host), false, mut host)
			if result.values[0].fresh {
				work.clear_initial_task()
				work.done = true
				return true
			}
		}
		work.phase = 3
	}
	if work.phase == 3 {
		work.refreshes << refresh_catalog(work.clients[0].clone(), work.executors[0].clone(), work.filesystems[0].clone(), work.path.clone())
		work.phase = 4
	}
	if work.phase == 4 {
		mut result := work.refreshes[0].poll(mut host)
		if result.state == .pending { return false }
		drop_owned(work.refreshes.pop())
		alive := work.apply(result.values.pop(), !work.periodic, mut host)
		if !work.periodic || !alive { work.done = true; return true }
		// Arm and poll the next interval before yielding. A pending native poll
		// registers the wake that resumes the source's perpetual refresh loop.
		work.timers << host.timer(owner_at(&work.executors), model_catalog_refresh_interval_seconds)
		work.phase = 1
		return work.poll(mut host)
	}
	return false
}

@[markused]
pub fn (mut work DiscoveryWork) drop() {
	if work.released { return }
	work.released = true
	work.target.drop()
	release_resources(mut work.clients)
	release_resources(mut work.filesystems)
	release_resources(mut work.executors)
	release_resources(mut work.timers)
	for work.loads.len > 0 { drop_owned(work.loads.pop()) }
	for work.refreshes.len > 0 { drop_owned(work.refreshes.pop()) }
	unsafe { work.clients.free(); work.filesystems.free(); work.executors.free(); work.timers.free(); work.loads.free(); work.refreshes.free(); work.path.free() }
}
