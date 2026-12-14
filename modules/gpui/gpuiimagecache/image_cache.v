// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/gpui/src/elements/image_cache.rs at 1ee5d079.
module gpuiimagecache

import sync.arc

pub struct Resource implements IClone { pub: kind string value string bytes []u8 }
pub struct RenderImage implements Drop {
mut:
	disposed bool
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut image RenderImage) drop() {
	if image.disposed { return }; image.disposed = true; image.release(image.id)
}
pub struct ImageFailure implements IClone { pub: message string }
pub struct LoadedImage { pub: image arc.Arc[RenderImage] }
pub type ImageResult = ImageFailure | LoadedImage

// CachedLoad is the typed sibling asset-cache boundary. Its native owner keeps
// the future/result alive; release cancels a pending load and releases its result.
pub struct CachedLoad implements Drop {
mut:
	disposed bool
pub:
	id u64
	get_result fn (u64) ?ImageResult @[required]
	use_result fn (u64, u64) ?ImageResult @[required]
	release fn (u64) @[required]
}
@[markused]
pub fn (mut load CachedLoad) drop() {
	if load.disposed { return }; load.disposed = true; load.release(load.id)
}

pub struct AppApi implements Drop {
mut:
	disposed bool
pub:
	context u64
	start_load fn (u64, Resource) CachedLoad @[required]
	drop_image fn (u64, &arc.Arc[RenderImage], ?u64) @[required]
	hash_source fn (&Resource) u64 @[required]
	release fn (u64) @[required]
}
@[markused]
pub fn (mut api AppApi) drop() {
	if api.disposed { return }; api.disposed = true; api.release(api.context)
}
pub struct ImageApp implements IClone, Drop {
	api arc.Arc[AppApi]
mut:
	disposed bool
}
pub fn image_app(api AppApi) ImageApp { return ImageApp{api: arc.new(api)} }
pub fn (app &ImageApp) clone() ImageApp { return ImageApp{api: app.api.clone()} }
@[markused]
pub fn (mut app ImageApp) drop() {
	if app.disposed { return }; app.disposed = true; app.api.drop()
}

pub struct ImageCacheItem implements Drop {
	load CachedLoad
mut:
	disposed bool
}
pub fn new_image_cache_item(source &Resource, app &ImageApp) ImageCacheItem {
	api := app.api.get()
	return ImageCacheItem{load: api.start_load(api.context, source.clone())}
}
pub fn (item &ImageCacheItem) get() ?ImageResult { return item.load.get_result(item.load.id) }
pub fn (item &ImageCacheItem) use_image(window &Window) ?ImageResult {
	return item.load.use_result(item.load.id, window.current_view)
}
pub fn (item &ImageCacheItem) str() string {
	if result := item.get() {
		text := match result { LoadedImage { 'ImageCacheItem { result: Ok(${result.image.get().id}) }' } ImageFailure { 'ImageCacheItem { result: Err(${result.message}) }' } }
		drop_owned(result)
		return text
	}
	return 'ImageCacheItem { result: None }'
}
@[markused]
pub fn (mut item ImageCacheItem) drop() {
	if item.disposed { return }; item.disposed = true; item.load.drop()
}

struct CacheEntry { hash u64 mut: item ImageCacheItem }
@[heap]
struct CacheData implements Drop {
	app ImageApp
mut:
	entries []CacheEntry
	disposed bool
}
fn (mut data CacheData) release_entry(index int, window ?u64) {
	if result := data.entries[index].item.get() {
		if result is LoadedImage {
			api := data.app.api.get()
			api.drop_image(api.context, &result.image, window)
		}
		drop_owned(result)
	}
	data.entries[index].item.drop()
}
fn (mut data CacheData) clear(window ?u64) {
	for index in 0 .. data.entries.len { data.release_entry(index, window) }
	data.entries.clear()
}
fn (mut data CacheData) drop() {
	if data.disposed { return }; data.disposed = true
	data.clear(none)
	// clear released every unique entry; only the empty backing allocation
	// remains and is released here without copying non-cloneable load handles.
	unsafe { data.entries.free() }
	data.app.drop()
}
struct CacheOwner implements Drop { mut: data &CacheData }
@[markused]
fn (mut owner CacheOwner) drop() {
	if isnil(owner.data) { return }
	owner.data.drop()
	unsafe { free(owner.data) }
	owner.data = unsafe { nil }
}

pub struct RetainAllImageCache implements IClone, Drop {
	owner arc.Arc[CacheOwner]
mut:
	disposed bool
}
pub fn new_retain_all(app ImageApp) RetainAllImageCache {
	return RetainAllImageCache{owner: arc.new(CacheOwner{data: &CacheData{app: app}})}
}
pub fn (cache &RetainAllImageCache) clone() RetainAllImageCache {
	return RetainAllImageCache{owner: cache.owner.clone()}
}
@[markused]
pub fn (mut cache RetainAllImageCache) drop() {
	if cache.disposed { return }; cache.disposed = true; cache.owner.drop()
}
pub fn (cache &RetainAllImageCache) str() string { return 'HashMapImageCache { num_images: ${cache.len()} }' }
pub fn (cache &RetainAllImageCache) len() int { return cache.owner.get().data.entries.len }
pub fn (cache &RetainAllImageCache) is_empty() bool { return cache.len() == 0 }
pub fn (cache &RetainAllImageCache) load(source &Resource, window &Window) ?ImageResult {
	// GPUI entity updates serialize access on the UI thread. The owning Arc
	// retains this cell; no pointer or mutable borrow escapes this operation.
	mut data := unsafe { cache.owner.get().data }
	api := data.app.api.get()
	hash := api.hash_source(source)
	for index in 0 .. data.entries.len {
		if data.entries[index].hash == hash { return data.entries[index].item.use_image(window) }
	}
	data.entries << CacheEntry{hash: hash, item: new_image_cache_item(source, &data.app)}
	return data.entries[data.entries.len - 1].item.use_image(window)
}
pub fn (cache &RetainAllImageCache) clear(window &Window) {
	mut data := unsafe { cache.owner.get().data }
	data.clear(window.id)
}
pub fn (cache &RetainAllImageCache) remove(source &Resource, window &Window) {
	mut data := unsafe { cache.owner.get().data }
	hash := data.app.api.get().hash_source(source)
	for index in 0 .. data.entries.len {
		if data.entries[index].hash == hash {
			data.release_entry(index, window.id)
			data.entries.delete(index)
			return
		}
	}
}

// Dynamic dispatch owns the exact concrete cache value; erasure never stores
// a borrowed stack pointer. The release function is paired at construction.
@[heap]
struct CacheContext[T] { mut: value T }
struct ErasedCache implements Drop {
mut:
	context voidptr
	load fn (voidptr, &Resource, &Window) ?ImageResult @[required]
	release fn (voidptr) @[required]
}
@[markused]
fn (mut erased ErasedCache) drop() {
	if isnil(erased.context) { return }
	erased.release(erased.context)
	erased.context = unsafe { nil }
}
fn release_cache_context[T](context voidptr) {
	mut holder := unsafe { &CacheContext[T](context) }
	holder.value.drop()
	unsafe { free(holder) }
}
pub fn any_cache_load[T](context voidptr, source &Resource, window &Window) ?ImageResult {
	mut holder := unsafe { &CacheContext[T](context) }
	return holder.value.load(source, window)
}
pub struct AnyImageCache implements IClone, Drop {
	cache arc.Arc[ErasedCache]
mut:
	disposed bool
}
pub fn any_image_cache[T](cache T) AnyImageCache {
	context := &CacheContext[T]{value: cache}
	return AnyImageCache{cache: arc.new(ErasedCache{context: context, load: any_cache_load[T], release: release_cache_context[T]})}
}
pub fn (cache &AnyImageCache) clone() AnyImageCache { return AnyImageCache{cache: cache.cache.clone()} }
@[markused]
pub fn (mut cache AnyImageCache) drop() {
	if cache.disposed { return }; cache.disposed = true; cache.cache.drop()
}
pub fn (cache &AnyImageCache) load(source &Resource, window &Window) ?ImageResult {
	erased := cache.cache.get()
	return erased.load(erased.context, source, window)
}

pub struct Window implements Drop {
pub:
	id u64
	current_view u64
mut:
	app ImageApp
	active ?AnyImageCache
	states map[string]AnyImageCache
	disposed bool
}
pub fn new_window(id u64, view u64, app ImageApp) Window { return Window{id: id, current_view: view, app: app} }
pub fn (window &Window) active_cache() ?AnyImageCache {
	if cache := window.active { return cache.clone() }
	return none
}
fn (mut window Window) set_active(cache ?AnyImageCache) {
	window.active = cache
}
@[markused]
pub fn (mut window Window) drop() {
	if window.disposed { return }; window.disposed = true
	if mut cache := window.active { cache.drop() }
	window.states.clear()
	unsafe { window.states.free() }
	window.app.drop()
}

pub struct ImageCacheProvider implements Drop {
	mut:
	disposed bool
	entity ?AnyImageCache
	id ?string
}
@[markused]
pub fn (mut provider ImageCacheProvider) drop() {
	if provider.disposed { return }; provider.disposed = true
	if mut cache := provider.entity { cache.drop() }
	if mut id := provider.id { unsafe { id.free() } }
}
pub fn entity_provider(cache AnyImageCache) ImageCacheProvider { return ImageCacheProvider{entity: cache} }
pub fn retain_all(id string) ImageCacheProvider { return ImageCacheProvider{id: id} }
pub fn (provider &ImageCacheProvider) provide(mut window Window) AnyImageCache {
	if cache := provider.entity { return cache.clone() }
	if id := provider.id {
		if cache := window.states[id] { return cache.clone() }
		cache := any_image_cache(new_retain_all(window.app.clone()))
		window.states[id.clone()] = cache.clone()
		return cache
	}
	panic('image cache provider has neither entity nor element id')
}

pub struct Style implements IClone { pub mut: values map[string]f32 }
pub struct Element implements IClone { pub: id string resource ?Resource }
pub interface ElementBackend {
mut:
	request_element_layout(element &Element, mut window Window) int
	request_layout(style &Style, children &[]int, mut window Window) int
	prepaint(element &Element, mut window Window)
	paint(element &Element, mut window Window)
}
pub struct LayoutState { pub: layout_id int children []int }
pub struct ImageCacheElement implements Drop {
mut:
	provider ImageCacheProvider
	style Style
	children []Element
	disposed bool
}
pub fn image_cache(provider ImageCacheProvider) ImageCacheElement { return ImageCacheElement{provider: provider} }
@[markused]
pub fn (mut element ImageCacheElement) drop() {
	if element.disposed { return }; element.disposed = true
	element.provider.drop()
	element.style.values.clear()
	element.children.clear()
	unsafe { element.style.values.free(); element.children.free() }
}
pub fn (mut element ImageCacheElement) extend(elements []Element) { element.children << elements }
pub fn (mut element ImageCacheElement) style() &Style { return &element.style }
pub fn (element &ImageCacheElement) id() ?string { return none }
pub fn (element &ImageCacheElement) source_location() ?string { return none }
pub fn (mut element ImageCacheElement) request_layout(mut window Window, mut backend ElementBackend) LayoutState {
	saved := window.active_cache()
	window.set_active(element.provider.provide(mut window))
	mut ids := []int{cap: element.children.len}
	for child in element.children { ids << backend.request_element_layout(&child, mut window) }
	layout := backend.request_layout(&element.style, &ids, mut window)
	window.set_active(saved)
	return LayoutState{layout_id: layout, children: ids}
}
pub fn (mut element ImageCacheElement) prepaint(mut window Window, mut backend ElementBackend) {
	for child in element.children { backend.prepaint(&child, mut window) }
}
pub fn (mut element ImageCacheElement) paint(mut window Window, mut backend ElementBackend) {
	saved := window.active_cache()
	window.set_active(element.provider.provide(mut window))
	for child in element.children { backend.paint(&child, mut window) }
	window.set_active(saved)
}
