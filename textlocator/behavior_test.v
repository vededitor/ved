// vtest vflags: -ownership
module textlocator

fn test_between_and_clone() {
	minimum := min()
	maximum := max()
	middle := between(&minimum,&maximum)
	assert minimum.compare(&middle) < 0
	assert middle.compare(&maximum) < 0
	mut current := middle.clone()
	for _ in 0 .. 100 {
		next := between(&current,&maximum)
		assert current.compare(&next) < 0
		assert next.compare(&maximum) < 0
		current.assign(&next)
	}
	assert middle.compare(&current) < 0
}
fn test_small_gap_extends_locator() {
	left := Locator{parts:[u64(5)]}
	right := Locator{parts:[u64(6)]}
	middle := between(&left,&right)
	assert middle.len() > 1
	assert left.compare(&middle) < 0
	assert middle.compare(&right) < 0
}
