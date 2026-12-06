module gpuisubscription

import sync.arc

struct CleanupProbe implements Drop {
	counter arc.Atomic[int]
}

fn (mut p CleanupProbe) drop() {
	p.counter.add(1)
	p.counter.drop()
}

fn detached_probe(counter arc.Atomic[int]) {
	set := new_single_subscriber_set[CleanupProbe]()
	set.insert(CleanupProbe{ counter: counter }).detach()
}

fn test_minimal_detach_drops_custom_payload_once() {
	counter := arc.new_atomic(0)
	detached_probe(counter.clone())
	assert counter.load() == 1
}

fn detached_arc_probe() arc.Weak[string] {
	payload := arc.new('nested'.to_owned())
	weak := payload.downgrade()
	set := new_single_subscriber_set[arc.Arc[string]]()
	set.insert(payload).detach()
	return weak
}

fn test_nested_arc_payload_is_released() {
	weak := detached_arc_probe()
	assert weak.upgrade() == none
}

fn cancelled_arc_probe() arc.Weak[string] {
	payload := arc.new('cancelled'.to_owned())
	weak := payload.downgrade()
	set := new_single_subscriber_set[arc.Arc[string]]()
	subscription := set.insert(payload)
	drop_owned(subscription)
	return weak
}

fn test_cancelled_nested_arc_payload_is_released() {
	weak := cancelled_arc_probe()
	assert weak.upgrade() == none
}

fn removed_arc_probe() arc.Weak[string] {
	payload := arc.new('removed'.to_owned())
	weak := payload.downgrade()
	set := new_single_subscriber_set[arc.Arc[string]]()
	set.insert(payload).detach()
	removed := set.remove()
	assert removed.subscribers.len == 1
	return weak
}

fn test_unconsumed_nested_arc_payload_is_released() {
	weak := removed_arc_probe()
	assert weak.upgrade() == none
}
