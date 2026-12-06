module gpuisubscription

import sync.arc

struct KeyVisitor {
	set  &SubscriberSet[int, int]
	mode int
mut:
	visited       []int
	subscriptions []Subscription
	activations   []Activation
}

fn (mut visitor KeyVisitor) call(mut value CallbackValue[int]) bool {
	current := value.value
	visitor.visited << current
	if visitor.mode == 1 { visitor.set.insert(1, 30).detach() }
	if visitor.mode == 2 {
		assert current == 10
		removed := visitor.subscriptions.pop()
		drop_owned(removed)
		visitor.activations.pop().activate()
	}
	if visitor.mode == 3 { panic('pending subscriber invoked') }
	return true
}

struct SingleVisitor {
	set  &SingleSubscriberSet[int]
	mode int
mut:
	visited       []int
	subscriptions []Subscription
}

fn (mut visitor SingleVisitor) call(mut value CallbackValue[int]) bool {
	current := value.value
	visitor.visited << current
	if visitor.mode == 1 {
		assert current == 10
		visitor.set.insert(30).detach()
	}
	if visitor.mode == 2 {
		assert current == 10
		removed := visitor.subscriptions.pop()
		drop_owned(removed)
	}
	if visitor.mode == 3 {
		removed := visitor.subscriptions.pop_left()
		drop_owned(removed)
		if current == 10 { visitor.set.insert(30).detach() }
	}
	return true
}

struct StringVisitor {
	keep bool
}

fn (mut visitor StringVisitor) call(mut value CallbackValue[string]) bool {
	value.value = 'after'.to_owned()
	return visitor.keep
}

struct CounterAction implements Drop {
	counter arc.Atomic[int]
	amount  int
}

fn (mut action CounterAction) drop() { action.counter.drop() }

fn (mut action CounterAction) run() { action.counter.add(action.amount) }

fn test_immediate_pending_and_reentrant_insertions() {
	set := new_subscriber_set[int, int]()
	first := set.insert(1, 10)
	second, activate := set.insert_pending(1, 20)
	key := 1
	mut visitor := KeyVisitor{ set: &set, mode: 1 }
	set.retain(&key, mut visitor)
	assert visitor.visited == [10]
	activate.activate()
	assert set.remove(&key).collect() == [10, 20, 30]
	drop_owned(first)
	drop_owned(second)
	pending, _ := set.insert_pending(1, 40)
	assert set.remove(&key).collect().len == 0
	drop_owned(pending)
}

fn test_single_set_order_and_pending_removal() {
	set := new_single_subscriber_set[int]()
	first := set.insert(10)
	second, activation := set.insert_pending(20)
	mut visitor := SingleVisitor{ set: &set, mode: 1 }
	set.retain(mut visitor)
	activation.activate()
	assert set.remove().collect() == [10, 20, 30]
	drop_owned(first)
	drop_owned(second)
	pending, _ := set.insert_pending(40)
	assert set.remove().collect().len == 0
	drop_owned(pending)
}

fn test_activation_after_drop_during_retain() {
	set := new_subscriber_set[int, int]()
	first, activate_first := set.insert_pending(1, 10)
	second, activate_second := set.insert_pending(1, 20)
	key := 1
	mut no_pending := KeyVisitor{ set: &set, mode: 3 }
	set.retain(&key, mut no_pending)
	activate_first.activate()
	mut visitor := KeyVisitor{ set: &set, mode: 2, subscriptions: [second], activations: [activate_second] }
	set.retain(&key, mut visitor)
	assert visitor.visited == [10]
	assert set.remove(&key).collect() == [10]
	drop_owned(first)
}

fn test_later_dropped_callback_is_not_invoked() {
	set := new_single_subscriber_set[int]()
	first := set.insert(10)
	second := set.insert(20)
	mut visitor := SingleVisitor{ set: &set, mode: 2, subscriptions: [second] }
	set.retain(mut visitor)
	assert visitor.visited == [10]
	assert set.remove().collect() == [10]
	drop_owned(first)
}

fn test_self_drop_with_reentrant_insert_does_not_orphan() {
	set := new_single_subscriber_set[int]()
	first := set.insert(10)
	second := set.insert(20)
	mut visitor := SingleVisitor{ set: &set, mode: 3, subscriptions: [first, second] }
	set.retain(mut visitor)
	assert visitor.visited == [10, 20]
	assert set.remove().collect() == [30]
}

fn test_mutation_filtering_and_emitter_isolation() {
	set := new_subscriber_set[string, string]()
	set.insert('one'.to_owned(), 'before'.to_owned()).detach()
	set.insert('two'.to_owned(), 'other'.to_owned()).detach()
	key := 'one'
	mut keep := StringVisitor{ keep: true }
	set.retain(&key, mut keep)
	assert set.remove(&key).collect() == ['after']
	other := 'two'
	mut remove := StringVisitor{ keep: false }
	set.retain(&other, mut remove)
	assert set.remove(&other).collect().len == 0
}

fn create_and_drop(counter arc.Atomic[int]) {
	subscription := new_subscription(CounterAction{ counter: counter, amount: 1 })
	assert subscription.str() == 'Subscription'
}

struct SequenceAction implements Drop {
	counter arc.Atomic[int]
	digit   int
}

fn (mut action SequenceAction) run() {
	action.counter.store(action.counter.load() * 10 + action.digit)
}

fn (mut action SequenceAction) drop() { action.counter.drop() }

fn test_drop_join_and_detach() {
	count := arc.new_atomic(0)
	create_and_drop(count.clone())
	assert count.load() == 1
	a := new_subscription(CounterAction{ counter: count.clone(), amount: 1 })
	b := new_subscription(CounterAction{ counter: count.clone(), amount: 2 })
	mut combined := join(a, b)
	combined.drop()
	combined.drop()
	assert count.load() == 4
	new_subscription(CounterAction{ counter: count.clone(), amount: 10 }).detach()
	assert count.load() == 4
	join(new_subscription(CounterAction{ counter: count.clone(), amount: 100 }), new_subscription(CounterAction{ counter: count.clone(), amount: 1000 })).detach()
	assert count.load() == 4
	sequence := arc.new_atomic(0)
	ordered := join(new_subscription(SequenceAction{ counter: sequence.clone(), digit: 1 }), new_subscription(SequenceAction{ counter: sequence.clone(), digit: 2 }))
	drop_owned(ordered)
	assert sequence.load() == 12
}

fn weak_after_detached_set() arc.Weak[SharedStateOwner] {
	set := new_subscriber_set[int, string]()
	set.insert(1, 'owned'.to_owned()).detach()
	return set.state.downgrade()
}

fn test_final_set_owner_releases_detached_callbacks() {
	weak := weak_after_detached_set()
	assert weak.upgrade() == none
}

fn test_removed_iterator_checks_activation_at_consumption() {
	set := new_subscriber_set[int, int]()
	subscription, activate := set.insert_pending(1, 10)
	key := 1
	removed := set.remove(&key)
	activate.activate()
	assert removed.collect() == [10]
	drop_owned(subscription)
}

fn test_removed_iterator_checks_cancellation_at_consumption() {
	set := new_single_subscriber_set[int]()
	subscription := set.insert(10)
	removed := set.remove()
	drop_owned(subscription)
	assert removed.collect().len == 0
}

struct TrackedPayload implements Drop {
	counter arc.Atomic[int]
}

fn (mut value TrackedPayload) drop() {
	value.counter.add(1)
	value.counter.drop()
}

fn discard_removed(removed RemovedCallbacks[int, TrackedPayload]) {
	assert removed.subscribers.len == 1
}

fn test_payload_ownership_drops_once_across_remove_and_detach() {
	count := arc.new_atomic(0)
	{
		set := new_single_subscriber_set[TrackedPayload]()
		subscription := set.insert(TrackedPayload{ counter: count.clone() })
		mut removed := set.remove()
		payload := removed.next() or { panic('missing payload') }
		assert count.load() == 0
		drop_owned(subscription)
		assert count.load() == 0
		drop_owned(payload)
		assert count.load() == 1
	}
	{
		set := new_single_subscriber_set[TrackedPayload]()
		set.insert(TrackedPayload{ counter: count.clone() }).detach()
		discard_removed(set.remove())
		assert count.load() == 2
	}
	{
		set := new_single_subscriber_set[TrackedPayload]()
		set.insert(TrackedPayload{ counter: count.clone() }).detach()
	}
	assert count.load() == 3
}

fn test_clones_share_registration_and_removal() {
	set := new_subscriber_set[string, int]()
	shared := set.clone()
	shared.insert('key'.to_owned(), 7).detach()
	key := 'key'
	assert set.remove(&key).collect() == [7]
	single := new_single_subscriber_set[int]()
	shared_single := single.clone()
	shared_single.insert(8).detach()
	assert single.remove().collect() == [8]
}
