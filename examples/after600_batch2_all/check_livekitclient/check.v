// Public ownership integration control from modules/collaboration/livekitclient/ownership_fixtures/positive.v.txt.
module check_livekitclient
import modules.collaboration.livekitclient
#include "@VMODROOT/modules/collaboration/livekitclient/ownership_checks/counters.h"
fn C.lk_reset()
fn C.lk_inc(int)
fn C.lk_get(int) int
fn release(id u64) { C.lk_inc(int(id)) }
fn borrow(value &livekitclient.Handle) u64 { return value.id() }
fn wait_io() ! {}
fn detach(value livekitclient.Resource) { drop_owned(value) }
fn ready_poll(_ &livekitclient.Resource) !livekitclient.Poll[livekitclient.Unit] {
	return livekitclient.Poll[livekitclient.Unit]{ ready: true, values: [livekitclient.Unit{}] }
}
pub fn run() {
	C.lk_reset()
	value := livekitclient.handle(livekitclient.resource(1, release), livekitclient.Sdk{})
	other := value.clone()
	assert borrow(&value) == 1
	assert borrow(&value) == 1
	drop_owned(value)
	assert C.lk_get(1) == 0
	assert borrow(&other) == 1
	drop_owned(other)
	assert C.lk_get(1) == 1
	task := livekitclient.Task[livekitclient.Unit]{ native: livekitclient.resource(2, release), poll: ready_poll, wait_io: wait_io, detach_native: detach }
	livekitclient.await_task(task) or { panic(err) }
	assert C.lk_get(2) == 1
	println('livekitclient ownership: borrow, shared clone, final release and consuming task passed')
}
