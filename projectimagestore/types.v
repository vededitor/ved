// SPDX-License-Identifier: GPL-3.0-or-later
module projectimagestore

import sync
import sync.arc

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut value Lease) drop() { value.release(value.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[Lease] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle { return Handle{arc.new(Lease{id, release})} }

pub fn (value &Handle) clone() Handle { return Handle{value.owner.clone()} }

pub fn (value &Handle) id() u64 { return value.owner.get().id }

@[markused]
pub fn (mut value Handle) drop() { value.owner.drop() }

pub struct ImageId {
	value u64
}

pub fn image_id(value u64) !ImageId {
	if value == 0 { return error('invalid image id') }
	return ImageId{value}
}

pub fn (id ImageId) to_proto() u64 { return id.value }

pub fn (id ImageId) str() string { return id.value.str() }

pub fn image_id_from_nonzero(value u64) !ImageId { return image_id(value) }

pub enum ImageItemEvent {
	reload_needed
	reloaded
	file_handle_changed
	metadata_updated
}

pub enum RasterFormat {
	png
	jpeg
	webp
	gif
	bmp
	tiff
	ico
	pnm
	avif
	tga
	dds
	hdr
	openexr
	farbfeld
	qoi
	pcx
}

pub enum ImageFormatKind {
	raster
	svg
}

pub struct ImageFormat {
pub:
	kind   ImageFormatKind
	raster RasterFormat
}

pub enum ColorType {
	l8
	l16
	la8
	la16
	rgb8
	rgb16
	rgba8
	rgba16
	a8
	bgr8
	bgra8
	cmyk8
	other
}

pub struct ImageColorInfo {
pub:
	channels         u8
	bits_per_channel u8
}

pub fn color_info(kind ColorType) ?ImageColorInfo {
	return match kind {
		.l8, .a8 { ImageColorInfo{1, 8} }
		.l16 { ImageColorInfo{1, 16} }
		.la8 { ImageColorInfo{2, 8} }
		.la16 { ImageColorInfo{2, 16} }
		.rgb8, .bgr8 { ImageColorInfo{3, 8} }
		.rgb16 { ImageColorInfo{3, 16} }
		.rgba8, .bgra8, .cmyk8 { ImageColorInfo{4, 8} }
		.rgba16 { ImageColorInfo{4, 16} }
		else { none }
	}
}

pub fn (info ImageColorInfo) bits_per_pixel() u8 { return info.channels * info.bits_per_channel }

pub struct ImageMetadata {
pub:
	width     u32
	height    u32
	file_size u64
	colors    ?ImageColorInfo
	format    ImageFormat
}

pub struct Dimensions {
pub:
	width  u32
	height u32
}

pub struct RasterMetadata {
pub:
	size  Dimensions
	color ColorType
}

pub struct Image implements IClone {
pub:
	format  ImageFormat
	content []u8
}

pub struct RenderImage implements Owned {
pub:
	owner Handle @[required]
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub enum DiskKind {
	present
	deleted
	new_file
}

pub struct DiskState {
pub:
	kind  DiskKind
	mtime i64
	size  u64
}

pub struct File implements IClone {
pub:
	worktree_id u64
	path        string
	local       bool
	entry_id    ?u64
	disk_state  DiskState
	is_private  bool
}

pub struct Entry implements IClone {
pub:
	id         u64
	path       string
	mtime      ?i64
	size       u64
	is_private bool
}

pub struct Worktree implements IClone {
pub:
	id       u64
	local    bool
	abs_path string
	entries  []Entry
}

pub struct LoadedBinaryFile implements Owned {
pub:
	file    File
	content []u8
}

pub struct PathChange implements IClone {
pub:
	path     string
	entry_id u64
}

pub struct ProtoFile implements IClone {
pub:
	worktree_id u64
	path        string
	entry_id    ?u64
	disk_state  DiskState
	is_private  bool
	valid       bool = true
}

pub struct ImageState implements IClone {
pub:
	id           u64
	content_size u64
	file         ?ProtoFile
}

pub struct ImageChunk implements IClone {
pub:
	image_id u64
	data     []u8
}

pub enum MessageKind {
	missing
	state
	chunk
}

pub struct CreateImageMessage implements IClone {
pub:
	kind  MessageKind
	state ImageState
	chunk ImageChunk
}

pub struct Bindings implements Owned {
pub:
	owner                  Handle                                             @[required]
	worktree_fn            fn (&Handle, u64) ?Worktree                        @[required]
	load_binary_fn         fn (&Handle, &Worktree, &string) !LoadedBinaryFile @[required]
	load_bytes_fn          fn (&Handle, &string) ![]u8                        @[required]
	join_path_fn           fn (&string, &string) string                       @[required]
	extension_fn           fn (&string) ?string                     @[required]
	guess_format_fn        fn (&[]u8) ?RasterFormat                 @[required]
	decode_metadata_fn     fn (&[]u8, RasterFormat) !RasterMetadata @[required]
	svg_metadata_fn        fn (&[]u8) !Dimensions                   @[required]
	entity_id_fn           fn (&Handle) u64                         @[required]
	rpc_open_fn            fn (&Handle, u64, &ProjectPath) !u64     @[required]
	spawn_open_fn          fn (OpenJob)                             @[required]
	spawn_reload_fn        fn (ReloadJob) Handle                    @[required]
	wait_reload_fn         fn (&Handle, &ReloadTicket) !            @[required]
	wait_watch_change_fn   fn (&Handle, &LoadWatch) !               @[required]
	subscribe_worktrees_fn fn (&Handle, WeakImageStore) Handle      @[required]
	subscribe_worktree_fn  fn (&Handle, u64, WeakImageStore) Handle @[required]
	subscribe_image_fn     fn (&Handle, WeakImage, WeakImageStore)  @[required]
	emit_image_fn          fn (&Handle, WeakImage, ImageItemEvent)  @[required]
	notify_image_fn        fn (&Handle, WeakImage)                  @[required]
	emit_added_fn          fn (&Handle, ImageEntity)                @[required]
	log_error_fn           fn (&Handle, &string)                    @[required]
	warn_missing_fn        fn (&Handle) @[required]
	file_from_proto_fn     fn (&Handle, &ProtoFile, &Worktree) !File @[required]
}

struct ItemState implements Owned {
mut:
	id          ImageId
	file        arc.Arc[File]  @[required]
	image       arc.Arc[Image] @[required]
	reload_task []Handle
	metadata    ?ImageMetadata
}

struct ItemCell implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
	state ItemState @[required]
}

@[markused]
fn (mut cell ItemCell) drop() {
	cell.state.file.drop()
	cell.state.image.drop()
	cell.state.reload_task.clear()
	unsafe { cell.state.reload_task.free() }
	cell.mutex.destroy()
	unsafe { free(cell.mutex) }
}

pub struct ImageEntity implements Owned, IClone, Drop {
	owner arc.Arc[ItemCell] @[required]
}

pub struct WeakImage implements Owned, IClone, Drop {
	owner arc.Weak[ItemCell] @[required]
}

pub struct ItemSnapshot implements Owned, Drop {
pub:
	id       ImageId
	file     arc.Arc[File]  @[required]
	image    arc.Arc[Image] @[required]
	metadata ?ImageMetadata
}

@[markused]
pub fn (mut value ItemSnapshot) drop() {
	value.file.drop()
	value.image.drop()
}

pub fn new_image(id ImageId, file arc.Arc[File], image arc.Arc[Image], metadata ?ImageMetadata) ImageEntity {
	return ImageEntity{arc.new(ItemCell{ state: ItemState{ id: id, file: file, image: image, metadata: metadata } })}
}

pub fn (image &ImageEntity) clone() ImageEntity { return ImageEntity{image.owner.clone()} }

pub fn (image &ImageEntity) downgrade() WeakImage { return WeakImage{image.owner.downgrade()} }

pub fn (image &WeakImage) clone() WeakImage { return WeakImage{image.owner.clone()} }

pub fn (image &WeakImage) upgrade() ?ImageEntity {
	owner := image.owner.upgrade() or { return none }
	return ImageEntity{owner}
}

@[markused]
pub fn (mut image ImageEntity) drop() { image.owner.drop() }

@[markused]
pub fn (mut image WeakImage) drop() { image.owner.drop() }

pub fn (image &ImageEntity) snapshot() ItemSnapshot {
	mut locked := unsafe { &ItemCell(image.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	return ItemSnapshot{locked.state.id, locked.state.file.clone(), locked.state.image.clone(), locked.state.metadata}
}

pub struct ImageList implements Owned, Drop {
pub:
	values []ImageEntity
}

@[markused]
pub fn (mut list ImageList) drop() {
	list.values.clear()
	unsafe { list.values.free() }
}

pub fn (list &ImageList) len() int { return list.values.len }

pub enum LoadStatus {
	pending
	ready
	failed
}

pub struct ImageResult implements Owned, Drop {
pub:
	status  LoadStatus
	images  []ImageEntity
	failure string
}

@[markused]
pub fn (mut value ImageResult) drop() {
	value.images.clear()
	unsafe {
		value.images.free()
		value.failure.free()
	}
}

pub struct Waker implements Owned, IClone {
pub:
	owner     Handle       @[required]
	notify_fn fn (&Handle) @[required]
}

struct WatchCell implements Drop {
mut:
	wakers  []Waker
	mutex   &sync.Mutex = sync.new_mutex()
	status  LoadStatus
	images  []ImageEntity
	failure string
}

@[markused]
fn (mut cell WatchCell) drop() {
	cell.wakers.clear()
	cell.images.clear()
	unsafe {
		cell.wakers.free()
		cell.images.free()
		cell.failure.free()
	}
	cell.mutex.destroy()
	unsafe { free(cell.mutex) }
}

pub struct LoadWatch implements Owned, IClone, Drop {
	owner arc.Arc[WatchCell] @[required]
}

pub fn new_watch() LoadWatch { return LoadWatch{arc.new(WatchCell{})} }

pub fn (watch &LoadWatch) clone() LoadWatch { return LoadWatch{watch.owner.clone()} }

@[markused]
pub fn (mut watch LoadWatch) drop() { watch.owner.drop() }

pub fn (watch &LoadWatch) poll() ImageResult {
	mut locked := unsafe { &WatchCell(watch.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	return ImageResult{locked.status, locked.images.clone(), locked.failure.clone()}
}

pub fn (watch &LoadWatch) register_waker(waker Waker) {
	mut locked := unsafe { &WatchCell(watch.owner.get()) }
	locked.mutex.lock()
	if locked.status == .pending {
		locked.wakers << waker
		locked.mutex.unlock()
	} else {
		locked.mutex.unlock()
		waker.notify_fn(&waker.owner)
	}
}

fn (watch &LoadWatch) succeed(image ImageEntity) {
	mut locked := unsafe { &WatchCell(watch.owner.get()) }
	locked.mutex.lock()
	if locked.status != .pending {
		locked.mutex.unlock()
		return
	}
	locked.status = .ready
	locked.images << image
	wakers := locked.wakers.clone()
	locked.wakers.clear()
	locked.mutex.unlock()
	for waker in wakers { waker.notify_fn(&waker.owner) }
}

fn (watch &LoadWatch) fail(message string) {
	mut locked := unsafe { &WatchCell(watch.owner.get()) }
	locked.mutex.lock()
	if locked.status != .pending {
		locked.mutex.unlock()
		return
	}
	locked.status = .failed
	locked.failure = message
	wakers := locked.wakers.clone()
	locked.wakers.clear()
	locked.mutex.unlock()
	for waker in wakers { waker.notify_fn(&waker.owner) }
}

pub fn wait_for_loading_image(watch &LoadWatch, bindings &Bindings) !ImageEntity {
	for {
		result := watch.poll()
		match result.status {
			.ready { return result.images[0].clone() }
			.failed { return error(result.failure) }
			.pending { bindings.wait_watch_change_fn(&bindings.owner, watch)! }
		}
	}
	return error('image watch closed')
}

struct CompletionCell implements Drop {
mut:
	wakers    []Waker
	mutex     &sync.Mutex = sync.new_mutex()
	completed bool
	canceled  bool
}

@[markused]
fn (mut cell CompletionCell) drop() {
	cell.wakers.clear()
	unsafe { cell.wakers.free() }
	cell.mutex.destroy()
	unsafe { free(cell.mutex) }
}

pub struct ReloadTicket implements Owned, IClone, Drop {
	owner arc.Arc[CompletionCell] @[required]
}

pub fn (ticket &ReloadTicket) clone() ReloadTicket { return ReloadTicket{ticket.owner.clone()} }

@[markused]
pub fn (mut ticket ReloadTicket) drop() { ticket.owner.drop() }

pub fn (ticket &ReloadTicket) completed() bool {
	mut locked := unsafe { &CompletionCell(ticket.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	return locked.completed
}

pub fn (ticket &ReloadTicket) register_waker(waker Waker) {
	mut locked := unsafe { &CompletionCell(ticket.owner.get()) }
	locked.mutex.lock()
	if !locked.completed {
		locked.wakers << waker
		locked.mutex.unlock()
	} else {
		locked.mutex.unlock()
		waker.notify_fn(&waker.owner)
	}
}

fn (ticket &ReloadTicket) finish() {
	mut locked := unsafe { &CompletionCell(ticket.owner.get()) }
	locked.mutex.lock()
	if locked.completed {
		locked.mutex.unlock()
		return
	}
	locked.completed = true
	wakers := locked.wakers.clone()
	locked.wakers.clear()
	locked.mutex.unlock()
	for waker in wakers { waker.notify_fn(&waker.owner) }
}

pub fn (ticket &ReloadTicket) canceled() bool {
	mut locked := unsafe { &CompletionCell(ticket.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	return locked.canceled
}

fn (ticket &ReloadTicket) cancel() {
	mut locked := unsafe { &CompletionCell(ticket.owner.get()) }
	locked.mutex.lock()
	if locked.completed {
		locked.mutex.unlock()
		return
	}
	locked.completed = true
	locked.canceled = true
	wakers := locked.wakers.clone()
	locked.wakers.clear()
	locked.mutex.unlock()
	for waker in wakers { waker.notify_fn(&waker.owner) }
}
