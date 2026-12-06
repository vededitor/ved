// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

pub enum BenchmarkKind {
	full_refresh
	cached_full_refresh
	cached_element_style
	cached_leaf_bounds
	cached_insert_remove
	cached_reorder
	cached_hover
	cached_mixed
	unchanged
	element_style
	leaf_bounds
	root_layout
	insert_remove
	reorder
	hover
	mixed
	id_churn
	pathless_full_refresh
	pathless_element_style
	pathless_leaf_bounds
	pathless_root_layout
	pathless_id_churn
	changing_share
	text_panel_updates
	installed_font_panel_updates
	first_populated_text_panels
	layout_churn
	scroll
	family_summary
}

pub enum InputKind {
	family
	changing_share
	panel_count
	churn
	scroll
	none
}

pub struct BenchmarkConfig implements Copy {
pub:
	warm_up_ms     u64 = 500
	measurement_ms u64 = 1000
	sample_size    int = 20
}

pub struct BenchmarkTarget implements IClone {
pub:
	kind            BenchmarkKind
	group           string
	input_name      string
	input_kind      InputKind
	seed_iterations ?int
	fps             ?int
}

pub fn benchmark_targets() []BenchmarkTarget {
	return [
		BenchmarkTarget{ kind: .full_refresh, group: 'RandomizedTree/full refresh', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_full_refresh, group: 'CachedTree/full refresh', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_element_style, group: 'CachedTree/element style', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_leaf_bounds, group: 'CachedTree/leaf bounds', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_insert_remove, group: 'CachedTree/insert-remove', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_reorder, group: 'CachedTree/reorder', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_hover, group: 'CachedTree/hover', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .cached_mixed, group: 'CachedTree/mixed', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .unchanged, group: 'RandomizedTree/unchanged', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .element_style, group: 'RandomizedTree/element style', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .leaf_bounds, group: 'RandomizedTree/leaf bounds', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .root_layout, group: 'RandomizedTree/root layout', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .insert_remove, group: 'RandomizedTree/insert-remove', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .reorder, group: 'RandomizedTree/reorder', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .hover, group: 'RandomizedTree/hover', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .mixed, group: 'RandomizedTree/mixed', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .id_churn, group: 'RandomizedTree/id churn', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .pathless_full_refresh, group: 'PathlessTree/full refresh', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .pathless_element_style, group: 'PathlessTree/element style', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .pathless_leaf_bounds, group: 'PathlessTree/leaf bounds', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .pathless_root_layout, group: 'PathlessTree/root layout', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .pathless_id_churn, group: 'PathlessTree/id churn', input_name: 'tree', input_kind: .family, seed_iterations: 2, fps: 120 },
		BenchmarkTarget{ kind: .changing_share, group: 'RandomizedTree/changing share', input_name: 'tree', input_kind: .changing_share, seed_iterations: 1, fps: 120 },
		BenchmarkTarget{ kind: .text_panel_updates, group: 'TextPanels/two updates', input_name: 'panels', input_kind: .panel_count, fps: 120 },
		BenchmarkTarget{ kind: .installed_font_panel_updates, group: 'TextPanels/installed font two updates', input_name: 'panels', input_kind: .panel_count, fps: 120 },
		BenchmarkTarget{ kind: .first_populated_text_panels, group: 'TextPanels/first populated installed font', input_name: 'panels', input_kind: .panel_count, fps: 120 },
		BenchmarkTarget{ kind: .layout_churn, group: 'LayoutChurn', input_name: 'workload', input_kind: .churn, fps: 120 },
		BenchmarkTarget{ kind: .scroll, group: 'Scroll', input_name: 'workload', input_kind: .scroll, fps: 360 },
		BenchmarkTarget{ kind: .family_summary, input_kind: .none },
	]
}

pub fn benches(cx &Context) { cx.host().register_suite(BenchmarkConfig{}, benchmark_targets()) }

pub fn bench_main(cx &Context) {
	benches(cx)
	cx.host().run_suite()
}

pub fn dispatch_tree(kind BenchmarkKind, family &TreeFamily, rng Rng, mut cx Context) {
	match kind {
		.full_refresh { full_refresh(family, rng, mut cx) }
		.cached_full_refresh { cached_full_refresh(family, rng, mut cx) }
		.cached_element_style { cached_element_style(family, rng, mut cx) }
		.cached_leaf_bounds { cached_leaf_bounds(family, rng, mut cx) }
		.cached_insert_remove { cached_insert_remove(family, rng, mut cx) }
		.cached_reorder { cached_reorder(family, rng, mut cx) }
		.cached_hover { cached_hover(family, rng, mut cx) }
		.cached_mixed { cached_mixed(family, rng, mut cx) }
		.unchanged { unchanged(family, rng, mut cx) }
		.element_style { element_style(family, rng, mut cx) }
		.leaf_bounds { leaf_bounds(family, rng, mut cx) }
		.root_layout { root_layout(family, rng, mut cx) }
		.insert_remove { insert_remove(family, rng, mut cx) }
		.reorder { reorder(family, rng, mut cx) }
		.hover { hover(family, rng, mut cx) }
		.mixed { mixed(family, rng, mut cx) }
		.id_churn { id_churn(family, rng, mut cx) }
		.pathless_full_refresh { pathless_full_refresh(family, rng, mut cx) }
		.pathless_element_style { pathless_element_style(family, rng, mut cx) }
		.pathless_leaf_bounds { pathless_leaf_bounds(family, rng, mut cx) }
		.pathless_root_layout { pathless_root_layout(family, rng, mut cx) }
		.pathless_id_churn { pathless_id_churn(family, rng, mut cx) }
		else {
			drop_owned(rng)
			panic('benchmark requires a different input type')
		}
	}
}
