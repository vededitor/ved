module projectimagestore

import sync.arc

#include "@VMODROOT/modules/project/projectimagestore/fixture.h"

fn C.pi_reset()
fn C.pi_get(int) int
fn C.pi_set(int, int)
fn C.pi_inc(int)

fn pi_release(id u64) { if id < 100 { C.pi_inc(int(id)) } }

fn pi_worktree(_ &Handle, id u64) ?Worktree {
	if id == 99 { return none }
	return Worktree{ id: id, local: id != 2, abs_path: if id == 3 { 'root.PNG' } else { '/root' }, entries: []Entry{} }
}

fn pi_binary(_ &Handle, worktree &Worktree, path &string) !LoadedBinaryFile {
	C.pi_inc(2)
	if *path == 'bad.png' { return error('read failed') }
	return LoadedBinaryFile{
		file:    File{
			worktree_id: worktree.id
			path:        if C.pi_get(3) == 1 {
				'canonical.png'
			} else {
				path.clone()
			}
			local:       worktree.local
			entry_id:    u64(5)
			disk_state:  DiskState{.present, 10, 2}
		}
		content: [
			u8(1),
			2,
		]
	}
}

fn pi_bytes(_ &Handle, _ &string) ![]u8 {
	C.pi_inc(4)
	if C.pi_get(5) == 1 { return error('reload read') }
	return [u8(9), 8]
}

fn pi_join(root &string, path &string) string { return '${*root}/${*path}' }

fn pi_extension(path &string) ?string {
	part := path.all_after_last('/')
	if !part.contains('.') || part.starts_with('.') && !part[1..].contains('.') { return none }
	return part.all_after_last('.')
}

fn pi_guess(_ &[]u8) ?RasterFormat {
	return match C.pi_get(0) {
		0 { none }
		1 { RasterFormat.png }
		2 { RasterFormat.webp }
		3 { RasterFormat.avif }
		else { RasterFormat.jpeg }
	}
}

fn pi_metadata(_ &[]u8, _ RasterFormat) !RasterMetadata {
	C.pi_inc(6)
	if C.pi_get(7) == 1 { return error('metadata decode') }
	return RasterMetadata{Dimensions{40, 20}, .rgba16}
}

fn pi_svg(_ &[]u8) !Dimensions {
	C.pi_inc(8)
	if C.pi_get(9) == 1 { return error('invalid svg') }
	return Dimensions{7, 9}
}

fn pi_entity_id(_ &Handle) u64 {
	C.pi_inc(10)
	return u64(C.pi_get(10) + 100)
}

fn pi_rpc(_ &Handle, project_id u64, path &ProjectPath) !u64 {
	assert project_id == 7
	assert path.worktree_id == 2
	C.pi_inc(12)
	if C.pi_get(13) == 1 { return error('rpc failed') }
	return u64(C.pi_get(11))
}

fn pi_spawn(job OpenJob) {
	C.pi_inc(14)
	if C.pi_get(15) == 1 {
		owner := job.store.upgrade() or { panic('missing store') }
		second := owner.open_image(job.path.clone())
		assert second.poll().status == .pending
		assert C.pi_get(14) == 1
		job.run()
		assert second.poll().status == .ready
		return
	}
	job.run()
}

fn pi_reload(job ReloadJob) Handle {
	C.pi_inc(16)
	job.run()
	return handle(70, pi_release)
}

fn pi_wait_reload(_ &Handle, ticket &ReloadTicket) ! {
	assert ticket.completed()
	C.pi_inc(17)
}

fn pi_wait_watch(_ &Handle, watch &LoadWatch) ! {
	assert watch.poll().status != .pending
}

fn pi_sub_worktrees(_ &Handle, _ WeakImageStore) Handle {
	C.pi_inc(18)
	return handle(71, pi_release)
}

fn pi_sub_worktree(_ &Handle, id u64, _ WeakImageStore) Handle {
	assert id > 0
	C.pi_inc(19)
	return handle(72, pi_release)
}

fn pi_sub_image(_ &Handle, _ WeakImage, _ WeakImageStore) { C.pi_inc(20) }

fn pi_event(_ &Handle, _ WeakImage, event ImageItemEvent) { C.pi_inc(30 + int(event)) }

fn pi_notify(_ &Handle, _ WeakImage) { C.pi_inc(21) }

fn pi_added(_ &Handle, image ImageEntity) {
	assert image.snapshot().id.value > 0
	C.pi_inc(22)
}

fn pi_log(_ &Handle, _ &string) { C.pi_inc(23) }

fn pi_warn(_ &Handle) { C.pi_inc(24) }

fn pi_file(_ &Handle, proto &ProtoFile, tree &Worktree) !File {
	if !proto.valid { return error('bad proto') }
	return File{tree.id, proto.path.clone(), tree.local, proto.entry_id, proto.disk_state, proto.is_private}
}

fn pi_wake(_ &Handle) { C.pi_inc(25) }

fn pi_bindings() arc.Arc[Bindings] {
	return arc.new(Bindings{ owner: handle(73, pi_release), worktree_fn: pi_worktree, load_binary_fn: pi_binary, load_bytes_fn: pi_bytes, join_path_fn: pi_join, extension_fn: pi_extension, guess_format_fn: pi_guess, decode_metadata_fn: pi_metadata, svg_metadata_fn: pi_svg, entity_id_fn: pi_entity_id, rpc_open_fn: pi_rpc, spawn_open_fn: pi_spawn, spawn_reload_fn: pi_reload, wait_reload_fn: pi_wait_reload, wait_watch_change_fn: pi_wait_watch, subscribe_worktrees_fn: pi_sub_worktrees, subscribe_worktree_fn: pi_sub_worktree, subscribe_image_fn: pi_sub_image, emit_image_fn: pi_event, notify_image_fn: pi_notify, emit_added_fn: pi_added, log_error_fn: pi_log, warn_missing_fn: pi_warn, file_from_proto_fn: pi_file })
}

fn pi_state(id u64, size u64) CreateImageMessage {
	return CreateImageMessage{ kind: .state, state: ImageState{id, size, ProtoFile{ worktree_id: 2, path: 'remote.png', entry_id: u64(9) }} }
}

fn pi_chunk(id u64, data []u8) CreateImageMessage {
	return CreateImageMessage{ kind: .chunk, chunk: ImageChunk{id, data} }
}

fn pi_image() ImageEntity {
	return new_image(image_id(77) or { panic(err) }, arc.new(File{ worktree_id: 1, path: 'owned.png'.clone(), local: true, entry_id: u64(5), disk_state: DiskState{.present, 10, 2} }), arc.new(Image{
		content: [
			u8(1),
			2,
		]
	}), none)
}

fn test_metadata_color_formats_and_extension_policy() {
	C.pi_reset()
	host := pi_bindings()
	bytes := [u8(1), 2, 3]
	metadata := compute_metadata_from_bytes(&bytes, host.get()) or { panic(err) }
	assert metadata.width == 40
	assert metadata.height == 20
	assert metadata.file_size == 3
	assert (metadata.colors or { panic('color') }).bits_per_pixel() == 64
	assert (color_info(.l8) or { panic('color') }).channels == 1
	assert (color_info(.la16) or { panic('color') }).bits_per_pixel() == 32
	assert (color_info(.bgr8) or { panic('color') }).channels == 3
	assert (color_info(.cmyk8) or { panic('color') }).bits_per_pixel() == 32
	assert color_info(.other) == none
	C.pi_set(0, 0)
	svg := compute_metadata_from_bytes(&bytes, host.get()) or { panic(err) }
	assert svg.format.kind == .svg
	assert svg.colors == none
	assert svg.width == 7
	C.pi_set(0, 3)
	create_gpui_image(bytes.clone(), host.get()) or { assert err.msg() == 'Image format Avif not supported' }
	C.pi_set(0, 0)
	C.pi_set(9, 1)
	create_gpui_image(bytes.clone(), host.get()) or { assert err.msg() == 'invalid svg' }
	assert is_image_file(&ProjectPath{1, 'UPPER.PNG'}, host.get())
	assert !is_image_file(&ProjectPath{1, 'x.svg'}, host.get())
	assert !is_image_file(&ProjectPath{99, 'x.png'}, host.get())
	assert is_image_file(&ProjectPath{3, ''}, host.get())
	assert image_id(3) or { panic(err) } == ImageId{3}
	image_id(0) or { assert err.msg() == 'invalid image id' }
}

fn test_local_open_coalesces_live_entities_and_uses_loaded_file_path() {
	C.pi_reset()
	C.pi_set(15, 1)
	store := local(pi_bindings())
	watch := store.open_image(ProjectPath{1, 'a.png'})
	image := wait_for_loading_image(&watch, store.bindings().get()) or { panic(err) }
	assert store.pending_path_count() == 0
	assert C.pi_get(14) == 1
	assert C.pi_get(2) == 1
	assert C.pi_get(22) == 1
	again := store.open_image(ProjectPath{1, 'a.png'})
	assert again.poll().images[0].snapshot().id == image.snapshot().id
	assert C.pi_get(14) == 1
	assert pi_image_count(&store) == 1
	assert (store.image_id_for_entry(5) or { panic('entry') }) == image.snapshot().id
	assert store.as_local() != none
	assert store.as_remote() == none
	assert !image.is_dirty()
	assert (image.entry_id() or { panic('entry') }) == 5
	C.pi_set(15, 0)
	C.pi_set(3, 1)
	canonical := store.open_image(ProjectPath{1, 'alias.png'})
	assert canonical.poll().images[0].project_path().path == 'canonical.png'
	assert store.image_id_for_path(&ProjectPath{1, 'canonical.png'}) != none
	assert store.image_id_for_path(&ProjectPath{1, 'alias.png'}) == none
	missing := store.open_image(ProjectPath{99, 'x.png'})
	assert missing.poll().failure == 'no such worktree'
	bad := store.open_image(ProjectPath{1, 'bad.png'})
	assert bad.poll().failure == 'read failed'
	assert store.pending_path_count() == 0
}

fn test_local_snapshot_rename_entry_change_delete_and_events() {
	C.pi_reset()
	store := local(pi_bindings())
	watch := store.open_image(ProjectPath{1, 'a.png'})
	image := watch.poll().images[0].clone()
	id := image.snapshot().id
	renamed := Worktree{ id: 1, local: true, entries: [Entry{ id: 5, path: 'b.png', mtime: i64(20), size: 4 }] }
	store.local_worktree_entries_changed(&renamed, &[PathChange{'a.png', 5}])
	assert image.project_path().path == 'b.png'
	assert store.image_id_for_path(&ProjectPath{1, 'a.png'}) == none
	assert (store.image_id_for_path(&ProjectPath{1, 'b.png'}) or { panic('path') }) == id
	assert C.pi_get(30) == 1
	assert C.pi_get(32) == 1
	assert C.pi_get(21) == 1
	replacement := Worktree{ id: 1, local: true, entries: [Entry{ id: 6, path: 'b.png', mtime: none, size: 99, is_private: true }] }
	changed_path := 'b.png'
	store.local_worktree_entry_changed(&replacement, &changed_path, 5)
	assert store.image_id_for_entry(5) == none
	assert (store.image_id_for_entry(6) or { panic('entry') }) == id
	assert image.snapshot().file.get().disk_state.mtime == 20
	assert C.pi_get(32) == 1
	absent := Worktree{ id: 1, local: true }
	store.local_worktree_entries_changed(&absent, &[PathChange{'b.png', 6}])
	assert image.snapshot().file.get().disk_state.kind == .deleted
	assert C.pi_get(30) == 1
	assert C.pi_get(32) == 2
	store.subscribe_to_worktree(1)
	assert C.pi_get(19) == 1
	assert !store.image_changed_file(&image)
}

fn test_file_updates_reload_tasks_completion_and_set_semantics() {
	C.pi_reset()
	host := pi_bindings()
	image := pi_image()
	image.file_updated(arc.new(File{ worktree_id: 1, path: 'owned.png', local: true, entry_id: u64(6), disk_state: DiskState{.present, 10, 2} }), host.get())
	assert C.pi_get(32) == 0
	image.file_updated(arc.new(File{ worktree_id: 1, path: 'moved.png', local: true, disk_state: DiskState{.present, 11, 2} }), host.get())
	assert C.pi_get(30) == 1
	assert C.pi_get(32) == 1
	first := image.reload(host.clone()) or { panic('reload') }
	assert first.completed()
	assert image.snapshot().image.get().content == [u8(9), 8]
	assert C.pi_get(31) == 1
	first.register_waker(Waker{handle(75, pi_release), pi_wake})
	assert C.pi_get(25) == 1
	C.pi_set(5, 1)
	second := image.reload(host.clone()) or { panic('reload') }
	assert second.completed()
	assert C.pi_get(23) == 1
	assert C.pi_get(70) == 1
	assert C.pi_get(31) == 1
	C.pi_set(5, 0)
	store := local(host.clone())
	store.reload_images(&[image.clone(), image.clone()]) or { panic(err) }
	assert C.pi_get(16) == 3
	assert C.pi_get(17) == 1
	metadata := load_image_metadata(&image, host.get()) or { panic(err) }
	assert metadata.file_size == 2
}

fn test_remote_chunks_fanout_cache_and_exact_size_boundary() {
	C.pi_reset()
	store := remote(7, pi_bindings())
	first := store.open_image(ProjectPath{2, 'remote.png'})
	second := store.open_image(ProjectPath{2, 'remote.png'})
	assert first.poll().status == .pending
	assert C.pi_get(12) == 1
	assert store.pending_path_count() == 1
	first.register_waker(Waker{handle(75, pi_release), pi_wake})
	extra := store.wait_for_remote_image(image_id(12) or { panic(err) })
	assert !store.handle_create_image_for_peer(pi_state(12, 3)) or { panic(err) }
	assert !store.handle_create_image_for_peer(pi_chunk(12, [u8(1)])) or { panic(err) }
	assert first.poll().status == .pending
	assert store.handle_create_image_for_peer(pi_chunk(12, [u8(2), 3])) or { panic(err) }
	assert first.poll().status == .ready
	assert second.poll().images[0].snapshot().id == extra.poll().images[0].snapshot().id
	assert first.poll().images[0].snapshot().image.get().content == [u8(1), 2, 3]
	assert store.pending_path_count() == 0
	assert C.pi_get(25) == 1
	assert C.pi_get(22) == 1
	cached := store.wait_for_remote_image(image_id(12) or { panic(err) })
	assert cached.poll().status == .ready
	pending_again := store.wait_for_remote_image(image_id(12) or { panic(err) })
	assert pending_again.poll().status == .pending
	store.handle_create_image_for_peer(pi_state(13, 1)) or { panic(err) }
	assert !store.handle_create_image_for_peer(pi_chunk(13, [u8(1), 2])) or { panic(err) }
	assert store.pending_remote_count() == 1
	store.reload_images(&[]ImageEntity{}) or { panic(err) }
	values := first.poll().images
	store.reload_images(&values) or { assert err.msg() == 'Reloading images from remote is not supported' }
}

fn test_remote_failures_optional_metadata_and_weak_cancellation() {
	C.pi_reset()
	host := pi_bindings()
	store := remote(7, host.clone())
	store.handle_create_image_for_peer(pi_state(0, 1)) or { assert err.msg() == 'invalid image id' }
	store.handle_create_image_for_peer(pi_chunk(44, [u8(1)])) or { assert err.msg() == 'received chunk for unknown image' }
	store.handle_create_image_for_peer(CreateImageMessage{}) or { panic(err) }
	assert C.pi_get(24) == 1
	C.pi_set(7, 1)
	store.handle_create_image_for_peer(pi_state(12, 1)) or { panic(err) }
	store.handle_create_image_for_peer(pi_chunk(12, [u8(1)])) or { panic(err) }
	image := store.get(image_id(12) or { panic(err) }) or { panic('image') }
	assert image.snapshot().metadata == none
	assert C.pi_get(23) == 1
	C.pi_set(11, 0)
	invalid := store.open_image(ProjectPath{2, 'other.png'})
	assert invalid.poll().failure == 'invalid image_id in response'
	C.pi_set(11, 90)
	mut waits := []LoadWatch{}
	{
		temporary := remote(7, host.clone())
		waits << temporary.open_image(ProjectPath{2, 'cancel.png'})
		assert waits[0].poll().status == .pending
	}
	assert waits[0].poll().status == .failed
	assert waits[0].poll().failure == 'image store dropped'
}

fn test_weak_image_expiration_cleans_local_indexes_and_wakes_once() {
	C.pi_reset()
	store := local(pi_bindings())
	{
		watch := store.open_image(ProjectPath{1, 'gone.png'})
		polled := watch.poll()
		assert polled.status == .ready
		images := store.images()
		assert images.len() == 1
	}
	remaining := store.images()
	assert remaining.len() == 0
	tree := Worktree{ id: 1, local: true }
	store.local_worktree_entries_changed(&tree, &[PathChange{'gone.png', 5}])
	assert store.image_id_for_entry(5) == none
	assert store.image_id_for_path(&ProjectPath{1, 'gone.png'}) == none
	watch := new_watch()
	watch.register_waker(Waker{handle(75, pi_release), pi_wake})
	assert C.pi_get(25) == 0
	watch.fail('failed'.clone())
	assert C.pi_get(25) == 1
	watch.fail('again')
	assert C.pi_get(25) == 1
	watch.register_waker(Waker{handle(75, pi_release), pi_wake})
	assert C.pi_get(25) == 2
}

fn pi_project_open(_ &Handle, _ &ProjectPath) !ImageEntity {
	C.pi_inc(26)
	return pi_image()
}

fn pi_render(_ &Handle, image &Image) !arc.Arc[RenderImage] {
	assert image.content == [u8(1), 2]
	C.pi_inc(27)
	return arc.new(RenderImage{handle(76, pi_release)})
}

fn pi_asset_cache(_ &Handle, source &ProjectImageSource) AssetResult {
	C.pi_inc(28)
	assert source.path.path == 'image.png'
	return AssetResult{ status: .pending }
}

fn test_canceled_reload_job_wakes_its_receiver() {
	C.pi_reset()
	image := pi_image()
	ticket := ReloadTicket{arc.new(CompletionCell{})}
	ticket.register_waker(Waker{handle(75, pi_release), pi_wake})
	{
		job := ReloadJob{image.downgrade(), 'owned.png'.clone(), pi_bindings(), ticket.clone()}
		assert !job.ticket.completed()
	}
	assert ticket.completed()
	assert ticket.canceled()
	assert C.pi_get(25) == 1
}

fn test_project_asset_weak_owner_rendering_and_native_cleanup() {
	C.pi_reset()
	{
		project := arc.new(ProjectHost{ owner: handle(77, pi_release), open_image_fn: pi_project_open, render_fn: pi_render })
		source := project_image_source(project.downgrade(), ProjectPath{1, 'image.png'})
		context := AssetContext{handle(78, pi_release), pi_asset_cache}
		assert source.use_data(&context).status == .pending
		rendered := load_project_image_asset(source.clone()) or { panic(err) }
		assert rendered.get().owner.id() == 76
		assert C.pi_get(26) == 1
		assert C.pi_get(27) == 1
	}
	assert C.pi_get(76) == 1
	assert C.pi_get(77) == 1
	assert C.pi_get(78) == 1
	mut sources := []ProjectImageSource{}
	{
		project := arc.new(ProjectHost{ owner: handle(77, pi_release), open_image_fn: pi_project_open, render_fn: pi_render })
		sources << project_image_source(project.downgrade(), ProjectPath{1, 'image.png'})
	}
	context := AssetContext{handle(78, pi_release), pi_asset_cache}
	assert sources[0].use_data(&context).status == .pending
	load_project_image_asset(sources[0].clone()) or { assert err.msg() == 'error: project entity dropped' }
}

fn pi_image_count(store &ImageStore) int {
	list := store.images()
	return list.len()
}
