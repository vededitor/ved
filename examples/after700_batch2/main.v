// Combined ownership controls for the seven available after-700 sources.
module main

import modules.foundation.deriverefineable
import tooling.editorrenderbench
import modules.platform.ios.iosplatform
import modules.sandbox.linuxseccomp
import tooling.maplookuplint
import modules.platform.common.primitivesbench
import sync.arc
import modules.gpui.visualtestcontext

fn static_release(_ u64) {}

fn check_iosplatform() {
	mut owner := iosplatform.native_resource(17, unsafe { iosplatform.static_release(static_release) })
	mut retained := owner.clone()
	mut weak := owner.downgrade()
	assert owner.payload().identity() == 17
	owner.drop()
	assert retained.payload().identity() == 17
	retained.drop()
	assert weak.upgrade() == none
	weak.drop()
	mut task := iosplatform.ready_task(iosplatform.TaskResult{paths_present: true, paths: ['/tmp/selected']})
	result := task.try_receive() or { panic('ready task remained pending') }
	assert result.paths_present && result.paths == ['/tmp/selected']
	task.drop()
	layout := iosplatform.IosKeyboardLayout{}
	assert layout.id() == 'ios-default'
}

fn complete_future(capture &visualtestcontext.Resource) visualtestcontext.Resource { return capture.clone() }
fn is_test_mode(app &visualtestcontext.App) bool { return app.mode == .test }
fn set_test_mode(mut app visualtestcontext.App) int { app.mode = .test; return 23 }

fn check_visualtestcontext() {
	mut cell := visualtestcontext.app_cell(visualtestcontext.App{
		native: visualtestcontext.native_resource(1, unsafe { visualtestcontext.static_release(static_release) })
	})
	mut retained := cell.clone()
	assert cell.update[int](set_test_mode) == 23
	assert retained.read[bool](is_test_mode)
	assert cell.borrow_count() == 0
	cell.drop()
	retained.drop()
	future := visualtestcontext.Future{
		capture: visualtestcontext.native_resource(9, unsafe { visualtestcontext.static_release(static_release) })
		dispatch: unsafe { visualtestcontext.future_dispatch(complete_future) }
	}
	mut result := future.execute()
	mut weak := result.downgrade()
	assert result.payload().identity() == 9
	result.drop()
	assert weak.upgrade() == none
	weak.drop()
}

struct FilterBackend {}
fn (_ FilterBackend) no_new_privs() linuxseccomp.NativeResult { return linuxseccomp.NativeResult{} }
fn (_ FilterBackend) install_filter(_ &[]linuxseccomp.Instruction, _ u16, _ u64) linuxseccomp.NativeResult {
	return linuxseccomp.NativeResult{value: 42}
}
fn (_ FilterBackend) close_descriptor(_ int) {}

fn check_linuxseccomp() {
	program := linuxseccomp.build_filter(.x86_64)
	arm_program := linuxseccomp.build_filter(.aarch64)
	assert program.instructions.len > 0 && arm_program.instructions.len > 0
	backend := unsafe { linuxseccomp.new_installer(FilterBackend{}) }
	listener := linuxseccomp.install(&program, backend.clone()) or { panic(err) }
	assert listener.raw_fd() == 42
	assert linuxseccomp.into_raw_fd(listener) == 42
	assert backend.strong_count() == 1
}

fn check_deriverefineable() {
	mut first := deriverefineable.some(arc.new('shared'.to_owned()))
	second := first.clone()
	assert (second.get() or { panic('missing') }).strong_count() == 2
	moved := first.take() or { panic('missing') }
	assert first.is_none() && moved.strong_count() == 2
	drop_owned(moved)
	assert (second.get() or { panic('missing') }).strong_count() == 1
	generation := deriverefineable.derive_refineable(deriverefineable.DeriveInput{
		name: 'State'
		fields: [deriverefineable.Field{name: 'n', typ: deriverefineable.named_type('int')}]
	}) or { panic(err) }
	source := generation.v_source(&deriverefineable.BuiltinBackend{}) or { panic(err) }
	assert generation.refinement_name == 'StateRefinement'
	assert source.contains('state_from_refinement')
}

struct BenchmarkRelease implements Owned, Drop {
mut:
	count arc.Atomic[int]
}
fn (value &BenchmarkRelease) release() { value.count.add(1) }
fn (mut value BenchmarkRelease) drop() { value.count.drop() }

fn check_editorrenderbench() {
	file := editorrenderbench.bench_file('src/owned.rs'.to_owned())
	retained := file.clone()
	assert arc.ptr_eq(file.path(), retained.path())
	assert *file.file_name() == 'owned.rs'
	counter := arc.new_atomic(0)
	mut first := unsafe { editorrenderbench.native(42, BenchmarkRelease{count: counter.clone()}) }
	mut second := first.clone()
	first.drop()
	assert second.id() == 42 && counter.load() == 0
	second.drop()
	assert counter.load() == 1
	assert editorrenderbench.indented_code_text(20).count('\n') == 22
}

fn check_maplookuplint() {
	mut values := map[string]u64{}
	mut key := 'retained'.repeat(4)
	expected := key.clone()
	maplookuplint.insert_key_to_owned(mut values, &key)
	key = 'replacement'.to_owned()
	maplookuplint.hash_map_get_mut(mut values, maplookuplint.owned_key(expected.clone()))
	assert values[expected] == 2 && key == 'replacement'
	mut bytes := [u8(0), 255, 17]
	mut binary := maplookuplint.BytesMap{}
	maplookuplint.insert_key_to_vec(mut binary, &bytes)
	bytes[0] = 1
	original := [u8(0), 255, 17]
	assert binary.get(&original) or { 0 } == 1
	assert binary.get(&bytes) == none
}

struct FixedGeometry {}
fn (mut fixture FixedGeometry) new_rng(_ u64) primitivesbench.RandomSource {
	panic('random adapter is not needed by this fixed-geometry control')
}
fn (mut fixture FixedGeometry) build_path(_ primitivesbench.Path) ?primitivesbench.Path {
	panic('native path preparation is not needed by this fixed-geometry control')
}
fn (mut fixture FixedGeometry) prepare_path(_ primitivesbench.Path, _ f32, _ primitivesbench.Bounds, _ primitivesbench.Color) primitivesbench.PaintedPath {
	panic('native path preparation is not needed by this fixed-geometry control')
}

fn check_primitivesbench() {
	mut fixture := unsafe { primitivesbench.fixture_services(FixedGeometry{}) }
	case := primitivesbench.Case{pattern: primitivesbench.Pattern{kind: .grid}, count: 4}
	assert case.str() == 'grid-4'
	rectangles := primitivesbench.rectangles(&case, 100, mut fixture)
	view := primitivesbench.new_ordering_view(rectangles.clone())
	canvas := view.render()
	assert rectangles.strong_count() == 3
	assert arc.ptr_eq(&rectangles, &canvas.rectangles)
	assert canvas.rectangles.get().items.len == 4
	assert canvas.rectangles.get().items[0].bounds.size.width == 20
	weak := rectangles.downgrade()
	drop_owned(canvas)
	drop_owned(view)
	drop_owned(rectangles)
	assert weak.upgrade() == none
	tile := primitivesbench.glyph_tile(5)
	assert tile.texture_id.index == 2 && tile.tile_id == 5
	assert primitivesbench.scene_content_mask().size.width == 1024
}

fn main() {
	check_deriverefineable()
	check_iosplatform()
	check_linuxseccomp()
	check_primitivesbench()
	check_visualtestcontext()
	check_maplookuplint()
	check_editorrenderbench()
	println('All seven selected after-700 ownership controls passed.')
}
