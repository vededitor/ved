// vtest vflags: -ownership
module imagegalleryexample

import sync.arc

struct ImageHost {
 loads arc.Atomic[int]
 drops arc.Atomic[int]
 pending bool
 failed bool
 item_releases arc.Atomic[int] = arc.new_atomic(0)
 last_drop_window arc.Atomic[u64] = arc.new_atomic(u64(0))
 lifetime ?arc.Arc[HostLifetime]
}
struct HostLifetime implements Drop { releases arc.Atomic[int] }
fn (mut host HostLifetime) drop() {host.releases.add(1);host.releases.drop()}
fn (mut host ImageHost) create_item(resource &string) ImageCacheItem {
 host.loads.add(1)
 retained := host.item_releases.clone()
 return ImageCacheItem{token:resource_hash(resource),release_item:fn [retained] (_ u64) {retained.add(1)}}
}
fn (mut host ImageHost) use_image(item &ImageCacheItem,_ u64) ImageStatus { return host.get_image(item) }
fn (mut host ImageHost) get_image(item &ImageCacheItem) ImageStatus {
 if host.pending { return ImageStatus{state:.pending} }
 if host.failed { return ImageStatus{state:.failed,message:'fetch failed'} }
 return ImageStatus{state:.ready,image:arc.new(RenderImage{id:item.token})}
}
fn (mut host ImageHost) drop_image(_ &RenderImage, window ?u64) {
 host.last_drop_window.swap(window or { max_u64 })
 host.drops.add(1)
}
fn test_lru_hits_promote_and_evict_oldest() {
 loads := arc.new_atomic(0)
 drops := arc.new_atomic(0)
 window := arc.new_atomic(u64(0))
 mut cache := new_cache(2,ImageHost{loads:loads.clone(),drops:drops.clone(),last_drop_window:window.clone()})
 a := 'alpha'; b := 'beta'; c := 'gamma'
 first := cache.load(&a,10)
 assert first.state == .ready
 cache.load(&b,10)
 cache.load(&a,10)
 assert cache.usage_order() == [resource_hash(&a),resource_hash(&b)]
 cache.load(&c,42)
 assert window.load() == 42
 assert loads.load() == 3 && drops.load() == 1 && cache.len() == 2
 assert cache.usage_order() == [resource_hash(&c),resource_hash(&a)]
 cache.release()
 cache.release()
 assert drops.load() == 3
 assert window.load() == max_u64
 // A returned Arc remains alive after its cache has been released.
 assert first.image?.get().id == resource_hash(&a)
}
fn test_release_ignores_pending_images() {
 loads := arc.new_atomic(0); drops := arc.new_atomic(0)
 {
  mut cache := new_cache(1,ImageHost{loads:loads.clone(),drops:drops.clone(),pending:true})
  key := 'pending'
  assert cache.load(&key,1).state == .pending
 }
 assert loads.load() == 1 && drops.load() == 0
}
struct GalleryHost { mut: events []string }
fn (mut host GalleryHost) clear_retained_images() { host.events << 'clear' }
fn (mut host GalleryHost) milliseconds_since_epoch() !u64 { host.events << 'time'; return u64(1234) }
fn (mut host GalleryHost) notify() { host.events << 'notify' }
fn test_gallery_refresh_and_both_panels() {
 mut gallery := new_gallery()
 mut host := GalleryHost{}
 gallery.on_next_image(mut host)!
 assert gallery.total_count == 30 && gallery.image_key == '1234'
 assert host.events == ['clear','time','notify']
 view := gallery.render()
 manual := &view.children[1].children[1]
 automatic := &view.children[3].children[0].children[0]
 assert manual.children.len == 30 && automatic.children.len == 30
 assert manual.children[0].image_url == 'https://picsum.photos/400/200?t=1234-0'
 assert automatic.children[29].image_url.ends_with('-29')
 assert view.children[3].cache_capacity == 30
}
struct ProviderHost {
 releases arc.Atomic[int]
mut:
 id string
 entities []arc.Arc[CacheEntity]
 next_id u64
}
fn (mut host ProviderHost) get_lru(id &string) ?arc.Arc[CacheEntity] {
 if host.entities.len==0 || host.id != *id {return none}
 return host.entities[0].clone()
}
fn (mut host ProviderHost) create_lru(capacity int) arc.Arc[CacheEntity] {
 host.next_id++
 releases:=host.releases.clone()
 return arc.new(CacheEntity{id:host.next_id,max_items:capacity,release:fn [releases] (_ u64) {releases.add(1)}})
}
fn (mut host ProviderHost) set_lru(id &string,state arc.Arc[CacheEntity]) {
 host.id=id.clone()
 host.entities.clear()
 host.entities << state
}
fn test_provider_reuses_only_matching_capacity_and_retains_old_handles() {
 releases:=arc.new_atomic(0)
 mut host:=ProviderHost{releases:releases.clone()}
 {
  provider := simple_lru_cache('cache',2)
  first:=provider.provide(mut host)
  assert first.get().id == 1
  same:=provider.provide(mut host)
  assert same.get().id == 1
  other := simple_lru_cache('cache',3)
  next:=other.provide(mut host)
  assert next.get().id == 2
  assert first.get().max_items==2 && first.get().id==1
  assert releases.load()==0
 }
 assert releases.load()==1
 host.entities.clear()
 assert releases.load()==2
}
fn test_pending_and_failed_items_release_on_eviction_and_cache_drop() {
 for failed in [false,true] {
  loads:=arc.new_atomic(0)
  drops:=arc.new_atomic(0)
  releases:=arc.new_atomic(0)
  {
   mut cache:=new_cache(1,ImageHost{loads:loads.clone(),drops:drops.clone(),pending:!failed,failed:failed,item_releases:releases.clone()})
   first:='first';second:='second'
   cache.load(&first,1)
   assert releases.load()==0
   cache.load(&second,1)
   assert releases.load()==1
  }
  assert releases.load()==2
  assert drops.load()==0
 }
}
fn test_ready_items_release_separately_from_gpu_eviction() {
 loads:=arc.new_atomic(0)
 drops:=arc.new_atomic(0)
 releases:=arc.new_atomic(0)
 {
  mut cache:=new_cache(1,ImageHost{loads:loads.clone(),drops:drops.clone(),item_releases:releases.clone()})
  first:='first';second:='second'
  image:=cache.load(&first,1)
  cache.load(&second,1)
  assert releases.load()==1 && drops.load()==1
  assert image.image?.get().id==resource_hash(&first)
 }
 assert releases.load()==2
 assert drops.load()==2
}

struct ExampleHost {
 fonts_missing bool
mut:
 events []string
}
fn (mut host ExampleHost) install_http_client(web bool,user_agent &string) ! { assert *user_agent == 'gpui example';host.events << if web {'web_http'}else{'http'} }
fn (mut host ExampleHost) load_fonts() bool { host.events << 'fonts'; return !host.fonts_missing }
fn (mut host ExampleHost) activate(ignore bool) { assert ignore;host.events << 'activate' }
fn (mut host ExampleHost) install_quit_action(key &string,menu &string) { assert *key == 'cmd-q' && *menu == 'Image Gallery'; host.events << 'quit' }
fn (mut host ExampleHost) open_window(options WindowOptions, gallery ImageGallery) ! {
 assert options.centered && options.width == 1100 && options.height == 860
 assert options.title == 'Image Gallery' && !options.transparent_titlebar
 assert gallery.items_count == 30 && gallery.total_count == 0 && gallery.image_key == ''
 host.events << 'open'
}
fn (mut host ExampleHost) init_logger() { host.events << 'logger' }
fn (mut host ExampleHost) web_init() { host.events << 'web' }
fn test_ui2_web_bootstrap() {
 mut host:=ExampleHost{}
 start(mut host)!
 assert host.events==['web','web_http','fonts','activate','quit','open']
}

fn test_cache_destroys_host_after_gpu_release() {
 loads := arc.new_atomic(0)
 drops := arc.new_atomic(0)
 releases := arc.new_atomic(0)
 {
  mut cache := new_cache(2,ImageHost{loads:loads.clone(),drops:drops.clone(),lifetime:arc.new(HostLifetime{releases:releases.clone()})})
  key := 'image'
  cache.load(&key,1)
  assert releases.load()==0
 }
 assert drops.load()==1
 assert releases.load()==1
}

fn test_native_startup_and_missing_fonts() {
 mut host := ExampleHost{}
 main_example(mut host)!
 assert host.events == ['logger', 'http', 'fonts', 'activate', 'quit', 'open']
 mut missing := ExampleHost{fonts_missing: true}
 main_example(mut missing)!
 assert missing.events == ['logger', 'http', 'fonts']
}

fn test_rendered_cache_reused_across_photo_refresh() {
 releases := arc.new_atomic(0)
 mut host := ProviderHost{releases: releases.clone()}
 mut gallery := new_gallery()
 mut events := GalleryHost{}
 {
  initial := gallery.render()
  assert initial.children[1].provide_cache(mut host) == none
  assert host.next_id == 0
  first := initial.children[3].provide_cache(mut host)?
  assert first.get().max_items == images_in_gallery
  assert host.id == 'lru-cache'
  gallery.on_next_image(mut events)!
  refreshed := gallery.render()
  second := refreshed.children[3].provide_cache(mut host)?
  assert arc.ptr_eq(&first, &second)
  assert host.next_id == 1
  assert initial.children[3].children[0].children[0].children[0].image_url.ends_with('?t=-0')
  assert refreshed.children[3].children[0].children[0].children[0].image_url.ends_with('?t=1234-0')
 }
 assert releases.load() == 0
 host.entities.clear()
 assert releases.load() == 1
}
