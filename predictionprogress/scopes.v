module predictionprogress

pub fn (example &ExampleProgress) start(step Step) StepProgress {
	return example.progress.start(step, &example.example_name)
}
pub fn (mut example ExampleProgress) drop() {
	if example.released { return }
	example.released = true
	example.progress.increment_completed()
	example.progress.drop()
	unsafe { example.example_name.free() }
}
pub fn (step &StepProgress) set_substatus(substatus string) {
	core := step.progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	if step.example_name in data.in_progress {
		data.in_progress[step.example_name].substatus = substatus
		data.in_progress[step.example_name].has_substatus = true
		clear_status_lines(mut data, core.runtime.api())
		print_status_lines(mut data, core.runtime.api())
	}
}
pub fn (step &StepProgress) clear_substatus() {
	core := step.progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	if step.example_name in data.in_progress {
		data.in_progress[step.example_name].substatus = ''
		data.in_progress[step.example_name].has_substatus = false
		clear_status_lines(mut data, core.runtime.api())
		print_status_lines(mut data, core.runtime.api())
	}
}
pub fn (step &StepProgress) set_info(info string, style InfoStyle) {
	core := step.progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	if step.example_name in data.in_progress {
		data.in_progress[step.example_name].info = info
		data.in_progress[step.example_name].has_info = true
		data.in_progress[step.example_name].info_style = style
	}
}
pub fn (mut step StepProgress) drop() {
	if step.released { return }
	step.released = true
	step.progress.finish(step.step, &step.example_name)
	step.progress.drop()
	unsafe { step.example_name.free() }
}
