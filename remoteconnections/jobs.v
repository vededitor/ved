// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

pub enum PollState { pending ready failed }
pub struct Poll[T] {
pub:
	state PollState
	message string
pub mut:
	values []T
}
pub fn pending[T]() Poll[T] { return Poll[T]{} }
pub fn ready[T](value T) Poll[T] { return Poll[T]{ state: .ready, values: [value] } }
pub fn failed[T](message string) Poll[T] { return Poll[T]{ state: .failed, message: message } }
pub fn (mut result Poll[T]) take[T]() T { assert result.state == .ready && result.values.len == 1; return result.values.pop() }

// Native futures are genuinely resumable. The executor polls them again only
// after a wake; cancellation drops the future and its captured owners.
// Native integrations use concrete owning implementation structs with Drop.
// Imported generic implementation destructors are a recorded compiler limitation
// (compiler_probes); a concrete facade preserves the required release callback.
pub interface Future[T] {
mut:
	poll() Poll[T]
	drop()
}
pub struct Job[T] implements Drop {
mut:
	futures []Future[T]
}
pub fn job[T](future Future[T]) Job[T] { return Job[T]{ futures: [future] } }
pub fn (mut task Job[T]) poll[T]() Poll[T] { return task.futures[0].poll() }
@[markused]
pub fn (mut task Job[T]) drop[T]() {
	for task.futures.len > 0 { drop_owned(task.futures.pop()) }
	unsafe { task.futures.free() }
}
