// Zed crates/eval_utils/src/eval_utils.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
// Utilities for evaluation and benchmarking.
module evalutils

import sync.arc

fn report_progress(evaluated_count usize, failed_count usize, iterations usize) {
	passed_count := evaluated_count - failed_count
	passed_ratio := if evaluated_count == 0 { 0.0 } else { f64(passed_count) / f64(evaluated_count) }
	println('\r\x1b[KEvaluated ${evaluated_count}/${iterations} (${passed_ratio * 100.0:.2}% passed)')
}

pub enum OutcomeKind {
	passed
	failed
	error
}

pub interface EvalOutputProcessor[M] {
mut:
	process(output &EvalOutput[M])
	assert_results()
}

pub struct EvalOutput[M] {
pub:
	outcome OutcomeKind
	data string
	metadata M
}

pub fn passed[M](message string) EvalOutput[M] {
	return EvalOutput[M]{outcome: .passed, data: message}
}

pub fn failed[M](message string) EvalOutput[M] {
	return EvalOutput[M]{outcome: .failed, data: message}
}

pub struct Unit implements Copy {}
pub struct NoProcessor {}
pub fn (mut processor NoProcessor) process(_ &EvalOutput[Unit]) {}
pub fn (mut processor NoProcessor) assert_results() {}

pub struct Evaluation[M] {
pub:
	run fn () EvalOutput[M] @[required]
}

// The V background executor adapter owns each cloned Arc and each generated
// output. It launches count tasks, allows at most max_concurrent active calls,
// and receives outputs in completion order. No processor borrow crosses a task.
// This is the missing sibling semaphore/channel/executor attachment.
pub interface EvalExecutor[M] {
mut:
	start(count usize, max_concurrent int, evaluator arc.Arc[Evaluation[M]])
	send_first(output EvalOutput[M])
	close_sender()
	receive() ?EvalOutput[M]
}

pub fn eval[M](iterations usize, expected_pass_ratio f32,
	mut processor EvalOutputProcessor[M], evalf fn () EvalOutput[M],
	mut executor EvalExecutor[M]) {
	mut evaluated_count := usize(0)
	mut failed_count := usize(0)
	evaluator := arc.new(Evaluation[M]{run: evalf})
	report_progress(evaluated_count, failed_count, iterations)

	// Warm the cache once.
	first_output := evaluator.get().run()
	executor.send_first(first_output)
	count := if iterations > 1 { iterations - 1 } else { usize(0) }
	executor.start(count, 32, evaluator.clone())
	executor.close_sender()

	mut failed_evals := []EvalOutput[M]{}
	mut errored_evals := map[string]usize{}
	for {
		output := executor.receive() or { break }
		processor.process(&output)
		match output.outcome {
			.passed {}
			.failed {
				failed_count++
				failed_evals << output
			}
			.error {
				failed_count++
				errored_evals[output.data.clone()]++
			}
		}
		evaluated_count++
		report_progress(evaluated_count, failed_count, iterations)
	}
	actual_pass_ratio := f32(iterations - failed_count) / f32(iterations)
	println('Actual pass ratio: ${actual_pass_ratio}\n')
	if actual_pass_ratio < expected_pass_ratio {
		for message, count in errored_evals {
			println('Eval errored ${count} times. Error: ${message}')
		}
		for i in 0 .. failed_evals.len {
			println('Eval failed')
			println(failed_evals[i].data)
		}
		panic('Actual pass ratio: ${actual_pass_ratio}\nExpected pass ratio: ${expected_pass_ratio}')
	}
	processor.assert_results()
}
