// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

import sync
import sync.arc

// Native subscription Topic/Patch transport is a missing sibling module.
// The callback takes a borrow and must copy the patch if it queues the data.
// Missing callbacks report an error; they never fabricate a live subscription.
pub struct SubscriptionCallbacks {
pub:
	subscribe fn (u64) !u64 = missing_subscribe
	publish fn (u64,&[]Edit) ! = missing_publish
	release_subscription fn (u64,u64) = no_release_subscription
	release_host fn (u64) = no_release_host
}
struct SubscriptionHostCore implements Owned, Drop {
	id u64
	callbacks SubscriptionCallbacks
}
fn (mut core SubscriptionHostCore) drop() {
	core.callbacks.release_host(core.id)
	drop_owned(core.callbacks)
}
pub struct SubscriptionHost implements Owned, IClone {
	core arc.Arc[SubscriptionHostCore] @[required]
}
pub fn subscription_host(id u64,callbacks SubscriptionCallbacks) SubscriptionHost {
	return SubscriptionHost{core:arc.new(SubscriptionHostCore{id:id,callbacks:callbacks})}
}
pub fn empty_subscription_host() SubscriptionHost { return subscription_host(0,SubscriptionCallbacks{}) }
pub fn (host &SubscriptionHost) clone() SubscriptionHost { return SubscriptionHost{core:host.core.clone()} }
fn missing_subscribe(id u64) !u64 { return error('subscription::Topic::subscribe adapter is not installed') }
fn missing_publish(id u64,patch &[]Edit) ! { return error('subscription::Topic::publish_mut adapter is not installed') }
fn no_release_subscription(host u64,id u64) {}
fn no_release_host(id u64) {}

pub struct Subscription implements Owned, Drop {
	host SubscriptionHost @[required]
	id u64
}
pub fn (mut subscription Subscription) drop() {
	{
		core:=subscription.host.core.get()
		core.callbacks.release_subscription(core.id,subscription.id)
	}
	drop_owned(subscription.host)
}
pub fn (mut b Buffer) set_subscription_host(host SubscriptionHost) {
	assert b.subscription_count==0
	b.subscription_host=host
}
pub fn (mut b Buffer) subscribe() !Subscription {
	core:=b.subscription_host.core.get()
	id:=core.callbacks.subscribe(core.id)!
	b.subscription_count++
	return Subscription{host:b.subscription_host.clone(),id:id}
}
fn (mut b Buffer) publish(patch &[]Edit) {
	if b.subscription_count==0 { return }
	core:=b.subscription_host.core.get()
	core.callbacks.publish(core.id,patch) or { panic(err.msg()) }
}

// Rust's global Mutex and TypeId/hash services are explicit parameters in V.
// This preserves locking and stable occurrence indexes without hidden globals.
pub struct DebugKey implements Copy {
pub:
	type_id u64
	hash u64
}
pub fn debug_key(type_id u64,hash u64) DebugKey { return DebugKey{type_id:type_id,hash:hash} }
pub struct DebugRange implements Owned, IClone {
pub:
	key DebugKey
	ranges []AnchorRange
	value SharedText @[required]
	occurrence_index int
}
pub fn (r &DebugRange) clone() DebugRange { return DebugRange{key:r.key,ranges:r.ranges.clone(),value:r.value.clone(),occurrence_index:r.occurrence_index} }
pub struct DebugOccurrence implements Copy {
pub:
	key DebugKey
	index int
}
pub struct GlobalDebugRanges implements Owned {
pub mut:
	ranges []DebugRange
	occurrences []DebugOccurrence
	next_occurrence_index int
}
pub fn with_locked(mut state GlobalDebugRanges,mut mutex sync.Mutex,callback fn(mut GlobalDebugRanges)) {
	mutex.lock()
	defer { mutex.unlock() }
	callback(mut state)
}
pub fn (mut state GlobalDebugRanges) insert(key DebugKey,ranges []AnchorRange,value SharedText) {
	mut occurrence:=-1
	for item in state.occurrences { if item.key==key { occurrence=item.index;break } }
	if occurrence<0 {
		occurrence=state.next_occurrence_index
		state.next_occurrence_index++
		state.occurrences<<DebugOccurrence{key:key,index:occurrence}
	}
	state.remove_impl(key)
	state.ranges<<DebugRange{key:key,ranges:ranges,value:value,occurrence_index:occurrence}
}
pub fn (mut state GlobalDebugRanges) remove(key DebugKey) { state.remove_impl(key) }
pub fn (mut state GlobalDebugRanges) remove_impl(key DebugKey) {
	mut index:=state.ranges.len-1
	for index>=0 { if state.ranges[index].key==key { state.ranges.delete(index);return };index-- }
}
pub fn (mut state GlobalDebugRanges) remove_all_with_key_type(type_id u64) {
	mut index:=state.ranges.len-1
	for index>=0 { if state.ranges[index].key.type_id==type_id { state.ranges.delete(index) };index-- }
}
pub struct PositionRange implements Copy {
pub:
	start Position
	end Position
}
pub fn position_debug_ranges(position Position,snapshot &BufferSnapshot) []Range {
	offset:=position.to_offset(snapshot)
	return [Range{offset,offset}]
}
pub fn positions_debug_ranges(positions &[]Position,snapshot &BufferSnapshot) []Range {
	mut result:=[]Range{}
	for position in positions { offset:=position.to_offset(snapshot);result<<Range{offset,offset} }
	return result
}
pub fn ranges_debug_ranges(ranges &[]PositionRange,snapshot &BufferSnapshot) []Range {
	mut result:=[]Range{}
	for range in ranges { result<<Range{range.start.to_offset(snapshot),range.end.to_offset(snapshot)} }
	return result
}
pub fn (s &BufferSnapshot) debug(mut state GlobalDebugRanges,callsite DebugKey,ranges &[]Range,value string) {
	s.debug_with_key(mut state,callsite,ranges,value)
}
pub fn (s &BufferSnapshot) debug_with_key(mut state GlobalDebugRanges,key DebugKey,ranges &[]Range,value string) {
	mut anchors:=[]AnchorRange{}
	for range in ranges { anchors<<s.anchor_range_inside(range) }
	state.insert(key,anchors,shared_text(value))
}
