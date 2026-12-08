// Public ownership integration control from rustanalyzerext/ownership_fixtures/positive.v.txt.
module check_rustanalyzerext
import rustanalyzerext
#include "@VMODROOT/rustanalyzerext/ownership_checks/counters.h"
fn C.ra_ext_reset()
fn C.ra_ext_release(u64)
fn C.ra_ext_count(int) int
fn release(id u64) { C.ra_ext_release(id) }
pub fn run() {
	C.ra_ext_reset()
	owner := rustanalyzerext.handle(1, release)
	other := owner.clone()
	assert owner.borrow().id == 1
	assert owner.borrow().id == 1
	drop_owned(owner)
	assert C.ra_ext_count(1) == 0 && other.id() == 1
	drop_owned(other)
	assert C.ra_ext_count(1) == 1
}
