// SPDX-License-Identifier: GPL-3.0-or-later
module projectimagestore

import sync
import sync.arc

pub enum StoreKind {
	local
	remote
}

struct OpenedImage implements IClone {
	id    ImageId
	image WeakImage @[required]
}

struct PathLoad implements IClone {
	path  ProjectPath
	watch LoadWatch @[required]
}

struct PathId implements IClone {
	path ProjectPath
	id   ImageId
}

struct EntryId {
	entry u64
	id    ImageId
}

struct RemoteLoading implements IClone {
	state ImageState
mut:
	chunks        [][]u8
	received_size u64
}

struct RemoteListener implements IClone {
	id    ImageId
	watch LoadWatch @[required]
	path  ?ProjectPath
}

struct LoadedImage implements IClone {
	id    ImageId
	image ImageEntity @[required]
}

struct StoreCell implements Drop {
	bindings   arc.Arc[Bindings] @[required]
	kind       StoreKind
	project_id u64
mut:
	mutex          &sync.Mutex = sync.new_mutex()
	opened         []OpenedImage
	loading        []PathLoad
	paths          []PathId
	entries        []EntryId
	remote_loading []RemoteLoading
	listeners      []RemoteListener
	loaded         []LoadedImage
	subscriptions  []Handle
}

@[markused]
fn (mut cell StoreCell) drop() {
	for i in 0 .. cell.loading.len { cell.loading[i].watch.fail('image store dropped') }
	for i in 0 .. cell.listeners.len { cell.listeners[i].watch.fail('remote image store dropped') }
	cell.opened.clear()
	cell.loading.clear()
	cell.paths.clear()
	cell.entries.clear()
	cell.remote_loading.clear()
	cell.listeners.clear()
	cell.loaded.clear()
	cell.subscriptions.clear()
	unsafe {
		cell.opened.free()
		cell.loading.free()
		cell.paths.free()
		cell.entries.free()
		cell.remote_loading.free()
		cell.listeners.free()
		cell.loaded.free()
		cell.subscriptions.free()
	}
	cell.bindings.drop()
	cell.mutex.destroy()
	unsafe { free(cell.mutex) }
}

pub struct ImageStore implements Owned, IClone, Drop {
	owner arc.Arc[StoreCell] @[required]
}

pub struct WeakImageStore implements Owned, IClone, Drop {
	owner arc.Weak[StoreCell] @[required]
}

pub fn (store &ImageStore) clone() ImageStore { return ImageStore{store.owner.clone()} }

pub fn (store &ImageStore) downgrade() WeakImageStore {
	return WeakImageStore{store.owner.downgrade()}
}

pub fn (store &WeakImageStore) clone() WeakImageStore { return WeakImageStore{store.owner.clone()} }

pub fn (store &WeakImageStore) upgrade() ?ImageStore {
	owner := store.owner.upgrade() or { return none }
	return ImageStore{owner}
}

@[markused]
pub fn (mut store ImageStore) drop() { store.owner.drop() }

@[markused]
pub fn (mut store WeakImageStore) drop() { store.owner.drop() }

pub fn (store &ImageStore) bindings() arc.Arc[Bindings] {
	return store.owner.get().bindings.clone()
}

pub fn local(bindings arc.Arc[Bindings]) ImageStore {
	store := ImageStore{arc.new(StoreCell{ bindings: bindings.clone() })}
	subscription := bindings.get().subscribe_worktrees_fn(&bindings.get().owner, store.downgrade())
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	locked.subscriptions << subscription
	locked.mutex.unlock()
	return store
}

pub fn remote(project_id u64, bindings arc.Arc[Bindings]) ImageStore {
	return ImageStore{arc.new(StoreCell{ bindings: bindings, kind: .remote, project_id: project_id })}
}

pub fn (store &ImageStore) images() ImageList {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	mut result := []ImageEntity{}
	for i in 0 .. locked.opened.len {
		if image := locked.opened[i].image.upgrade() { result << image }
	}
	return ImageList{result}
}

pub fn (store &ImageStore) get(id ImageId) ?ImageEntity {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	for i in 0 .. locked.opened.len {
		if locked.opened[i].id == id { return locked.opened[i].image.upgrade() }
	}
	return none
}

pub fn (store &ImageStore) get_by_path(path &ProjectPath) ?ImageEntity {
	images := store.images()
	for i in 0 .. images.values.len {
		candidate := images.values[i].project_path()
		if candidate == *path { return images.values[i].clone() }
	}
	return none
}

pub fn (store &ImageStore) pending_path_count() int {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	return locked.loading.len
}

pub fn (store &ImageStore) pending_remote_count() int {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	return locked.remote_loading.len
}

pub fn (store &ImageStore) open_image(path ProjectPath) LoadWatch {
	if image := store.get_by_path(&path) {
		watch := new_watch()
		watch.succeed(image)
		return watch
	}
	host := store.owner.get().bindings.get()
	worktree := host.worktree_fn(&host.owner, path.worktree_id) or {
		watch := new_watch()
		watch.fail('no such worktree')
		return watch
	}
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	for i in 0 .. locked.loading.len {
		if locked.loading[i].path == path {
			watch := locked.loading[i].watch.clone()
			locked.mutex.unlock()
			return watch
		}
	}
	watch := new_watch()
	locked.loading << PathLoad{path.clone(), watch.clone()}
	locked.mutex.unlock()
	host.spawn_open_fn(OpenJob{ store: store.downgrade(), bindings: store.bindings(), path: path, worktree: worktree, watch: watch.clone(), kind: store.owner.get().kind, project_id: store.owner.get().project_id })
	return watch
}

pub struct OpenJob implements Owned, Drop {
	store      WeakImageStore    @[required]
	bindings   arc.Arc[Bindings] @[required]
	path       ProjectPath
	worktree   Worktree
	watch      LoadWatch @[required]
	kind       StoreKind
	project_id u64
}

@[markused]
pub fn (mut job OpenJob) drop() {
	job.store.drop()
	job.bindings.drop()
	job.watch.drop()
	job.worktree.entries.clear()
	unsafe {
		job.path.path.free()
		job.worktree.abs_path.free()
		job.worktree.entries.free()
	}
}

pub fn (job &OpenJob) run() {
	if job.kind == .local {
		image := local_open_image(job) or {
			job.finish_failure(err.msg())
			return
		}
		if store := job.store.upgrade() {
			store.finish_path(&job.path, image)
		} else {
			job.watch.fail('image store dropped')
		}
	} else {
		remote_open_image(job) or { job.finish_failure(err.msg()) }
	}
}

fn (job &OpenJob) finish_failure(message string) {
	if store := job.store.upgrade() {
		store.fail_path(&job.path, message)
	} else {
		job.watch.fail(message)
	}
}

fn local_open_image(job &OpenJob) !ImageEntity {
	host := job.bindings.get()
	loaded := host.load_binary_fn(&host.owner, &job.worktree, &job.path.path)!
	data := create_gpui_image(loaded.content.clone(), host)!
	id := image_id(host.entity_id_fn(&host.owner))!
	image := new_image(id, arc.new(loaded.file.clone()), data, none)
	store := job.store.upgrade() or { return error('image store dropped') }
	store.add_image(&image)
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	set_path(mut locked.paths, &ProjectPath{loaded.file.worktree_id, loaded.file.path.clone()}, id)
	if entry := loaded.file.entry_id { set_entry(mut locked.entries, entry, id) }
	locked.mutex.unlock()
	return image
}

fn remote_open_image(job &OpenJob) ! {
	host := job.bindings.get()
	raw_id := host.rpc_open_fn(&host.owner, job.project_id, &job.path)!
	if raw_id == 0 { return error('invalid image_id in response') }
	id := image_id(raw_id)!
	store := job.store.upgrade() or { return error('image store dropped') }
	store.attach_remote_wait(id, job.watch.clone(), job.path.clone())
}

fn (store &ImageStore) remove_loading(path &ProjectPath) ?LoadWatch {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	for i in 0 .. locked.loading.len {
		if locked.loading[i].path == *path {
			watch := locked.loading[i].watch.clone()
			locked.loading.delete(i)
			return watch
		}
	}
	return none
}

fn (store &ImageStore) finish_path(path &ProjectPath, image ImageEntity) {
	if watch := store.remove_loading(path) {
		watch.succeed(image)
		drop_owned(watch)
	}
}

fn (store &ImageStore) fail_path(path &ProjectPath, message string) {
	if watch := store.remove_loading(path) {
		watch.fail(message)
		drop_owned(watch)
	}
}

pub fn (store &ImageStore) reload_images(images &[]ImageEntity) ! {
	if images.len == 0 { return }
	if store.owner.get().kind == .remote {
		return error('Reloading images from remote is not supported')
	}
	mut seen := []u64{}
	for image in images {
		snapshot := image.snapshot()
		image_key := snapshot.id.value
		if image_key in seen { continue }
		seen << image_key
		if ticket := image.reload(store.bindings()) {
			host := store.owner.get().bindings.get()
			host.wait_reload_fn(&host.owner, &ticket)!
			if ticket.canceled() { return error('oneshot canceled') }
		}
	}
}

pub fn (store &ImageStore) add_image(image &ImageEntity) {
	snapshot := image.snapshot()
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	mut found := false
	for i, entry in locked.opened {
		if entry.id == snapshot.id {
			locked.opened[i] = OpenedImage{snapshot.id, image.downgrade()}
			found = true
			break
		}
	}
	if !found { locked.opened << OpenedImage{snapshot.id, image.downgrade()} }
	locked.mutex.unlock()
	host := store.owner.get().bindings.get()
	host.subscribe_image_fn(&host.owner, image.downgrade(), store.downgrade())
	host.emit_added_fn(&host.owner, image.clone())
}

pub fn (store &ImageStore) on_image_event(image &ImageEntity, event ImageItemEvent) {
	if event == .file_handle_changed && store.owner.get().kind == .local {
		store.image_changed_file(image)
	}
}

pub struct LocalImageStore implements Owned {
	store WeakImageStore @[required]
}

pub struct RemoteImageStore implements Owned {
	store WeakImageStore @[required]
}

pub fn (store &ImageStore) as_local() ?LocalImageStore {
	if store.owner.get().kind != .local { return none }
	return LocalImageStore{store.downgrade()}
}

pub fn (store &ImageStore) as_remote() ?RemoteImageStore {
	if store.owner.get().kind != .remote { return none }
	return RemoteImageStore{store.downgrade()}
}

pub fn (store &LocalImageStore) open_image(path ProjectPath) !LoadWatch {
	owner := store.store.upgrade() or { return error('image store dropped') }
	return owner.open_image(path)
}

pub fn (store &RemoteImageStore) open_image(path ProjectPath) !LoadWatch {
	owner := store.store.upgrade() or { return error('image store dropped') }
	return owner.open_image(path)
}

pub fn (store &LocalImageStore) reload_images(images &[]ImageEntity) ! {
	owner := store.store.upgrade() or { return error('image store dropped') }
	owner.reload_images(images)!
}

pub fn (store &RemoteImageStore) reload_images(_ &[]ImageEntity) ! {
	return error('Reloading images from remote is not supported')
}

pub fn (store &LocalImageStore) as_local() ?LocalImageStore {
	return LocalImageStore{store.store.clone()}
}

pub fn (store &LocalImageStore) as_remote() ?RemoteImageStore { return none }

pub fn (store &RemoteImageStore) as_local() ?LocalImageStore { return none }

pub fn (store &RemoteImageStore) as_remote() ?RemoteImageStore {
	return RemoteImageStore{store.store.clone()}
}

pub fn (store &ImageStore) wait_for_remote_image(id ImageId) LoadWatch {
	watch := new_watch()
	store.attach_remote_wait(id, watch.clone(), none)
	return watch
}

fn (store &ImageStore) attach_remote_wait(id ImageId, watch LoadWatch, path ?ProjectPath) {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	for i in 0 .. locked.loaded.len {
		if locked.loaded[i].id == id {
			image := locked.loaded[i].image.clone()
			locked.loaded.delete(i)
			locked.mutex.unlock()
			watch.succeed(image)
			if value := path { store.remove_loading(&value) }
			return
		}
	}
	locked.listeners << RemoteListener{id, watch, path}
	locked.mutex.unlock()
}

pub struct ReceivedImage implements Owned, Drop {
pub:
	images []ImageEntity
}

@[markused]
pub fn (mut received ReceivedImage) drop() {
	received.images.clear()
	unsafe { received.images.free() }
}

pub fn (store &ImageStore) handle_create_image_for_peer(message CreateImageMessage) !bool {
	if store.owner.get().kind != .remote { return false }
	result := store.remote_create_image(message)!
	if result.images.len == 0 { return false }
	image := &result.images[0]
	snapshot := image.snapshot()
	id := snapshot.id
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	mut found := false
	for i, entry in locked.loaded {
		if entry.id == id {
			locked.loaded[i] = LoadedImage{id, image.clone()}
			found = true
			break
		}
	}
	if !found { locked.loaded << LoadedImage{id, image.clone()} }
	locked.mutex.unlock()
	store.add_image(image)
	return true
}

pub fn (store &ImageStore) remote_create_image(message CreateImageMessage) !ReceivedImage {
	host := store.owner.get().bindings.get()
	if message.kind == .missing {
		host.warn_missing_fn(&host.owner)
		return ReceivedImage{}
	}
	if message.kind == .state {
		id := image_id(message.state.id)!
		mut locked := unsafe { &StoreCell(store.owner.get()) }
		locked.mutex.lock()
		defer { locked.mutex.unlock() }
		replacement := RemoteLoading{ state: message.state.clone() }
		mut found := false
		for i, entry in locked.remote_loading {
			if entry.state.id == id.value {
				locked.remote_loading[i] = replacement.clone()
				found = true
				break
			}
		}
		if !found { locked.remote_loading << replacement }
		return ReceivedImage{}
	}
	id := image_id(message.chunk.image_id)!
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	mut index := -1
	for i, entry in locked.remote_loading {
		if entry.state.id == id.value {
			index = i
			break
		}
	}
	if index < 0 {
		locked.mutex.unlock()
		return error('received chunk for unknown image')
	}
	locked.remote_loading[index].received_size += u64(message.chunk.data.len)
	locked.remote_loading[index].chunks << message.chunk.data.clone()
	if locked.remote_loading[index].received_size != locked.remote_loading[index].state.content_size {
		locked.mutex.unlock()
		return ReceivedImage{}
	}
	state := locked.remote_loading[index].state.clone()
	mut content := []u8{cap: int(state.content_size)}
	for chunk in locked.remote_loading[index].chunks { content << chunk }
	locked.remote_loading.delete(index)
	locked.mutex.unlock()
	mut image_metadata := ?ImageMetadata(none)
	if metadata := compute_metadata_from_bytes(&content, host) {
		image_metadata = metadata
	} else {
		failure := err.msg()
		host.log_error_fn(&host.owner, &failure)
	}
	data := create_gpui_image(content, host)!
	proto := state.file or { return error('missing file in image state') }
	worktree := host.worktree_fn(&host.owner, proto.worktree_id) or { return error('worktree not found') }
	file := host.file_from_proto_fn(&host.owner, &proto, &worktree) or { return error('invalid file in image state: ${err.msg()}') }
	image := new_image(id, arc.new(file), data, image_metadata)
	mut ready := []RemoteListener{}
	locked.mutex.lock()
	mut i := 0
	for i < locked.listeners.len {
		if locked.listeners[i].id == id {
			ready << locked.listeners[i].clone()
			locked.listeners.delete(i)
		} else {
			i++
		}
	}
	locked.mutex.unlock()
	for listener in ready {
		listener.watch.succeed(image.clone())
		if path := listener.path { store.remove_loading(&path) }
	}
	return ReceivedImage{[image]}
}

fn set_path(mut values []PathId, path &ProjectPath, id ImageId) {
	for i, value in values {
		if value.path == *path {
			values[i] = PathId{path.clone(), id}
			return
		}
	}
	values << PathId{path.clone(), id}
}

fn set_entry(mut values []EntryId, entry u64, id ImageId) {
	for i, value in values {
		if value.entry == entry {
			values[i] = EntryId{entry, id}
			return
		}
	}
	values << EntryId{entry, id}
}

fn remove_path(mut values []PathId, path &ProjectPath) {
	for i, value in values {
		if value.path == *path {
			values.delete(i)
			return
		}
	}
}

fn remove_entry(mut values []EntryId, entry u64) {
	for i, value in values {
		if value.entry == entry {
			values.delete(i)
			return
		}
	}
}

pub fn (store &ImageStore) image_id_for_path(path &ProjectPath) ?ImageId {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	for value in locked.paths { if value.path == *path { return value.id } }
	return none
}

pub fn (store &ImageStore) image_id_for_entry(entry u64) ?ImageId {
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	for value in locked.entries { if value.entry == entry { return value.id } }
	return none
}

pub fn (store &ImageStore) subscribe_to_worktree(id u64) {
	if store.owner.get().kind != .local { return }
	host := store.owner.get().bindings.get()
	subscription := host.subscribe_worktree_fn(&host.owner, id, store.downgrade())
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	locked.subscriptions << subscription
	locked.mutex.unlock()
}

pub fn (store &ImageStore) local_worktree_entries_changed(worktree &Worktree, changes &[]PathChange) {
	if !worktree.local || store.owner.get().kind != .local { return }
	for change in changes {
		store.local_worktree_entry_changed(worktree, &change.path, change.entry_id)
	}
}

pub fn (store &ImageStore) local_worktree_entry_changed(worktree &Worktree, path &string, entry_id u64) {
	project_path := ProjectPath{worktree.id, path.clone()}
	id := store.image_id_for_entry(entry_id) or { store.image_id_for_path(&project_path) or { return } }
	image := store.get(id) or {
		mut locked := unsafe { &StoreCell(store.owner.get()) }
		locked.mutex.lock()
		for i, entry in locked.opened {
			if entry.id == id {
				locked.opened.delete(i)
				break
			}
		}
		remove_path(mut locked.paths, &project_path)
		remove_entry(mut locked.entries, entry_id)
		locked.mutex.unlock()
		return
	}
	snapshot := image.snapshot()
	old := snapshot.file.get()
	if old.worktree_id != worktree.id { return }
	mut entries := []Entry{}
	if old_id := old.entry_id {
		for entry in worktree.entries {
			if entry.id == old_id {
				entries << entry.clone()
				break
			}
		}
	}
	if entries.len == 0 {
		for entry in worktree.entries {
			if entry.path == old.path {
				entries << entry.clone()
				break
			}
		}
	}
	new_file := if entries.len > 0 {
		entry := entries[0].clone()
		disk := if mtime := entry.mtime {
			DiskState{.present, mtime, entry.size}
		} else {
			old.disk_state
		}
		File{worktree.id, entry.path.clone(), true, entry.id, disk, entry.is_private}
	} else {
		File{worktree.id, old.path.clone(), true, old.entry_id, DiskState{ kind: .deleted }, old.is_private}
	}
	if new_file == *old { return }
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	if new_file.path != old.path {
		remove_path(mut locked.paths, &ProjectPath{worktree.id, old.path.clone()})
		set_path(mut locked.paths, &ProjectPath{worktree.id, new_file.path.clone()}, id)
	}
	if new_file.entry_id != old.entry_id {
		if entry := old.entry_id { remove_entry(mut locked.entries, entry) }
		if entry := new_file.entry_id { set_entry(mut locked.entries, entry, id) }
	}
	locked.mutex.unlock()
	image.file_updated(arc.new(new_file), store.owner.get().bindings.get())
}

pub fn (store &ImageStore) image_changed_file(image &ImageEntity) bool {
	snapshot := image.snapshot()
	file := snapshot.file.get()
	mut locked := unsafe { &StoreCell(store.owner.get()) }
	locked.mutex.lock()
	defer { locked.mutex.unlock() }
	if entry := file.entry_id {
		for value in locked.entries { if value.entry == entry { return false } }
		set_entry(mut locked.entries, entry, snapshot.id)
	}
	set_path(mut locked.paths, &ProjectPath{file.worktree_id, file.path.clone()}, snapshot.id)
	return true
}
