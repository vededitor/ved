// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

import math
import modules.gpui.randomizedelementtree as treecore

pub struct SeedTotals implements Copy {
pub mut:
	elapsed_ns  u64
	iterations  u64
	allocations u64
}

pub struct SeedEntry implements Copy {
pub:
	config treecore.Config
pub mut:
	totals SeedTotals
}

pub struct SummaryGroup implements IClone {
pub:
	group  string
	family string
pub mut:
	seeds []SeedEntry
}

// One Context is one benchmark thread's session: explicit ownership replaces
// the Rust thread_local RefCells without process-global mutable aliases.
pub struct ReportState implements Drop {
pub mut:
	last_described            ?treecore.Config
	summary                   []SummaryGroup
	described_first_populated []int
	heap_checked_churn        []Churn
}

@[markused]
pub fn (mut state ReportState) drop() {
	state.summary = []SummaryGroup{}
	state.described_first_populated = []int{}
	state.heap_checked_churn = []Churn{}
	state.last_described = none
}

pub fn report_scene_stats(group string, input string, window &Native, cx &Context) {
	if !cx.host().scene_stats_enabled() { return }
	stats := cx.host().scene_stats(window.id())
	cx.print_line('scene stats ${group}/${input}: batches=${stats.batches}, paths=${stats.paths}, surfaces=${stats.surfaces}')
}

pub fn describe_once(input &TreeInput, before ?AllocationStats, after ?AllocationStats, mut cx Context) {
	previous := cx.reports.last_described
	cx.reports.last_described = input.config
	if config := previous {
		if config == input.config { return }
	}
	if first := before {
		if last := after {
			cx.print_line('${input}; window holds ${f64(last.live_bytes - first.live_bytes) / 1024.0:.1f} KB after the first frame')
			return
		}
	}
	cx.print_line(input.str())
}

pub fn record_for_summary(group &string, input &TreeInput, totals SeedTotals, mut cx Context) {
	mut index := -1
	for i in 0 .. cx.reports.summary.len {
		if cx.reports.summary[i].group == *group && cx.reports.summary[i].family == input.family {
			index = i
			break
		}
	}
	if index == -1 {
		cx.reports.summary << SummaryGroup{ group: group.clone(), family: input.family.clone() }
		index = cx.reports.summary.len - 1
	}
	for i in 0 .. cx.reports.summary[index].seeds.len {
		if cx.reports.summary[index].seeds[i].config == input.config {
			cx.reports.summary[index].seeds[i].totals.elapsed_ns += totals.elapsed_ns
			cx.reports.summary[index].seeds[i].totals.iterations += totals.iterations
			cx.reports.summary[index].seeds[i].totals.allocations += totals.allocations
			return
		}
	}
	cx.reports.summary[index].seeds << SeedEntry{ config: input.config, totals: totals }
}

pub fn geometric_mean(values &[]f64) f64 {
	mut sum := 0.0
	mut count := u32(0)
	for value in *values {
		clamped := if math.is_nan(value) || value < 2.2250738585072014e-308 {
			2.2250738585072014e-308
		} else {
			value
		}
		sum += math.log(clamped)
		count++
	}
	return math.exp(sum / f64(if count == 0 { u32(1) } else { count }))
}

fn pad_left(value string, width int) string {
	return ' '.repeat(if width > value.len { width - value.len } else { 0 }) + value
}

fn pad_right(value string, width int) string {
	return value + ' '.repeat(if width > value.len { width - value.len } else { 0 })
}

pub fn family_summary(mut cx Context) {
	mut groups := cx.reports.summary.clone()
	cx.reports.summary = []SummaryGroup{}
	if groups.len == 0 { return }
	cx.print_line('\nRandomizedTree family summary (geometric mean across seeds; includes Criterion warm-up)')
	cx.print_line('  ${pad_right('group', 34)} ${pad_right('family', 15)} ${pad_left('seeds', 5)} ${pad_left('time/iter', 14)} ${pad_left('allocs/iter', 14)}')
	for group in &groups {
		mut times := []f64{}
		mut allocations := []f64{}
		for seed in group.seeds {
			if seed.totals.iterations > 0 {
				times << f64(seed.totals.elapsed_ns) / 1000000000.0 / f64(seed.totals.iterations)
				allocations << f64(seed.totals.allocations) / f64(seed.totals.iterations)
			}
		}
		prefix := '  ${pad_right(group.group, 34)} ${pad_right(group.family, 15)} ${pad_left(group.seeds.len.str(), 5)}'
		if times.len == 0 {
			cx.print_line('${prefix} ${pad_left('unavailable', 14)}')
		} else {
			time := geometric_mean(&times) * 1000000.0
			allocs := geometric_mean(&allocations)
			cx.print_line('${prefix} ${pad_left('${time:.1f}', 11)} µs ${pad_left('${allocs:.0f}', 14)}')
		}
	}
	groups = []SummaryGroup{}
}
