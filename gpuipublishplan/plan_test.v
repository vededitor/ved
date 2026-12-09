// vtest vflags: -ownership
module gpuipublishplan

fn test_repository_coordinates_names_and_sha_validation() {
	sha := '0123456789abcdef0123456789abcdef01234567'
	for raw in ['https://github.com/zed-industries/fork', 'https://github.com/zed-industries/fork.git/', 'ssh://git@github.com/zed-industries/fork.git'] {
		repository := fork(&raw, &sha) or { panic(err) }
		assert repository.name() == 'zed-industries/fork'
		assert repository.target_name(&borrowed_test_input_1) == 'zed-calloop'
		assert repository.target_name(&borrowed_test_input_2) == 'zed-font-kit'
		assert repository.display(&GpuiArgs{sha: 'ignored'}) == 'zed-industries/fork@${sha}'
	}
	repository := workspace()
	name := 'collections'.to_owned()
	info := repository.publish_info(&name)
	assert info.repository.name() == repository.name()
	assert info.original_name == name
	assert repository.target_name(&name) == 'gpui_collections'
	assert repository.target_name(&borrowed_test_input_3) == 'gpui-macros'
	assert repository.target_name(&borrowed_test_input_4) == 'gpui_platform'
	assert repository.target_name(&borrowed_test_input_5) == 'gpui_gpui-macros'
	for raw in ['not a URL', 'https://example.com/a/b', 'https://github.com/a', 'https://github.com/a/.git', 'https://github.com/a/b/tree/main'] {
		if _ := fork(&raw, &sha) { assert false }
	}
	if _ := fork(&borrowed_test_input_6, &borrowed_test_input_7) { assert false }
}

struct OrderedGraph {}
fn (_ &OrderedGraph) gpui_crates_reverse(_ &PackageGraph) ![]int { return [1, 0] }
fn test_graph_order_and_borrowed_packages() {
	graph := PackageGraph{packages: [Package{name: 'gpui', source_kind: .workspace}, Package{name: 'util', source_kind: .workspace}]}
	adapter := CrateGraphHost(OrderedGraph{})
	plan := build_publish_plan(&graph, &adapter) or { panic(err) }
	assert plan.len == 2
	assert plan[0].package.name == graph.packages[1].name
	assert plan[1].package.name == 'gpui'
}

fn retained_info() CratePublishInfo {
	url := 'https://github.com/zed-industries/fork'.to_owned()
	sha := '0123456789abcdef0123456789abcdef01234567'.to_owned()
	repository := fork(&url, &sha) or { panic(err) }
	name := 'calloop'.to_owned()
	return repository.publish_info(&name)
}
fn retained_plan() []PublishPlanEntry {
	graph := PackageGraph{packages: [Package{name: 'gpui', source_kind: .workspace}, Package{name: 'util', source_kind: .workspace}]}
	host := CrateGraphHost(OrderedGraph{})
	return build_publish_plan(&graph, &host) or { panic(err) }
}
fn test_retained_metadata_survives_original_owner_scope() {
	info := retained_info()
	assert info.repository.name() == 'zed-industries/fork'
	assert info.repository.target_name(&info.original_name) == 'zed-calloop'
	plan := retained_plan()
	assert plan[0].package.name == 'util'
}

const borrowed_test_input_1 = 'calloop'
const borrowed_test_input_2 = 'zed-font-kit'
const borrowed_test_input_3 = 'gpui_macros'
const borrowed_test_input_4 = 'gpui_platform'
const borrowed_test_input_5 = 'gpui-macros'
const borrowed_test_input_6 = 'https://github.com/a/b'
const borrowed_test_input_7 = 'main'
