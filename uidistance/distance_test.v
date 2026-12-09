// vtest vflags: -ownership
module uidistance

fn test_distance_thresholds() {
	seconds := [i64(0), 29, 30, 89, 90, 2699, 2700, 5399, 5400, 86399, 86400, 172799, 172800,
		2591999, 2592000, 5183999, 5184000, 7775999, 7776000, 31539999, 31540000, 39425000, 55195000, 63080000]
	expected := ['less than a minute', 'less than a minute', '1 minute', '1 minute', '1 minutes', '44 minutes',
		'about 1 hour', 'about 1 hour', 'about 1 hours', 'about 23 hours', '1 day', '1 day', '2 days',
		'29 days', 'about 1 month', 'about 1 month', 'about 2 months', 'about 2 months', '3 months',
		'12 months', 'about 1 year', 'over 1 year', 'almost 2 years', 'about 2 years']
	for i, value in seconds { assert distance_string(value, false, false, false) == expected[i] }
}

fn test_seconds_prefix_and_suffix() {
	for i, value in [i64(0), 5, 10, 20, 40, 60] {
		assert distance_string(value, true, false, false) == ['less than 5 seconds', 'less than 10 seconds',
			'less than 20 seconds', 'half a minute', 'less than a minute', '1 minute'][i]
		assert distance_string(value, true, false, true) == ['5 seconds', '10 seconds', '20 seconds',
			'half a minute', 'a minute', '1 minute'][i]
	}
	assert distance_string(-9600, false, true, false) == 'about 2 hours from now'
	assert distance_string(9600, false, true, true) == '2 hours ago'
	assert distance_string(236550000, false, false, false) == 'over 7 years'
	assert distance_string(249166000, false, false, false) == 'almost 8 years'
}

fn test_chrono_adapter_truncates_and_preserves_local_civil_time() {
	a := NaiveDateTime{seconds: 2, nanoseconds: 100000000}
	b := NaiveDateTime{seconds: 1, nanoseconds: 900000000}
	assert distance_in_seconds(a, b) == 0
	assert distance_in_seconds(b, a) == 0
	assert local(100, 3600).to_naive().seconds == 3700
	assert naive(100).to_naive().seconds == 100
	assert format_distance(naive(9600), NaiveDateTime{}, false, true, false) == 'about 2 hours from now'
}

fn test_consuming_builder_and_borrowed_display() {
	value := new(naive(0), naive(7)).include_seconds(true).add_suffix(true).hide_prefix(true)
	assert value.str() == '10 seconds ago'
	assert value.str() == '10 seconds ago'
}
