// vtest vflags: -ownership
module gpuiimagecache

import sync.arc

// Test native handles encode heap addresses exactly like an FFI handle table.
// Every allocation is reclaimed after its release callback has been observed.
@[heap]
struct TestNative {
mut:
	stage int
	starts int
	releases int
	cancellations int
	image_drops int
	context_releases int
	subscribers []u64
	unloads []string
}
@[heap]
struct NativeImage { store &TestNative }
@[heap]
struct NativeLoad {
	store &TestNative
	name string
mut:
	image arc.Arc[RenderImage]
}
fn image_release(id u64) {
	record := unsafe { &NativeImage(voidptr(id)) }
	mut store := unsafe { record.store }
	store.image_drops++
	unsafe { free(record) }
}
fn context_release(id u64) { mut store := unsafe { &TestNative(voidptr(id)) }; store.context_releases++ }
fn native_start(id u64, source Resource) CachedLoad {
	mut store := unsafe { &TestNative(voidptr(id)) }
	store.starts++
	image := &NativeImage{store: store}
	load := &NativeLoad{store: store, name: source.value.clone(), image: arc.new(RenderImage{id: u64(voidptr(image)), release: image_release})}
	drop_owned(source)
	return CachedLoad{id: u64(voidptr(load)), get_result: native_get, use_result: native_use, release: native_release}
}
fn native_get(id u64) ?ImageResult {
	load := unsafe { &NativeLoad(voidptr(id)) }
	if load.name == 'bad' { return ImageFailure{message: 'decode failed'} }
	if load.store.stage == 0 { return none }
	return LoadedImage{image: load.image.clone()}
}
fn native_use(id u64, view u64) ?ImageResult {
	load := unsafe { &NativeLoad(voidptr(id)) }
	mut store := unsafe { load.store }
	store.subscribers << view
	return native_get(id)
}
fn native_release(id u64) {
	mut load := unsafe { &NativeLoad(voidptr(id)) }
	mut store := unsafe { load.store }
	store.releases++
	if store.stage == 0 && load.name != 'bad' { store.cancellations++ }
	load.image.drop()
	unsafe { load.name.free(); free(load) }
}
fn native_unload(id u64, image &arc.Arc[RenderImage], window ?u64) {
	mut store := unsafe { &TestNative(voidptr(id)) }
	assert image.strong_count() >= 1
	if window_id := window { store.unloads << 'window:${window_id}' } else { store.unloads << 'all' }
}
fn native_hash(source &Resource) u64 {
	if source.kind == 'collision' { return 1 }
	mut value := u64(5381)
	for byte in source.value { value = value * 33 + byte }
	return value
}
fn make_app(store &TestNative) ImageApp {
	return image_app(AppApi{context: u64(voidptr(store)), start_load: native_start, drop_image: native_unload, hash_source: native_hash, release: context_release})
}
fn free_store(mut store TestNative) {
	store.subscribers.clear(); store.unloads.clear()
	unsafe { store.subscribers.free(); store.unloads.free(); free(store) }
}
fn is_loaded(result &ImageResult) bool { return result is LoadedImage }

fn test_pending_load_is_cached_subscribed_and_cancelled_on_clear() {
	mut store := &TestNative{}
	mut app := make_app(store)
	mut window := new_window(42, 7, app.clone())
	mut cache := new_retain_all(app.clone())
	source := Resource{value: 'pending'}
	assert cache.load(&source, &window) == none
	assert cache.load(&source, &window) == none
	assert cache.len() == 1 && store.starts == 1
	assert store.subscribers == [u64(7), 7]
	cache.clear(&window)
	assert cache.is_empty() && store.cancellations == 1
	assert store.unloads.len == 0 && store.releases == 1
	cache.drop(); window.drop(); app.drop()
	assert store.context_releases == 1 && store.image_drops == 1
	free_store(mut store)
}

fn test_loaded_removal_and_final_owner_unload_before_release() {
	mut store := &TestNative{stage: 1}
	mut app := make_app(store)
	mut window := new_window(42, 7, app.clone())
	mut cache := new_retain_all(app.clone())
	source := Resource{value: 'ready'}
	result := cache.load(&source, &window) or { panic('missing image') }
	assert is_loaded(&result)
	drop_owned(result)
	assert cache.str() == 'HashMapImageCache { num_images: 1 }'
	cache.remove(&source, &window)
	assert cache.is_empty() && store.unloads == ['window:42']
	assert store.releases == 1
	assert store.image_drops == 1
	second := cache.load(&source, &window) or { panic('missing image') }
	drop_owned(second)
	mut other := cache.clone()
	cache.drop()
	assert store.releases == 1
	other.drop()
	assert store.unloads == ['window:42', 'all']
	assert store.releases == 2 && store.image_drops == 2
	window.drop(); app.drop()
	assert store.context_releases == 1
	free_store(mut store)
}

fn test_errors_hash_collisions_and_get_without_subscribing() {
	mut store := &TestNative{stage: 1}
	mut app := make_app(store)
	mut window := new_window(1, 9, app.clone())
	mut item := new_image_cache_item(&Resource{value: 'bad'}, &app)
	result := item.get() or { panic('missing failure') }
	assert result is ImageFailure
	assert item.str().contains('decode failed')
	assert store.subscribers.len == 0
	drop_owned(result)
	item.drop()
	mut cache := new_retain_all(app.clone())
	first := Resource{kind: 'collision', value: 'one'}
	second := Resource{kind: 'collision', value: 'two'}
	first_result := cache.load(&first, &window) or { panic('missing image') }
	second_result := cache.load(&second, &window) or { panic('missing image') }
	assert cache.len() == 1 && store.starts == 2
	drop_owned(first_result); drop_owned(second_result)
	cache.clear(&window)
	assert store.unloads == ['window:1']
	cache.drop(); window.drop(); app.drop()
	free_store(mut store)
}

struct TestElements { mut: phases []string prepaint_outside bool }
fn (mut backend TestElements) request_element_layout(element &Element, mut window Window) int {
	backend.phases << 'layout:${element.id}'
	mut cache := window.active_cache() or { panic('missing cache') }
	defer { cache.drop() }
	if source := element.resource { result := cache.load(&source, &window); drop_owned(result) }
	return backend.phases.len
}
fn (mut backend TestElements) request_layout(style &Style, children &[]int, mut window Window) int {
	assert style.values['gap'] == 3
	assert children.len == 2
	return 100
}
fn (mut backend TestElements) prepaint(element &Element, mut window Window) {
	backend.phases << 'prepaint:${element.id}'
	backend.prepaint_outside = window.active_cache() == none
}
fn (mut backend TestElements) paint(element &Element, mut window Window) {
	backend.phases << 'paint:${element.id}'
	mut cache := window.active_cache() or { panic('missing cache') }
	defer { cache.drop() }
	if source := element.resource { result := cache.load(&source, &window); drop_owned(result) }
}
fn test_element_layout_and_paint_scopes_and_persistent_provider() {
	mut store := &TestNative{}
	mut app := make_app(store)
	mut window := new_window(42, 9, app.clone())
	mut element := image_cache(retain_all('images'.to_owned()))
	element.extend([Element{id: 'one', resource: Resource{value: 'same'}}, Element{id: 'two', resource: Resource{value: 'same'}}])
	element.style().values['gap'] = 3
	assert element.id() == none && element.source_location() == none
	mut backend := TestElements{}
	layout := element.request_layout(mut window, mut backend)
	assert layout.layout_id == 100 && layout.children == [1, 2]
	assert window.active_cache() == none
	element.prepaint(mut window, mut backend)
	assert backend.prepaint_outside
	element.paint(mut window, mut backend)
	assert window.active_cache() == none
	assert backend.phases == ['layout:one', 'layout:two', 'prepaint:one', 'prepaint:two', 'paint:one', 'paint:two']
	assert store.starts == 1
	element.drop(); window.drop(); app.drop()
	assert store.releases == 1
	assert store.context_releases == 1
	free_store(mut store)
}

struct CustomCache implements Owned, Drop { marker int }
fn (mut cache CustomCache) drop() {}
fn (mut cache CustomCache) load(source &Resource, window &Window) ?ImageResult {
	return ImageFailure{message: '${cache.marker}:${source.value}:${window.current_view}'}
}
fn test_type_erasure_accepts_another_cache_implementation() {
	mut store := &TestNative{}
	mut app := make_app(store)
	mut window := new_window(1, 8, app.clone())
	mut erased := any_image_cache(CustomCache{marker: 17})
	mut cloned := erased.clone()
	result := cloned.load(&Resource{value: 'resource'}, &window) or { panic('missing custom result') }
	if result is ImageFailure { assert result.message == '17:resource:8' } else { assert false }
	drop_owned(result)
	erased.drop(); cloned.drop(); window.drop(); app.drop()
	free_store(mut store)
}
