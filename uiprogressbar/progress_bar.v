// Zed crates/ui/src/components/progress/progress_bar.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uiprogressbar

import ui

// A progress bar is a horizontal bar that communicates the status of a process.
//
// A progress bar should not be used to represent indeterminate progress.
pub struct ProgressBar {
	id string
mut:
	value f32
	max_value f32
	bg_color u32
	over_color u32
	fg_color u32
}

pub struct Theme {
pub:
	background u32
	error_color u32
	info_color u32
}

pub fn new(id string, value f32, max_value f32, theme Theme) ProgressBar {
	return ProgressBar{id: id, value: value, max_value: max_value, bg_color: theme.background,
		over_color: theme.error_color, fg_color: theme.info_color}
}

// Sets the current value of the progress bar.
pub fn (mut bar ProgressBar) value(value f32) { bar.value = value }
// Sets the maximum value of the progress bar.
pub fn (mut bar ProgressBar) max_value(value f32) { bar.max_value = value }
// Sets the background color of the progress bar.
pub fn (mut bar ProgressBar) bg_color(color u32) { bar.bg_color = color }
// Sets the foreground color of the progress bar.
pub fn (mut bar ProgressBar) fg_color(color u32) { bar.fg_color = color }
// Sets the over limit color of the progress bar.
pub fn (mut bar ProgressBar) over_color(color u32) { bar.over_color = color }

pub fn (bar &ProgressBar) fill_width() f32 {
	ratio := bar.value / bar.max_value
	if ratio < 0.02 { return 0.02 }
	if ratio > 1 { return 1 }
	return ratio
}

pub fn (bar ProgressBar) render(frame ui.Rect) ui.Element {
	height := if frame.height < 8 { frame.height } else { 8.0 }
	fill := if bar.value > bar.max_value { bar.over_color } else { bar.fg_color }
	width := (frame.width - 4) * f64(bar.fill_width())
	return ui.view(bar.id, ui.rect(frame.x, frame.y, frame.width, height),
		ui.BoxStyle{bg: bar.bg_color, radius: height / 2}, [
			// A separate translucent V UI child supplies the original shadow.
			ui.view('', ui.rect(0, 1, frame.width, height), ui.BoxStyle{bg: 0, radius: height / 2, opacity: 0.08}, []),
			ui.view('', ui.rect(2, 2, width, height - 4), ui.BoxStyle{bg: fill, radius: (height - 4) / 2}, []),
		])
}

pub fn scope() string { return 'Status' }
pub fn description() string {
	return 'A progress bar is a horizontal bar that communicates the status of a process.\n\nA progress bar should not be used to represent indeterminate progress.'
}

pub fn preview(frame ui.Rect, theme Theme) ui.Element {
	max_value := f32(180)
	return ui.view('progress-bar-preview', frame, ui.BoxStyle{transparent: true}, [
		ui.label('', 'Examples', ui.rect(0, 0, frame.width, 24), ui.TextStyle{}),
		ui.label('', '0%', ui.rect(0, 28, 60, 24), ui.TextStyle{}),
		ui.label('', 'Empty', ui.rect(frame.width - 100, 28, 100, 24), ui.TextStyle{align: .right}),
		new('empty', 0, max_value, theme).render(ui.rect(0, 52, frame.width, 8)),
		ui.label('', '38%', ui.rect(0, 64, 60, 24), ui.TextStyle{}),
		ui.label('', 'Partial', ui.rect(frame.width - 100, 64, 100, 24), ui.TextStyle{align: .right}),
		new('partial', max_value * 0.35, max_value, theme).render(ui.rect(0, 88, frame.width, 8)),
		ui.label('', '100%', ui.rect(0, 100, 60, 24), ui.TextStyle{}),
		ui.label('', 'Complete', ui.rect(frame.width - 100, 100, 100, 24), ui.TextStyle{align: .right}),
		new('filled', max_value, max_value, theme).render(ui.rect(0, 124, frame.width, 8)),
	])
}
