// Public ownership integration control from modules/agent/edit_prediction/tserrorcountbench/ownership_fixtures/positive.v.txt.
module check_tserrorcountbench
import modules.agent.edit_prediction.tserrorcountbench
import sync.arc
fn count(_ u64) int { return 3 }
fn consume(case tserrorcountbench.ParsedCase) { assert case.bytes == 10 }
pub fn run() {
	case := tserrorcountbench.ParsedCase{label: 'case', bytes: 10, error_count: 3, snapshot: tserrorcountbench.BufferSnapshot{bytes: 10, native: arc.new(tserrorcountbench.Native{count: count})}}
	assert case.buffer_snapshot().bytes == 10
	assert tserrorcountbench.benchmark_iteration(&case) == 3
	consume(case)
}
