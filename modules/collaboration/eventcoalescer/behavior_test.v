// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module eventcoalescer

const second = i64(1_000_000_000)

fn test_same_context_exceeding_timeout() {
	mut c := new()
	local := 'local'
	assert c.start == none
	assert c.log_event(&local, 0) == none
	assert c.start? == 0 && c.end == none
	for i in 1 .. 101 {
		now := i * 10 * second
		assert c.log_event(&local, now) == none
		assert c.start? == 0 && c.end? == now
	}
	period := c.log_event(&local, 1040 * second)?
	assert period == EditPeriod{start: 0, end: 1000 * second, environment: 'local'}
	assert c.start? == 1040 * second && c.end == none
}

fn test_different_environment_under_timeout() {
	mut c := new()
	local := 'local'
	remote := 'remote'
	assert c.log_event(&local, 0) == none
	assert c.log_event(&local, 10 * second) == none
	period := c.log_event(&remote, 20 * second)?
	assert period == EditPeriod{start: 0, end: 20 * second, environment: 'local'}
	assert c.start? == 20 * second && c.end == none && c.environment == remote
}

fn test_switching_environment_while_within_timeout() {
	mut c := new()
	local := 'local'
	remote := 'remote'
	assert c.log_event(&local, 0) == none
	first := c.log_event(&remote, 10 * second)?
	second_period := c.log_event(&local, 10 * second)?
	assert first == EditPeriod{start: 0, end: 10 * second, environment: 'local'}
	assert second_period == EditPeriod{start: 10 * second, end: 10 * second, environment: 'remote'}
}

fn test_switching_environment_while_exceeding_timeout() {
	mut c := new()
	local := 'local'
	remote := 'remote'
	assert c.log_event(&local, 0) == none
	period := c.log_event(&remote, 40 * second)?
	assert period == EditPeriod{start: 0, end: 1_000_000, environment: 'local'}
	assert c.start? == 40 * second && c.end == none && c.environment == remote
}

fn test_exact_timeout_from_simulated_and_actual_end() {
	mut c := new()
	env := ''
	assert c.log_event(&env, 0) == none
	boundary := 20 * second + 1_000_000
	first := c.log_event(&env, boundary)?
	assert first.end == 1_000_000
	last := 2 * boundary - 1
	assert c.log_event(&env, last) == none
	next := c.log_event(&env, last + 20 * second)?
	assert next.start == boundary && next.end == last
}

fn test_nanosecond_limits() {
	mut c := new()
	env := 'local'
	assert c.log_event(&env, min_i64) == none
	period := c.log_event(&env, max_i64 - 1)?
	assert period.end == min_i64 + 1_000_000
	assert c.log_event(&env, max_i64) == none
}
