// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

pub fn full_refresh(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('full refresh', &input, mut cx, TreeChange{ kind: .refresh })
}

pub fn id_churn(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('id churn', &input, mut cx, TreeChange{ kind: .id_churn })
}

pub fn pathless_full_refresh(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := sample_without_paths(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('pathless full refresh', &input, mut cx, TreeChange{ kind: .refresh })
}

pub fn pathless_element_style(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := sample_without_paths(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('pathless element style', &input, mut cx, TreeChange{ kind: .style })
}

pub fn pathless_leaf_bounds(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := sample_without_paths(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('pathless leaf bounds', &input, mut cx, TreeChange{ kind: .mutation, mutation: .child_bounds })
}

pub fn pathless_root_layout(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := sample_without_paths(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('pathless root layout', &input, mut cx, TreeChange{ kind: .mutation, mutation: .root_bounds })
}

pub fn pathless_id_churn(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := sample_without_paths(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('pathless id churn', &input, mut cx, TreeChange{ kind: .id_churn })
}

pub fn unchanged(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('unchanged', &input, mut cx, TreeChange{ kind: .unchanged })
}

pub fn element_style(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('element style', &input, mut cx, TreeChange{ kind: .style })
}

pub fn leaf_bounds(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('leaf bounds', &input, mut cx, TreeChange{ kind: .mutation, mutation: .child_bounds })
}

pub fn root_layout(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('root layout', &input, mut cx, TreeChange{ kind: .mutation, mutation: .root_bounds })
}

pub fn insert_remove(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('insert-remove', &input, mut cx, TreeChange{ kind: .insert_remove })
}

pub fn reorder(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('reorder', &input, mut cx, TreeChange{ kind: .mutation, mutation: .reorder })
}

pub fn hover(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	input.config.hover_styles = true
	measure_prepared('hover', &input, mut cx, TreeChange{ kind: .hover })
}

pub fn cached_full_refresh(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := cached_input(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('cached full refresh', &input, mut cx, TreeChange{ kind: .refresh })
}

pub fn cached_element_style(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := cached_input(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('cached element style', &input, mut cx, TreeChange{ kind: .style })
}

pub fn cached_leaf_bounds(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := cached_input(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('cached leaf bounds', &input, mut cx, TreeChange{ kind: .mutation, mutation: .child_bounds })
}

pub fn cached_insert_remove(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := cached_input(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('cached insert-remove', &input, mut cx, TreeChange{ kind: .insert_remove })
}

pub fn cached_hover(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := cached_input(family, mut owners[0], &cx)
	owners = []Rng{}
	input.config.hover_styles = true
	measure_prepared('cached hover', &input, mut cx, TreeChange{ kind: .hover })
}

pub fn cached_reorder(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	mut input := cached_input(family, mut owners[0], &cx)
	owners = []Rng{}
	measure_prepared('cached reorder', &input, mut cx, TreeChange{ kind: .mutation, mutation: .reorder })
}

pub fn changing_share(input &ChangingShareInput, rng Rng, mut cx Context) {
	mut owners := [rng]
	tree := input.family.sample(mut owners[0], &cx)
	owners = []Rng{}
	count := if input.share_percent == 0 {
		0
	} else {
		value := (input.share_percent * tree.config.element_count + 99) / 100
		if value > 0 { value } else { 1 }
	}
	group := 'changing share f${input.share_percent}-${input.locality_name()}'
	measure_prepared(group, &tree, mut cx, TreeChange{ kind: .recolor, count: count, locality: input.locality })
}
