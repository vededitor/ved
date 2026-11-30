// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

pub fn example_summary() string {
	config := config_new(3, 64)
	leaf := MeasuredLeaf{ width: 80, height: 30, keyed: true }
	measured := measured_leaf_measure(leaf, KnownSize{}, AvailableSize{ width: AvailableSpace{ kind: .min_content }, height: AvailableSpace{ kind: .max_content } })
	return 'randomizedelementtree: ${all_topologies.len} topologies, ${all_mutations.len} mutations; seed ${config.seed} selects ${topology_debug(config.topology)}; min-content leaf ${measured.width} x ${measured.height}'
}
