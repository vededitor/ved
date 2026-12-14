// SPDX-License-Identifier: Apache-2.0
module assetcache

import sync.arc

__global notified []u64
__global cancelled int
__global released int
__global log_messages []string

fn notify_view(_ u64, view u64) { notified << view }
fn release_notifier(_ u64) { released++ }
fn cancel_task(_ u64) { cancelled++ }
fn release_task(_ u64) { released++ }
fn task_token() Task { return Task{id: 1, cancel: cancel_task, release: release_task} }
fn notification_host() Notifier { return notifier(NotifyApi{id: 2, notify: notify_view, release: release_notifier}) }
fn test_cached_result_deduplicates_views_and_preserves_task_owner() {
 notified = []u64{}
 cancelled = 0
 released = 0
 mut cached, mut completion := new_cached_load[string](task_token(), notification_host())
 assert cached.get() == none
 assert cached.use_by(10) == none
 assert cached.use_by(10) == none
 assert cached.use_by(20) == none
 assert completion.publish('ready'.to_owned())
 assert cancelled == 0
 assert notified == [u64(10), 20]
 first := cached.get() or { panic('no result') }
 second := cached.use_by(30) or { panic('no result') }
 assert first == 'ready'
 assert second == 'ready'
 assert notified.len == 2
 cached.drop()
 assert cancelled == 1
 assert released == 1
 completion.drop()
 assert released == 2
 assert first == 'ready'
}
fn test_late_publication_does_not_revive_abandoned_cache() {
 notified = []u64{}
 cancelled = 0
 mut cached, mut completion := new_cached_load[int](task_token(), notification_host())
 assert cached.use_by(5) == none
 cached.drop()
 assert cancelled == 1
 assert !completion.publish(42)
 assert notified.len == 0
 completion.drop()
}
fn load_text(source string) !string { return source + '!' }
fn fail_text(source string) !string { return error(source) }
fn record_error(message string) { log_messages << message }
fn input_hash(value &string) u64 { return u64(value.len * 31) }
fn test_resource_shared_ownership_loader_errors_and_hash_dispatch() {
 owner := arc.new('/tmp/image'.to_owned())
 resource := from_shared_path(owner.clone())
 assert owner.strong_count() == 2
 assert resource.kind == .path
 assert resource.text() == '/tmp/image'
 uri := from_uri('https://example.test/a')
 assert uri.kind == .uri
 path := from_path('/a')
 assert path.kind == .path
 embed := embedded('icon')
 assert embed.kind == .embedded
 assert load[string, string]('asset', load_text) or { panic(err) } == 'asset!'
 log_messages = []string{}
 if _ := load_logged[string, string]('failure', fail_text, record_error) { assert false } else { assert err.msg() == 'failure' }
 assert log_messages == ['Failed to load asset: failure']
 value := 'abc'.to_owned()
 assert hash[string](&value, input_hash) == 93
 assert value == 'abc'
}

__global payload_drops int
struct CountedPayload implements IClone, Drop {
 text string
mut:
 dropped bool
}
fn (mut payload CountedPayload) drop() {
 if payload.dropped { return }
 payload.dropped = true
 payload_drops++
}
fn publish_in_scope() {
 cache, completion := new_cached_load[CountedPayload](task_token(), notification_host())
 assert cache.get() == none
 assert completion.publish(CountedPayload{text: 'owned payload'.to_owned()})
}
fn test_successful_publisher_releases_temporary_strong_owner_and_scope_payload() {
 mut cache, completion := new_cached_load[string](task_token(), notification_host())
 weak := cache.state.downgrade()
 assert completion.publish('complete'.to_owned())
 cache.drop()
 assert weak.upgrade() == none
 payload_drops = 0
 publish_in_scope()
 assert payload_drops == 1
}
