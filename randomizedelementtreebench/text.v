// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

pub fn text_shaping_available(cx &Context) bool {
	features := cx.host().build_features()
	if features.platform == .linux && !features.x11 && !features.wayland {
		cx.print_line('text benchmarks require x11 or wayland on Linux for production text shaping')
		return false
	} else if features.platform == .macos && !features.font_kit {
		cx.print_line('text benchmarks require font-kit on macOS for production text shaping')
		return false
	} else if features.platform == .windows {
		cx.print_line('text benchmarks are unavailable on Windows: headless platforms shape no text')
		return false
	}
	return true
}

pub fn text_panel_counts(cx &Context) []int {
	return if text_shaping_available(cx) { [8, 32, 96] } else { []int{} }
}

pub fn installed_font(features BuildFeatures) string {
	return if features.platform == .macos { 'Menlo' } else { 'Noto Sans Mono' }
}

pub fn check_installed_font(cx &Context) ! {
	family := installed_font(cx.host().build_features())
	mut system := own_native(&cx.runtime, .text_system, cx.host().text_system())
	defer { system.drop() }
	resolved := cx.host().resolve_font_family(system.id(), &family) or { return error('the text benchmarks require ${family} to be installed') }
	if resolved != family { return error('the text benchmarks require ${family} to be installed') }
}

pub fn require_installed_font(cx &Context) { check_installed_font(cx) or { panic(err) } }

pub fn text_panel_updates(count int, mut cx Context) {
	measure_text_panel_updates(count, 'monospace', mut cx)
}

pub fn installed_font_panel_updates(count int, mut cx Context) {
	require_installed_font(&cx)
	measure_text_panel_updates(count, installed_font(cx.host().build_features()), mut cx)
}

pub fn measure_text_panel_updates(count int, family string, mut cx Context) {
	mut window := cx.new_window()
	defer { window.drop() }
	mut root := new_text_panel_root(count, family, &cx)
	defer { root.drop() }
	cx.host().mount(window.id(), root.native.id(), root.render())
	cx.host().run_until_idle()
	cx.host().refresh(window.id())
	cx.host().run_until_idle()
	mut measurement := renderer_measurement(&cx, &window, &root.native)
	for cx.host().renderer_next(measurement.value.id()) {
		root.update_two(&cx)
		cx.host().renderer_frame_done(measurement.value.id())
	}
	measurement.drop()
	report_scene_stats('TextPanels', count.str(), &window, &cx)
	cx.host().remove_window(window.id()) or { panic(err) }
}

pub struct PopulatedWindow implements Drop {
mut:
	window Native @[required]
	roots  []TextPanelRoot
	closed bool
}

@[markused]
pub fn (mut populated PopulatedWindow) drop() {
	if !populated.closed {
		populated.closed = true
		populated.window.host().remove_window(populated.window.id()) or {
			message := 'failed to remove populated window: ${err.msg()}'
			populated.window.host().print_line(&message)
			drop_owned(err)
		}
	}
	for populated.roots.len > 0 {
		mut root := populated.roots.pop()
		root.drop()
	}
	populated.roots = []TextPanelRoot{}
	populated.window.drop()
}

pub fn populate(window &Native, cx &Context, count int) PopulatedWindow {
	root := new_text_panel_root(count, installed_font(cx.host().build_features()), cx)
	cx.host().mount(window.id(), root.native.id(), root.render())
	return PopulatedWindow{ window: window.clone(), roots: [root] }
}

pub fn first_populated_text_panels(count int, mut cx Context) {
	require_installed_font(&cx)
	if count !in cx.reports.described_first_populated {
		cx.reports.described_first_populated << count
		// Font resolution above is shared setup, not memory the window holds.
		before_window := cx.host().allocation_stats()
		mut window := cx.new_window()
		before_population := cx.host().allocation_stats()
		mut populated := populate(&window, &cx, count)
		cx.host().run_until_idle()
		after_population := cx.host().allocation_stats()
		mut complete := false
		family := installed_font(cx.host().build_features())
		if before := before_window {
			if empty := before_population {
				if after := after_population {
					cx.print_line('first populated panels: ${count}, family ${family}; live heap before window ${before.live_bytes} B, empty window ${empty.live_bytes} B, populated ${after.live_bytes} B; population delta ${after.live_bytes - empty.live_bytes} B (process-wide estimates, not exclusive window ownership)')
					complete = true
				}
			}
		}
		if !complete { cx.print_line('first populated panels: ${count}, family ${family}') }
		report_scene_stats('TextPanels first populated', count.str(), &window, &cx)
		populated.drop()
		cx.host().run_until_idle()
		window.drop()
	}
	mut measurement := batched_measurement(&cx, 'first populated text panels')
	defer { measurement.drop() }
	for cx.host().batched_next(measurement.value.id()) {
		mut window := cx.new_window()
		cx.host().batched_measure_start(measurement.value.id())
		mut populated := populate(&window, &cx, count)
		// bench_batched_task delivers pending production frame callbacks
		// before polling this ready task, so layout through present is timed.
		cx.host().batched_measure_ready(measurement.value.id())
		populated.drop()
		window.drop()
	}
}

pub fn churn_workloads(cx &Context) []Churn {
	return if text_shaping_available(cx) {
		[Churn.replace, .remount, .id, .text]
	} else {
		[]Churn{}
	}
}

struct Checkpoint implements Copy {
	frame int
	stats ?AllocationStats
}

pub fn report_churn_heap(workload Churn, mut cx Context) {
	if workload in cx.reports.heap_checked_churn { return }
	cx.reports.heap_checked_churn << workload
	before := cx.host().allocation_stats()
	mut window := cx.new_window()
	defer { window.drop() }
	mut root := new_churn_root(workload, &cx)
	cx.host().mount(window.id(), root.native.id(), root.render())
	cx.host().run_until_idle()
	mut checkpoints := [Checkpoint{ frame: 0, stats: cx.host().allocation_stats() }]
	for frame in 1 .. 501 {
		root.advance(&cx)
		cx.host().run_until_idle()
		if frame in [50, 200, 500] {
			checkpoints << Checkpoint{ frame: frame, stats: cx.host().allocation_stats() }
		}
	}
	cx.host().remove_window(window.id()) or { panic(err) }
	root.drop()
	cx.host().run_until_idle()
	// Logging allocates, so it waits until every heap reading is taken.
	for checkpoint in checkpoints {
		mut printed := false
		if initial := before {
			if after := checkpoint.stats {
				cx.print_line('layout churn ${workload}: frame ${checkpoint.frame}, live heap ${after.live_bytes} B, window delta ${after.live_bytes - initial.live_bytes} B (process-wide requested bytes)')
				printed = true
			}
		}
		if !printed {
			cx.print_line('layout churn ${workload}: frame ${checkpoint.frame}, heap unavailable')
		}
	}
}

pub fn layout_churn(workload Churn, mut cx Context) {
	require_installed_font(&cx)
	report_churn_heap(workload, mut cx)
	mut window := cx.new_window()
	defer { window.drop() }
	mut root := new_churn_root(workload, &cx)
	defer { root.drop() }
	cx.host().mount(window.id(), root.native.id(), root.render())
	cx.host().run_until_idle()
	mut measurement := renderer_measurement(&cx, &window, &root.native)
	for cx.host().renderer_next(measurement.value.id()) {
		root.advance(&cx)
		cx.host().renderer_frame_done(measurement.value.id())
	}
	measurement.drop()
	cx.host().remove_window(window.id()) or { panic(err) }
}
