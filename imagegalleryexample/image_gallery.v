// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/examples/image_gallery.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module imagegalleryexample

import sync.arc

pub const images_in_gallery = 30
pub struct RenderImage { pub: id u64 }
pub enum ImageState { pending ready failed }
pub struct ImageStatus {
pub:
 state ImageState
 image ?arc.Arc[RenderImage]
 message string
}
pub struct ImageCacheItem implements Drop {
pub:
 token u64
 @[required]
 release_item fn (u64)
mut:
 released bool
}
fn (mut item ImageCacheItem) drop() {
 if item.released {return}
 item.released=true
 item.release_item(item.token)
}
fn noop_release_item(_ u64) {}
// ImageCacheItem owns the native loader's request lease. Its required release
// hook cancels pending work or releases completed/failed work on final drop.
// Ready results own an independent image Arc; drop_image removes UI2's GPU
// cache entry and is separate from releasing the item's request lease.
pub interface Ui2ImageHost {
mut:
 create_item(resource &string) ImageCacheItem
 use_image(item &ImageCacheItem, window_id u64) ImageStatus
 get_image(item &ImageCacheItem) ImageStatus
 drop_image(image &RenderImage, window_id ?u64)
}
pub struct MissingImageHost {}
pub fn (mut _ MissingImageHost) create_item(_ &string) ImageCacheItem { return ImageCacheItem{release_item:noop_release_item} }
pub fn (mut _ MissingImageHost) use_image(_ &ImageCacheItem, _ u64) ImageStatus { return ImageStatus{state: .failed, message: 'UI2 image loader is not attached'} }
pub fn (mut _ MissingImageHost) get_image(_ &ImageCacheItem) ImageStatus { return ImageStatus{state: .pending} }
pub fn (mut _ MissingImageHost) drop_image(_ &RenderImage, _ ?u64) {}

// Only the cache owns its state Arc; mutable methods hold an exclusive cache
// borrow. The inner aggregate lets V destroy map/array storage and the dynamic
// host after the outer Drop callback has released GPU images.
struct LruState {
mut:
 usages []u64
 cache map[u64]arc.Arc[ImageCacheItem]
 host Ui2ImageHost
 released bool
}
pub struct SimpleLruCache implements Drop {
pub:
 max_items int
mut:
 state arc.Arc[LruState]
}
pub fn new_cache(max_items int, host Ui2ImageHost) SimpleLruCache {
 assert max_items >= 0
 return SimpleLruCache{max_items:max_items,state:arc.new(LruState{usages:[]u64{cap:max_items},host:host})}
}
pub fn (cache &SimpleLruCache) len() int { return cache.state.get().cache.len }
pub fn (cache &SimpleLruCache) usage_order() []u64 { return cache.state.get().usages.clone() }
fn resource_hash(resource &string) u64 {
 // Hashing is a dependency operation: use a stable UTF-8 FNV key in V. Like the
 // Rust hash-only cache, collision equality is intentionally key equality.
 mut result := u64(14695981039346656037)
 for byte in resource.bytes() { result = (result ^ u64(byte)) * u64(1099511628211) }
 return result
}
// Eviction targets the requesting window. Releasing the cache drops ready
// images across all windows before their request leases are released.
fn (mut state LruState) remove_item(key u64, window_id ?u64) {
 assert key in state.cache, 'cache and usages must be in sync'
 mut item := state.cache[key].clone()
 defer { item.drop() }
 state.cache.delete(key)
 status := state.host.get_image(item.get())
 if status.state == .ready {
  if image := status.image { state.host.drop_image(image.get(), window_id) }
 }
}

pub fn (mut cache SimpleLruCache) load(resource &string, window_id u64) ImageStatus {
 // No state clone escapes the cache. This mutable borrow is the UI2 entity's
 // exclusive update lease, matching Rust's &mut self.
 mut state := unsafe { cache.state.get() }
 assert !state.released, 'cannot use a released image cache'
 assert state.usages.len == state.cache.len
 assert state.cache.len <= cache.max_items
 hash := resource_hash(resource)
 if hash in state.cache {
  mut current_index := -1
  for i, item in state.usages { if item == hash { current_index = i; break } }
  assert current_index >= 0, 'cache and usages must stay in sync'
  state.usages.delete(current_index)
  state.usages.insert(0, hash)
  mut item := state.cache[hash].clone()
  defer {item.drop()}
  return state.host.use_image(item.get(), window_id)
 }
 if state.usages.len == cache.max_items {
  // The original unwrap also rejects a zero-capacity cache on its first load.
  assert state.usages.len > 0, 'cannot load into a zero-capacity image cache'
  oldest := state.usages.pop()
  state.remove_item(oldest, window_id)
 }
 mut item := arc.new(state.host.create_item(resource))
 defer {item.drop()}
 result := state.host.use_image(item.get(), window_id)
 state.cache[hash] = item.clone()
 state.usages.insert(0, hash)
 return result
}
pub fn (mut cache SimpleLruCache) release() {
 mut state := unsafe { cache.state.get() }
 if state.released { return }
 state.released = true
 for key in state.cache.keys() {
  state.remove_item(key, none)
 }
 state.cache.clear()
 state.usages.clear()
}
fn (mut cache SimpleLruCache) drop() { cache.release(); cache.state.drop() }

pub struct SimpleLruCacheProvider {
pub:
 id string
 max_items int
}
pub fn simple_lru_cache(id string, max_items int) SimpleLruCacheProvider {
 return SimpleLruCacheProvider{id:id,max_items:max_items}
}
// A provider result retains the native entity independently of element state,
// so replacing that state cannot invalidate a handle already returned to UI2.
pub struct CacheEntity implements Drop {
pub:
 id u64
 max_items int
 @[required]
 release fn (u64)
mut:
 released bool
}
fn (mut entity CacheEntity) drop() {if !entity.released {entity.released=true;entity.release(entity.id)}}
pub interface Ui2ElementStateHost {
mut:
 get_lru(id &string) ?arc.Arc[CacheEntity]
 create_lru(max_items int) arc.Arc[CacheEntity]
 set_lru(id &string, state arc.Arc[CacheEntity])
}
// UI2 scopes the ID to its window/global element path. The translated provider
// performs the source reuse/replacement policy and returns an owned clone.
pub fn (provider &SimpleLruCacheProvider) provide(mut host Ui2ElementStateHost) arc.Arc[CacheEntity] {
 if stored := host.get_lru(&provider.id) {
  mut existing := stored
  if existing.get().max_items == provider.max_items { return existing }
  existing.drop()
 }
 entity := host.create_lru(provider.max_items)
 host.set_lru(&provider.id,entity.clone())
 return entity
}

pub struct ImageGallery {
pub mut:
 image_key string
 items_count int = images_in_gallery
 total_count int
}
pub interface Ui2GalleryStateHost {
mut:
 clear_retained_images()
 milliseconds_since_epoch() !u64
 notify()
}
pub fn new_gallery() ImageGallery { return ImageGallery{} }
pub fn (mut gallery ImageGallery) on_next_image(mut host Ui2GalleryStateHost) ! {
 host.clear_retained_images()
 t := host.milliseconds_since_epoch()!
 gallery.image_key = t.str()
 gallery.total_count += gallery.items_count
 host.notify()
}
pub struct Ui2Node {
pub:
 kind string = 'container'
 id string
 text string
 styles []string
 children []Ui2Node
 image_url string
 image_size int
 action string
 hover_opacity f32 = 1
 cache string
 cache_capacity int
}
// Resolve automatic cache nodes in the current window's element state.
// The manual panel keeps its separate gallery-owned cache across renders.
pub fn (node &Ui2Node) provide_cache(mut host Ui2ElementStateHost) ?arc.Arc[CacheEntity] {
 if node.cache != 'lru-cache' { return none }
 provider := simple_lru_cache(node.cache.clone(), node.cache_capacity)
 return provider.provide(mut host)
}

fn images(url &string, count int) Ui2Node {
 mut nodes := []Ui2Node{cap:count}
 for i in 0 .. count { nodes << Ui2Node{kind:'image',image_url:'${*url}-${i}',image_size:20} }
 return Ui2Node{id:'image-gallery',styles:['flex','row','wrap','gap_x_4','gap_y_2','justify_around'],children:nodes}
}
pub fn (gallery &ImageGallery) render() Ui2Node {
 url := 'https://picsum.photos/400/200?t=${gallery.image_key}'
 return Ui2Node{styles:['flex','column','text_white'],children:[
  Ui2Node{kind:'label',text:'Manually managed image cache:'},
  Ui2Node{id:'main',cache:'retained',styles:['text_black','background_e9e9e9','scroll_y','p_4','full_size','flex','column','items_center','gap_2'],children:[
   Ui2Node{styles:['full_width','flex','row','justify_between'],children:[
    Ui2Node{kind:'label',text:'Example to show images and test memory usage (Rendered: ${gallery.total_count} images).'},
    Ui2Node{id:'btn',text:'Next Photos',styles:['py_1','px_4','background_black','text_white','text_center','w_40'],action:'on_next_image',hover_opacity:0.8},
   ]},
   images(&url,gallery.items_count),
  ]},
  Ui2Node{kind:'label',text:'Automatically managed image cache:'},
  Ui2Node{cache:'lru-cache',cache_capacity:images_in_gallery,children:[
   Ui2Node{id:'main',styles:['background_e9e9e9','text_black','scroll_y','p_4','full_size','flex','column','items_center','gap_2'],children:[images(&url,gallery.items_count)]},
  ]},
 ]}
}
pub struct WindowOptions {
pub:
 title string = 'Image Gallery'
 width int = 1100
 height int = 860
 centered bool = true
 transparent_titlebar bool
}
pub interface Ui2ExampleHost {
mut:
 install_http_client(web bool, user_agent &string) !
 load_fonts() bool
 activate(ignore_other_apps bool)
 install_quit_action(key &string, menu &string)
 open_window(options WindowOptions, gallery ImageGallery) !
 init_logger()
 web_init()
}
pub fn run_example(web bool, mut host Ui2ExampleHost) ! {
 user_agent := 'gpui example'
 host.install_http_client(web, &user_agent)!
 if !host.load_fonts() { return }
 host.activate(true)
 key := 'cmd-q'
 menu := 'Image Gallery'
 host.install_quit_action(&key, &menu)
 host.open_window(WindowOptions{},new_gallery())!
}
pub fn main_example(mut host Ui2ExampleHost) ! { host.init_logger(); run_example(false,mut host)! }
pub fn start(mut host Ui2ExampleHost) ! { host.web_init(); run_example(true,mut host)! }
