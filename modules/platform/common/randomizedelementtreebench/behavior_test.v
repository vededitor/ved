module randomizedelementtreebench

import math
import modules.gpui.randomizedelementtree as treecore

struct RngState implements Copy {
	seed u64
mut:
	index int
}

struct RngDraw implements Copy {
	seed    u64
	request treecore.DrawRequest
}

struct Recolor implements Copy {
	count    int
	locality treecore.ChangeLocality
}

struct BenchFixture {
mut:
	next_id             u64 = 100
	created             map[u64]ResourceKind
	released            []u64
	core_created        []u64
	core_released       []u64
	seeds               []u64
	rng_states          map[u64]RngState
	plans               map[u64][]treecore.DrawReply
	draws               []RngDraw
	log                 []string
	printed             []string
	configs             []treecore.Config
	mutations           []treecore.MutationKind
	mutation_results    []treecore.Mutation
	result_index        int
	recolors            []Recolor
	colors              []u64
	moves               []Point
	scroll_positions    []Point
	scroll_deltas       []Point
	resizes             []Size
	offsets             []Point
	notifications       []u64
	frames              int = 3
	batches             int = 2
	remaining           map[u64]int
	clock               u64
	stats_enabled       bool = true
	stats               []AllocationStats
	stat_index          int
	features            BuildFeatures = BuildFeatures{ platform: .linux, x11: true }
	font                string        = 'Noto Sans Mono'
	scale               f32           = 1
	quads               []Quad
	stats_lines         bool
	current_size        int = 100
	remove_error        bool
	in_timing           bool
	removed             []u64
	refreshes           int
	idle_calls          int
	focus_moves         int
	churn_calls         int
	publications        int
	mounts              int
	ends                int
	starts              int
	readies             int
	frame_done          int
	system_calls        int
	base_calls          int
	normal_scroll_calls int
	host_releases       int
	host_payload_drops  int
	error_drops         int
	callback_drops      int
	callback_prepares   int
	callback_changes    int
	registered          []BenchmarkTarget
	config              BenchmarkConfig
	runs                int
}

__global fixture BenchFixture

fn setup() Context {
	fixture.next_id = 100
	fixture.created = map[u64]ResourceKind{}
	fixture.released = []u64{}
	fixture.core_created = []u64{}
	fixture.core_released = []u64{}
	fixture.seeds = []u64{}
	fixture.rng_states = map[u64]RngState{}
	fixture.plans = map[u64][]treecore.DrawReply{}
	fixture.draws = []RngDraw{}
	fixture.log = []string{}
	fixture.printed = []string{}
	fixture.configs = []treecore.Config{}
	fixture.mutations = []treecore.MutationKind{}
	fixture.mutation_results = []treecore.Mutation{}
	fixture.result_index = 0
	fixture.recolors = []Recolor{}
	fixture.colors = []u64{}
	fixture.moves = []Point{}
	fixture.scroll_positions = []Point{}
	fixture.scroll_deltas = []Point{}
	fixture.resizes = []Size{}
	fixture.offsets = []Point{}
	fixture.notifications = []u64{}
	fixture.frames = 3
	fixture.batches = 2
	fixture.remaining = map[u64]int{}
	fixture.clock = 0
	fixture.stats_enabled = true
	fixture.stats = []AllocationStats{}
	fixture.stat_index = 0
	fixture.features = BuildFeatures{ platform: .linux, x11: true }
	fixture.font = 'Noto Sans Mono'
	fixture.scale = 1
	fixture.quads = []Quad{}
	fixture.stats_lines = false
	fixture.current_size = 100
	fixture.remove_error = false
	fixture.in_timing = false
	fixture.removed = []u64{}
	fixture.refreshes = 0
	fixture.idle_calls = 0
	fixture.focus_moves = 0
	fixture.churn_calls = 0
	fixture.publications = 0
	fixture.mounts = 0
	fixture.ends = 0
	fixture.starts = 0
	fixture.readies = 0
	fixture.frame_done = 0
	fixture.system_calls = 0
	fixture.base_calls = 0
	fixture.normal_scroll_calls = 0
	fixture.host_releases = 0
	fixture.host_payload_drops = 0
	fixture.error_drops = 0
	fixture.callback_drops = 0
	fixture.callback_prepares = 0
	fixture.callback_changes = 0
	fixture.registered = []BenchmarkTarget{}
	fixture.config = BenchmarkConfig{}
	fixture.runs = 0
	mut owner := runtime(TestHost{ payload: 'host payload'.clone() })
	cx := context(&owner)
	owner.drop()
	return cx
}

fn finish(mut cx Context) {
	cx.drop()
	assert fixture.created.len == fixture.released.len
	assert fixture.core_created.len == fixture.core_released.len
	assert fixture.host_releases == 1 && fixture.host_payload_drops == 1
}

fn new_id() u64 {
	fixture.next_id++
	return fixture.next_id
}

fn create(kind ResourceKind) u64 {
	id := new_id()
	fixture.created[id] = kind
	return id
}

fn core_release(id u64) {
	assert id !in fixture.core_released
	fixture.core_released << id
}

fn core_seed(_factory u64, seed u64) !treecore.Native {
	id := new_id()
	fixture.core_created << id
	fixture.seeds << seed
	fixture.rng_states[id] = RngState{ seed: seed }
	return treecore.new_native(id, core_release)
}

fn core_draw(id u64, request treecore.DrawRequest) !treecore.DrawReply {
	state := fixture.rng_states[id]
	fixture.draws << RngDraw{ seed: state.seed, request: request }
	fixture.rng_states[id].index++
	if state.seed in fixture.plans && state.index < fixture.plans[state.seed].len {
		return fixture.plans[state.seed][state.index]
	}
	return match request.kind {
		.random_u64 { treecore.DrawReply{ integer: 42 } }
		.bool { treecore.DrawReply{ boolean: false } }
		.f32_exclusive, .f64_inclusive { treecore.DrawReply{ real: request.low_float } }
		else { treecore.DrawReply{ integer: request.low_u64 } }
	}
}

struct TestHost implements Drop {
mut:
	payload string
}

@[markused]
fn (mut host TestHost) drop() {
	host.payload = ''
	fixture.host_payload_drops++
}

fn (host &TestHost) release_native(kind ResourceKind, id u64) {
	assert id in fixture.created && fixture.created[id] == kind
	assert id !in fixture.released
	fixture.released << id
	fixture.log << 'release:${kind}'
	if kind == .window {
		assert !fixture.in_timing
	}
}

fn (host &TestHost) release_host() { fixture.host_releases++ }

fn (host &TestHost) build_features() BuildFeatures { return fixture.features }

fn (host &TestHost) rng_factory() treecore.RngFactory {
	id := new_id()
	fixture.core_created << id
	return treecore.RngFactory{ owner: treecore.new_native(id, core_release), seed: core_seed, draw: core_draw }
}

fn (host &TestHost) create_window() u64 {
	fixture.log << 'window'
	return create(.window)
}

fn (host &TestHost) create_entity(kind ResourceKind) u64 { return create(kind) }

fn (host &TestHost) remove_window(id u64) ! {
	assert !fixture.in_timing
	fixture.removed << id
	fixture.log << 'remove'
	if fixture.remove_error { return TestError{ message: 'window gone'.clone() } }
}

fn (host &TestHost) refresh(_window u64) {
	fixture.refreshes++
	fixture.log << 'refresh'
}

fn (host &TestHost) run_until_idle() {
	fixture.idle_calls++
	fixture.log << 'idle'
}

fn (host &TestHost) mount(_window u64, _root u64, element Element) {
	fixture.mounts++
	fixture.log << 'mount'
	drop_owned(element)
}

fn (host &TestHost) publish_entity(_entity u64, element Element) {
	fixture.publications++
	drop_owned(element)
}

fn (host &TestHost) tree_new(_window u64, config treecore.Config) u64 {
	fixture.configs << config
	fixture.log << 'tree'
	return create(.tree)
}

fn (host &TestHost) tree_apply_mutation(_tree u64, kind treecore.MutationKind) treecore.Mutation {
	fixture.mutations << kind
	if fixture.result_index < fixture.mutation_results.len {
		result := fixture.mutation_results[fixture.result_index]
		fixture.result_index++
		return result
	}
	return if kind == .insert {
		treecore.Mutation{ kind: .inserted }
	} else if kind == .remove || kind == .remove_leaf {
		treecore.Mutation{ kind: .removed, removed_element_count: 1 }
	} else {
		treecore.Mutation{ kind: .child_color }
	}
}

fn (host &TestHost) tree_random_element_id(_tree u64) ?u64 { return u64(17) }

fn (host &TestHost) tree_alternate_element_color(_tree u64, id u64) { fixture.colors << id }

fn (host &TestHost) tree_churn_element_ids(_tree u64) { fixture.churn_calls++ }

fn (host &TestHost) tree_descendant_count(_tree u64) int { return fixture.current_size }

fn (host &TestHost) tree_recolor_children(_tree u64, count int, locality treecore.ChangeLocality) {
	fixture.recolors << Recolor{ count: count, locality: locality }
}

fn (host &TestHost) notify(id u64) { fixture.notifications << id }

fn (host &TestHost) mouse_move(_window u64, position Point) { fixture.moves << position }

fn (host &TestHost) scroll_event(_window u64, position Point, delta Point) {
	fixture.scroll_positions << position
	fixture.scroll_deltas << delta
}

fn (host &TestHost) focus_next(_window u64) { fixture.focus_moves++ }

fn (host &TestHost) simulate_resize(_window u64, size Size) { fixture.resizes << size }

fn (host &TestHost) scale_factor(_window u64) f32 { return fixture.scale }

fn (host &TestHost) scene_quads(_window u64) []Quad { return fixture.quads.clone() }

fn (host &TestHost) scene_stats(_window u64) SceneStats {
	return SceneStats{ batches: 4, paths: 3, surfaces: 2 }
}

fn (host &TestHost) scene_stats_enabled() bool { return fixture.stats_lines }

fn (host &TestHost) allocation_stats() ?AllocationStats {
	if !fixture.stats_enabled { return none }
	index := fixture.stat_index
	fixture.stat_index++
	if index < fixture.stats.len { return fixture.stats[index] }
	return AllocationStats{ allocations: u64(index * 10), live_bytes: i64(index * 64) }
}

fn (host &TestHost) now_ns() u64 {
	fixture.clock += 1000
	return fixture.clock
}

fn (host &TestHost) print_line(line &string) {
	fixture.printed << line.clone()
	fixture.log << 'print'
}

fn (host &TestHost) renderer_begin(_window u64, _root u64) u64 {
	id := create(.measurement)
	fixture.remaining[id] = fixture.frames
	fixture.in_timing = true
	fixture.log << 'renderer-start'
	return id
}

fn (host &TestHost) renderer_next(id u64) bool {
	if fixture.remaining[id] == 0 { return false }
	fixture.remaining[id]--
	return true
}

fn (host &TestHost) renderer_frame_done(_run u64) { fixture.frame_done++ }

fn (host &TestHost) batched_begin(_label &string) u64 {
	id := create(.measurement)
	fixture.remaining[id] = fixture.batches
	return id
}

fn (host &TestHost) batched_next(id u64) bool {
	if fixture.remaining[id] == 0 { return false }
	fixture.remaining[id]--
	return true
}

fn (host &TestHost) batched_measure_start(_run u64) {
	assert !fixture.in_timing
	fixture.in_timing = true
	fixture.starts++
	fixture.log << 'start'
}

fn (host &TestHost) batched_measure_ready(_run u64) {
	assert fixture.in_timing
	fixture.in_timing = false
	fixture.readies++
	fixture.log << 'ready'
}

fn (host &TestHost) bench_end(_run u64) {
	fixture.ends++
	fixture.in_timing = false
	fixture.log << 'end'
}

fn (host &TestHost) text_system() u64 {
	fixture.system_calls++
	return create(.text_system)
}

fn (host &TestHost) resolve_font_family(_system u64, _family &string) ?string {
	return fixture.font.clone()
}

fn (host &TestHost) new_scroll_handle() u64 {
	fixture.normal_scroll_calls++
	return create(.scroll_handle)
}

fn (host &TestHost) new_uniform_list_handle() u64 { return create(.uniform_list_handle) }

fn (host &TestHost) base_scroll_handle(_list u64) u64 {
	fixture.base_calls++
	return create(.scroll_handle)
}

fn (host &TestHost) set_scroll_offset(_handle u64, offset Point) { fixture.offsets << offset }

fn (host &TestHost) register_suite(config BenchmarkConfig, targets []BenchmarkTarget) {
	fixture.config = config
	fixture.registered = targets
}

fn (host &TestHost) run_suite() { fixture.runs++ }

struct TestError implements IError, Drop {
mut:
	message string
}

fn (value &TestError) msg() string { return value.message.clone() }

fn (value &TestError) code() int { return 17 }

@[markused]
fn (mut value TestError) drop() {
	value.message = ''
	fixture.error_drops++
}

struct Callback implements Drop {
mut:
	payload string
}

fn (mut callback Callback) prepare(_tree &Native, _window &Native, _cx &Context) {
	fixture.callback_prepares++
	fixture.log << 'prepare'
}

fn (mut callback Callback) change(_tree &Native, _window &Native, _cx &Context) {
	fixture.callback_changes++
	fixture.log << 'change'
}

@[markused]
fn (mut callback Callback) drop() {
	callback.payload = ''
	fixture.callback_drops++
}

fn input() TreeInput {
	return TreeInput{ family: 'test', config: treecore.Config{ seed: 5, element_count: 100, topology: .wide, entity_density: 0.25, handler_density: 0.1 } }
}

fn tiny_family() TreeFamily {
	return TreeFamily{ name: 'test', mixed_changes: 3, bounds: treecore.TreeBounds{ topologies: [.wide], element_count: treecore.IntRange{ start: 100, end: 100 }, entity_density: treecore.FloatRange{ start: 0.25, end: 0.25 }, handler_density: treecore.FloatRange{ start: 0.1, end: 0.1 } } }
}

fn test_family_sampling_hash_ranges_and_rng_native_lifetimes() {
	mut cx := setup()
	values := families()
	assert values.len == 5 && values[0].mixed_changes == 192 && values[1].mixed_changes == 16
	assert values[2].bounds.topologies == [treecore.Topology.deep, .narrow] && values[2].mixed_changes == 512
	assert values[3].bounds.element_count.end == 1024 && values[4].bounds.entity_density.start == 0.75
	assert family_name_hash(&values[0].name) == u64(16642968967524131789)
	mut rng := seed_rng(&cx, 8)
	data := values[1].sample(mut rng, &cx)
	assert data.family == 'wide' && data.config.topology == .wide && data.config.element_count == 128
	assert data.config.entity_density == 0.05 && data.config.handler_density == 0.1 && data.config.paths
	assert fixture.seeds == [u64(8), u64(42) ^ family_name_hash(&values[1].name)]
	assert data.str() == 'wide tree: wide, 128 elements, 5% entities, 10% handlers'
	assert changing_share_inputs().len == 35
	shares := changing_share_inputs()
	assert shares[5].str() == 'any-f5-spread' && shares[0].locality_name() == 'local'
	rng.drop()
	finish(mut cx)
}

fn test_native_clone_weak_and_runtime_outlive_context() {
	mut cx := setup()
	mut owner := cx.new_window()
	mut copy := owner.clone()
	mut weak := owner.downgrade()
	id := owner.id()
	assert owner.strong_count() == 2
	cx.drop()
	assert fixture.host_releases == 0
	owner.drop()
	assert id !in fixture.released
	if live := weak.upgrade() {
		mut value := live
		assert value.id() == id
		value.drop()
	} else {
		assert false
	}
	copy.drop()
	assert id in fixture.released && weak.upgrade() == none
	weak.drop()
	finish(mut cx)
}

fn test_prepared_measurement_warmup_interval_stats_and_callback_drop() {
	mut cx := setup()
	fixture.stats_lines = true
	fixture.stats = [AllocationStats{ allocations: 0, live_bytes: 0 },
		AllocationStats{ allocations: 10, live_bytes: 1024 }, AllocationStats{ allocations: 20 },
		AllocationStats{ allocations: 35 }, AllocationStats{ allocations: 60 }]
	data := input()
	measure_prepared('group', &data, mut cx, Callback{ payload: 'closure capture'.clone() })
	assert fixture.callback_prepares == 1 && fixture.callback_changes == 3 && fixture.callback_drops == 1
	assert fixture.refreshes == 1 && fixture.idle_calls == 2 && fixture.frame_done == 3 && fixture.ends == 1
	assert fixture.log.index('prepare') > fixture.log.index('refresh')
	assert cx.reports.summary.len == 1 && cx.reports.summary[0].seeds.len == 1
	assert cx.reports.summary[0].seeds[0].totals == SeedTotals{ elapsed_ns: 2000, iterations: 2, allocations: 40 }
	assert fixture.printed[0].ends_with('window holds 1.0 KB after the first frame')
	assert fixture.printed[1] == 'scene stats group/test: batches=4, paths=3, surfaces=2'
	assert fixture.created.len == fixture.released.len
	finish(mut cx)
}

fn test_summary_aggregation_geometric_mean_unavailable_and_drain() {
	mut cx := setup()
	assert geometric_mean(&[]f64{}) == 1
	values := [1.0, 4.0, 16.0]
	assert math.abs(geometric_mean(&values) - 4) < 1e-12
	negative := [-1.0]
	assert math.abs(geometric_mean(&negative) / 2.2250738585072014e-308 - 1) < 1e-12
	data := input()
	group := 'same'
	record_for_summary(&group, &data, SeedTotals{ elapsed_ns: 1000, iterations: 1, allocations: 4 }, mut cx)
	record_for_summary(&group, &data, SeedTotals{ elapsed_ns: 3000, iterations: 1, allocations: 4 }, mut cx)
	other := TreeInput{ family: data.family.clone(), config: treecore.Config{ ...data.config, seed: 6 } }
	record_for_summary(&group, &other, SeedTotals{ elapsed_ns: 8000, iterations: 1, allocations: 16 }, mut cx)
	assert cx.reports.summary[0].seeds.len == 2
	family_summary(mut cx)
	assert cx.reports.summary.len == 0 && fixture.printed.last().contains('4.0 µs') && fixture.printed.last().ends_with('             8')
	before := fixture.printed.len
	family_summary(mut cx)
	assert fixture.printed.len == before
	record_for_summary(&group, &data, SeedTotals{}, mut cx)
	family_summary(mut cx)
	assert fixture.printed.last().ends_with('unavailable')
	finish(mut cx)
}

fn test_hover_visible_intersections_sort_dedup_and_total_float_order() {
	mut cx := setup()
	fixture.scale = 2
	fixture.quads = [
		Quad{ bounds: Rect{ x: 0, y: 40, width: 20, height: 20 }, content_mask: Rect{ x: -100, y: -100, width: 1000, height: 1000 } },
		Quad{ bounds: Rect{ width: 40, height: 40 }, content_mask: Rect{ x: 8, y: 8, width: 16, height: 16 } },
		Quad{ bounds: Rect{ width: 40, height: 40 }, content_mask: Rect{ x: 8, y: 8, width: 16, height: 16 } },
		Quad{ bounds: Rect{ width: 3, height: 40 }, content_mask: Rect{ width: 40, height: 40 } },
	]
	mut window := cx.new_window()
	assert hover_targets(&window, &cx) == [Point{ x: 8, y: 8 }, Point{ x: 5, y: 25 }]
	assert total_cmp(math.f32_from_bits(u32(0x80000000)), f32(0)) < 0
	assert total_cmp(f32(-2), f32(-1)) < 0
	assert total_cmp(math.f32_from_bits(u32(0x7fc00000)), f32(1)) > 0
	quads := fixture.quads.clone()
	fixture.quads = [Quad{ bounds: Rect{ x: math.f32_from_bits(u32(0x7fc00000)), width: 20, height: 20 }, content_mask: Rect{ width: 40, height: 40 } }]
	nan_targets := hover_targets(&window, &cx)
	assert nan_targets.len == 1 && math.is_nan(f64(nan_targets[0].x))
	fixture.quads = quads
	window.drop()
	fixture.frames = 3
	data := input()
	measure_hover('hover', &data, mut cx)
	assert fixture.moves == [Point{ x: 8, y: 8 }, Point{ x: 5, y: 25 }, Point{ x: 8, y: 8 }]
	finish(mut cx)
}

fn test_tree_entrypoints_forward_all_inputs_and_mutations() {
	mut cx := setup()
	fixture.frames = 2
	fixture.batches = 1
	family := tiny_family()
	for target in benchmark_targets() {
		if target.input_kind != .family { continue }
		rng := seed_rng(&cx, 10)
		dispatch_tree(target.kind, &family, rng, mut cx)
		config := fixture.configs.last()
		if target.group.starts_with('PathlessTree/') {
			assert !config.paths
		}
		if target.group.starts_with('CachedTree/') {
			assert config.cached_views
		}
		if target.kind in [BenchmarkKind.hover, .cached_hover, .mixed, .cached_mixed] {
			assert config.hover_styles
		}
	}
	assert fixture.configs.len == 22
	assert fixture.colors == [u64(17), 17, 17, 17, 17, 17]
	assert fixture.churn_calls == 4
	assert treecore.MutationKind.root_bounds in fixture.mutations && treecore.MutationKind.reorder in fixture.mutations
	assert treecore.MutationKind.insert in fixture.mutations && treecore.MutationKind.remove_leaf in fixture.mutations
	share := ChangingShareInput{ family: family.clone(), share_percent: 1, locality: .spread }
	rng := seed_rng(&cx, 11)
	changing_share(&share, rng, mut cx)
	assert fixture.recolors.last() == Recolor{ count: 1, locality: .spread }
	finish(mut cx)
}

fn test_mixed_weights_size_recovery_and_separate_input_rng() {
	mut cx := setup()
	seed := u64(5)
	main_seed := seed ^ u64(0x6d6978656421)
	fixture.plans[main_seed] = [
		treecore.DrawReply{ integer: 0 },
		treecore.DrawReply{ integer: 2 },
		treecore.DrawReply{ integer: 35 },
		treecore.DrawReply{ integer: 42 },
		treecore.DrawReply{ integer: 46 },
		treecore.DrawReply{ integer: 50 },
		treecore.DrawReply{ integer: 5 },
		treecore.DrawReply{ integer: 55 },
		treecore.DrawReply{ boolean: true },
		treecore.DrawReply{ integer: 55 },
		treecore.DrawReply{ integer: 68 },
		treecore.DrawReply{ integer: 72 },
		treecore.DrawReply{ integer: 80 },
		treecore.DrawReply{ integer: 90 },
		treecore.DrawReply{ integer: 94 },
		treecore.DrawReply{ integer: 96 },
		treecore.DrawReply{ integer: 99 },
	]
	fixture.mutation_results = [treecore.Mutation{ kind: .child_color },
		treecore.Mutation{ kind: .child_color }, treecore.Mutation{ kind: .child_color },
		treecore.Mutation{ kind: .child_color }, treecore.Mutation{ kind: .child_color },
		treecore.Mutation{ kind: .removed, removed_element_count: 1000 },
		treecore.Mutation{ kind: .inserted }, treecore.Mutation{ kind: .reordered }]
	mut window := cx.new_window()
	mut tree := cx.new_tree(&window, input().config)
	mut workload := new_mixed_workload(seed, 100, false, &cx)
	mut resize := ?Size(none)
	for _ in 0 .. 14 { if size := workload.change(&tree, &window, &cx) { resize = size } }
	assert fixture.mutations == [treecore.MutationKind.child_border, .child_bounds, .child_clipping,
		.child_visibility, .root_visibility, .remove, .insert, .reorder]
	assert workload.size == 1 && fixture.recolors == [Recolor{ count: 1, locality: .spread }]
	assert fixture.moves.len == 1 && fixture.scroll_deltas == [Point{ x: -160, y: 0 }] && fixture.focus_moves == 1
	assert resize == ?Size(Size{ width: 480, height: 360 }) && fixture.notifications.len == 1
	mut main_draws := 0
	mut input_draws := 0
	for draw in fixture.draws { if draw.seed == main_seed { main_draws++ } else { input_draws++ } }
	assert main_draws == 17 && input_draws == 8
	assert fixture.draws[0].request.kind == .i32_exclusive && fixture.draws[0].request.high_u64 == 100
	assert fixture.draws[1].request.kind == .usize_exclusive && fixture.draws[6].request.kind == .usize_exclusive
	workload.drop()
	mut cached := new_mixed_workload(9, 100, true, &cx)
	assert cached.root_kinds.len == 5 && treecore.MutationKind.root_visibility !in cached.root_kinds
	cached.drop()
	tree.drop()
	window.drop()
	finish(mut cx)
}

fn test_mixed_batched_setup_and_teardown_outside_timing() {
	mut cx := setup()
	family := tiny_family()
	data := input()
	measure_mixed(&family, &data, true, mut cx)
	assert fixture.starts == 2 && fixture.readies == 2 && fixture.removed.len == 2 && fixture.ends == 1
	assert fixture.idle_calls == 10 && fixture.mutations.len == 6
	assert fixture.configs[0].cached_views && fixture.configs[0].hover_styles && fixture.configs[0].animation_density == 0.15
	assert fixture.configs[0] == fixture.configs[1]
	assert fixture.seeds == [u64(5) ^ u64(0x6d6978656421), u64(5) ^ u64(0x696e70757473),
		u64(5) ^ u64(0x6d6978656421), u64(5) ^ u64(0x696e70757473)]
	assert cx.reports.summary.len == 0
	finish(mut cx)
}

fn test_text_render_values_two_updates_and_retained_children() {
	mut cx := setup()
	mut rendered := TextPanel{ index: 4, value: 23 }.render()
	assert rendered.id == 'text-panel' && rendered.integer_id == ?u64(4)
	assert rendered.children.len == 64 && rendered.children[0].children[0].text == 'Metric 00: 000023'
	assert rendered.style.width == ?f32(220) && rendered.style.height == ?f32(192) && rendered.style.overflow_hidden
	rendered.drop()
	mut root := new_text_panel_root(1, 'monospace', &cx)
	root.update_two(&cx)
	assert root.panel_value(0) == 2
	mut view := root.render()
	panel_id := root.panels[0].native.id()
	root.drop()
	assert panel_id !in fixture.released
	view.drop()
	assert panel_id in fixture.released
	measure_text_panel_updates(8, 'monospace', mut cx)
	assert fixture.removed.len == 1 && fixture.refreshes == 1 && fixture.frame_done == 3
	finish(mut cx)
}

fn test_churn_replacement_snapshot_ownership_and_render_shapes() {
	mut cx := setup()
	mut root := new_churn_root(.replace, &cx)
	mut old := root.render()
	first := root.panels[0].native.id()
	untouched := root.panels[8].native.id()
	root.advance(&cx)
	assert root.frame == 1 && root.panels[0].native.id() != first && root.panels[8].native.id() == untouched
	assert first !in fixture.released
	old.drop()
	assert first in fixture.released
	root.drop()
	mut remount := new_churn_root(.remount, &cx)
	assert remount.visible_panels() == 96
	remount.advance(&cx)
	assert remount.visible_panels() == 48
	remount.advance(&cx)
	assert remount.visible_panels() == 96
	remount.drop()
	mut panel := ChurnPanel{ index: 3, frame: 9, workload: .id }.render()
	assert panel.integer_id == ?u64(867) && panel.children.len == 65 && panel.children[0].children[0].text == 'Metric 00: 000000'
	panel.drop()
	mut checkpoint := ChurnPanel{ index: 3, frame: 10, workload: .id }.render()
	assert checkpoint.children.len == 56
	checkpoint.drop()
	finish(mut cx)
}

fn test_first_population_description_once_and_guard_error_payload_release() {
	mut cx := setup()
	first_populated_text_panels(1, mut cx)
	assert fixture.removed.len == 3 && fixture.starts == 2 && fixture.readies == 2 && fixture.system_calls == 1
	assert cx.reports.described_first_populated == [1]
	printed := fixture.printed.len
	first_populated_text_panels(1, mut cx)
	assert fixture.removed.len == 5 && fixture.printed.len == printed
	mut window := cx.new_window()
	mut populated := populate(&window, &cx, 1)
	fixture.remove_error = true
	populated.drop()
	populated.drop()
	assert fixture.error_drops == 1 && fixture.printed.last() == 'failed to remove populated window: window gone'
	window.drop()
	finish(mut cx)
}

fn test_platform_font_gates_and_native_font_system_release() {
	mut cx := setup()
	fixture.features = BuildFeatures{ platform: .linux }
	assert !text_shaping_available(&cx) && text_panel_counts(&cx).len == 0 && churn_workloads(&cx).len == 0 && scroll_workloads(&cx).len == 0
	fixture.features = BuildFeatures{ platform: .windows, x11: true }
	assert !text_shaping_available(&cx)
	fixture.features = BuildFeatures{ platform: .macos }
	assert !text_shaping_available(&cx)
	fixture.features = BuildFeatures{ platform: .macos, font_kit: true }
	fixture.font = 'Menlo'
	assert text_shaping_available(&cx) && text_panel_counts(&cx) == [8, 32, 96]
	assert installed_font(fixture.features) == 'Menlo'
	check_installed_font(&cx) or { panic(err) }
	fixture.font = 'fallback'
	mut rejected := false
	check_installed_font(&cx) or {
		assert err.msg().contains('Menlo')
		drop_owned(err)
		rejected = true
	}
	assert rejected && fixture.system_calls == 2
	finish(mut cx)
}

fn test_scroll_virtual_range_boundaries_handles_and_warmup() {
	mut cx := setup()
	mut pane := new_scroll_pane(.virtual, &cx)
	assert fixture.base_calls == 1 && fixture.normal_scroll_calls == 0
	mut rendered := pane.render()
	assert rendered.children.len == 1 && rendered.children[0].row_count == 5000
	mut rows := rendered.children[0].virtual_rows(20, 22)
	assert rows.len == 2 && rows[0].children[0].children[0].text == '   20' && rows[1].children[2].children[0].text == 'line_21'
	for rows.len > 0 {
		mut row := rows.pop()
		row.drop()
	}
	rows = []Element{}
	pane.advance(&cx)
	assert pane.distance == 612
	pane.distance = 6000
	pane.advance(&cx)
	assert pane.distance == 5988 && pane.direction == -1
	pane.distance = 600
	pane.advance(&cx)
	assert pane.distance == 612 && pane.direction == 1
	list_id := pane.list_handle.id()
	pane.drop()
	assert list_id !in fixture.released
	rendered.drop()
	assert list_id in fixture.released
	before := fixture.offsets.len
	scroll(.virtual, mut cx)
	assert fixture.offsets.len - before == 11 && fixture.idle_calls == 9 && fixture.removed.len == 1
	mut nested := new_scroll_pane(.nested, &cx)
	mut root := new_scroll_root(&nested, &cx)
	mut layout := root.render()
	assert layout.children.len == 2 && layout.children[0].children.len == 2 && layout.children[1].style.height == ?f32(28)
	layout.drop()
	root.drop()
	nested.drop()
	finish(mut cx)
}

fn test_heap_checkpoint_report_is_bounded_and_once_per_workload() {
	mut cx := setup()
	fixture.stats_enabled = false
	report_churn_heap(.remount, mut cx)
	assert fixture.idle_calls == 502 && fixture.removed.len == 1 && fixture.printed.len == 4
	assert fixture.printed[0].contains('frame 0') && fixture.printed[1].contains('frame 50') && fixture.printed[2].contains('frame 200') && fixture.printed[3].contains('frame 500')
	assert fixture.printed[3].ends_with('heap unavailable')
	created := fixture.created.len
	report_churn_heap(.remount, mut cx)
	assert fixture.created.len == created && fixture.printed.len == 4
	finish(mut cx)
}

fn test_benchmark_registration_order_configuration_and_native_dispatch() {
	mut cx := setup()
	bench_main(&cx)
	assert fixture.registered.len == 29 && fixture.registered[0].kind == .full_refresh && fixture.registered.last().kind == .family_summary
	assert fixture.config.warm_up_ms == 500 && fixture.config.measurement_ms == 1000 && fixture.config.sample_size == 20
	assert fixture.registered[22].seed_iterations == ?int(1) && fixture.registered[27].fps == ?int(360)
	assert fixture.runs == 1
	finish(mut cx)
}

fn core_create(_owner u64, _kind treecore.ResourceKind, _id u64, _count int) !treecore.Native {
	id := new_id()
	fixture.core_created << id
	return treecore.new_native(id, core_release)
}

fn core_call(_owner u64, _request treecore.HostRequest) !treecore.HostReply {
	return treecore.HostReply{ layout_id: 1 }
}

fn test_sibling_renderer_copies_styles_without_consuming_snapshot() {
	mut cx := setup()
	factory := cx.host().rng_factory()
	host_id := new_id()
	fixture.core_created << host_id
	host := treecore.Host{ owner: treecore.new_native(host_id, core_release), create: core_create, call: core_call }
	snapshot := treecore.Snapshot{
		root:            treecore.ElementStyle{ width: 123, height: 456, vertical: true, visible: true, rich: treecore.RichLayout{ flex_grow: 2 } }
		roots:           [u64(7)]
		nodes:           [treecore.Node{ id: 7, style: treecore.ElementStyle{ width: 77, height: 33, visible: true, rich: treecore.RichLayout{ flex_grow: 3, grid: treecore.Pair16{ first: 2, second: 3 } } } }]
		next_element_id: 8
	}
	tree := treecore.tree_from_snapshot(snapshot, &factory, &host)
	before := treecore.tree_snapshot(&tree)
	plan := treecore.tree_render(&tree)
	after := treecore.tree_snapshot(&tree)
	assert treecore.snapshot_equal(&before, &after)
	assert (plan.elements[0].layout.width or { panic('root width') }).value == 123
	assert (plan.elements[0].layout.height or { panic('root height') }).value == 456
	mut found := false
	for i in 0 .. plan.elements.len {
		if width := plan.elements[i].layout.width {
			if plan.elements[i].node_id == 7 && width.value == 77 {
				assert (plan.elements[i].layout.height or { panic('child height') }).value == 33
				assert plan.elements[i].layout.flex_grow == ?f32(3)
				assert plan.elements[i].layout.grid == ?treecore.Pair16(treecore.Pair16{ first: 2, second: 3 })
				found = true
			}
		}
	}
	assert found
	drop_owned(plan)
	drop_owned(before)
	drop_owned(after)
	drop_owned(tree)
	drop_owned(factory)
	drop_owned(host)
	finish(mut cx)
}
