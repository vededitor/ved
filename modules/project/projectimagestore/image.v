// SPDX-License-Identifier: GPL-3.0-or-later
module projectimagestore

import sync.arc

pub fn compute_metadata_from_bytes(bytes &[]u8, bindings &Bindings) !ImageMetadata {
	if format := bindings.guess_format_fn(bytes) {
		decoded := bindings.decode_metadata_fn(bytes, format)!
		return ImageMetadata{decoded.size.width, decoded.size.height, u64(bytes.len), color_info(decoded.color), ImageFormat{.raster, format}}
	}
	size := bindings.svg_metadata_fn(bytes)!
	return ImageMetadata{size.width, size.height, u64(bytes.len), none, ImageFormat{ kind: .svg }}
}

pub fn (image &ImageEntity) project_path() ProjectPath {
	snapshot := image.snapshot()
	return ProjectPath{snapshot.file.get().worktree_id, snapshot.file.get().path.clone()}
}

pub fn (image &ImageEntity) abs_path(bindings &Bindings) ?string {
	snapshot := image.snapshot()
	if !snapshot.file.get().local { return none }
	worktree := bindings.worktree_fn(&bindings.owner, snapshot.file.get().worktree_id) or { return none }
	return bindings.join_path_fn(&worktree.abs_path, &snapshot.file.get().path)
}

pub fn load_image_metadata(image &ImageEntity, bindings &Bindings) !ImageMetadata {
	path := image.abs_path(bindings) or { return error('absolutizing image file path') }
	bytes := bindings.load_bytes_fn(&bindings.owner, &path)!
	return compute_metadata_from_bytes(&bytes, bindings)
}

pub fn (image &ImageEntity) file_updated(new_file arc.Arc[File], bindings &Bindings) {
	mut events := []ImageItemEvent{}
	mut locked := unsafe { &ItemCell(image.owner.get()) }
	locked.mutex.lock()
	mut changed := new_file.get().path != locked.state.file.get().path
	if new_file.get().disk_state != locked.state.file.get().disk_state {
		changed = true
		if new_file.get().disk_state.kind == .present { events << ImageItemEvent.reload_needed }
	}
	locked.state.file = new_file
	if changed { events << ImageItemEvent.file_handle_changed }
	locked.mutex.unlock()
	for event in events { bindings.emit_image_fn(&bindings.owner, image.downgrade(), event) }
	if changed { bindings.notify_image_fn(&bindings.owner, image.downgrade()) }
}

pub struct ReloadJob implements Owned, Drop {
	image    WeakImage @[required]
	path     string
	bindings arc.Arc[Bindings] @[required]
	ticket   ReloadTicket      @[required]
}

@[markused]
pub fn (mut job ReloadJob) drop() {
	job.ticket.cancel()
	job.image.drop()
	unsafe { job.path.free() }
	job.bindings.drop()
	job.ticket.drop()
}

pub fn (job &ReloadJob) run() {
	defer { job.ticket.finish() }
	host := job.bindings.get()
	bytes := host.load_bytes_fn(&host.owner, &job.path) or {
		message := 'Failed to load image content: ${err.msg()}'
		host.log_error_fn(&host.owner, &message)
		return
	}
	data := create_gpui_image(bytes, host) or {
		message := err.msg()
		host.log_error_fn(&host.owner, &message)
		return
	}
	image := job.image.upgrade() or {
		message := 'image entity dropped'
		host.log_error_fn(&host.owner, &message)
		return
	}
	mut locked := unsafe { &ItemCell(image.owner.get()) }
	locked.mutex.lock()
	locked.state.image = data
	locked.mutex.unlock()
	host.emit_image_fn(&host.owner, image.downgrade(), .reloaded)
}

pub fn (image &ImageEntity) reload(bindings arc.Arc[Bindings]) ?ReloadTicket {
	path := image.abs_path(bindings.get()) or { return none }
	ticket := ReloadTicket{arc.new(CompletionCell{})}
	task := bindings.get().spawn_reload_fn(ReloadJob{image.downgrade(), path, bindings.clone(), ticket.clone()})
	mut locked := unsafe { &ItemCell(image.owner.get()) }
	locked.mutex.lock()
	locked.state.reload_task.clear()
	locked.state.reload_task << task
	locked.mutex.unlock()
	return ticket
}

pub fn is_image_file(path &ProjectPath, bindings &Bindings) bool {
	worktree := bindings.worktree_fn(&bindings.owner, path.worktree_id) or { return false }
	extension := bindings.extension_fn(&path.path) or { bindings.extension_fn(&worktree.abs_path) or { return false } }
	lower := extension.to_lower()
	return lower in ['avif', 'jpg', 'jpeg', 'png', 'gif', 'webp', 'tif', 'tiff', 'tga', 'dds',
		'bmp', 'ico', 'hdr', 'exr', 'pbm', 'pam', 'ppm', 'pgm', 'ff', 'farbfeld', 'qoi', 'svg'] && !lower.contains('svg')
}

pub fn (image &ImageEntity) entry_id() ?u64 {
	snapshot := image.snapshot()
	if value := snapshot.file.get().entry_id { return u64(value) }
	return none
}

pub fn (image &ImageEntity) item_project_path() ?ProjectPath { return image.project_path() }

pub fn (image &ImageEntity) is_dirty() bool { return false }

pub fn try_open(store &ImageStore, path &ProjectPath) ?LoadWatch {
	host := store.bindings()
	if !is_image_file(path, host.get()) { return none }
	return store.open_image(path.clone())
}

fn raster_name(format RasterFormat) string {
	return match format {
		.png { 'Png' }
		.jpeg { 'Jpeg' }
		.webp { 'WebP' }
		.gif { 'Gif' }
		.bmp { 'Bmp' }
		.tiff { 'Tiff' }
		.ico { 'Ico' }
		.pnm { 'Pnm' }
		.avif { 'Avif' }
		.tga { 'Tga' }
		.dds { 'Dds' }
		.hdr { 'Hdr' }
		.openexr { 'OpenExr' }
		.farbfeld { 'Farbfeld' }
		.qoi { 'Qoi' }
		.pcx { 'Pcx' }
	}
}

pub fn create_gpui_image(content []u8, bindings &Bindings) !arc.Arc[Image] {
	if format := bindings.guess_format_fn(&content) {
		if format !in [.png, .jpeg, .webp, .gif, .bmp, .tiff, .ico, .pnm] {
			return error('Image format ${raster_name(format)} not supported')
		}
		return arc.new(Image{ImageFormat{.raster, format}, content})
	}
	bindings.svg_metadata_fn(&content)!
	return arc.new(Image{ImageFormat{ kind: .svg }, content})
}

pub struct ProjectHost implements Owned {
pub:
	owner         Handle @[required]
	open_image_fn fn (&Handle, &ProjectPath) !ImageEntity    @[required]
	render_fn     fn (&Handle, &Image) !arc.Arc[RenderImage] @[required]
}

pub struct ProjectImageSource implements Owned, IClone {
pub:
	project arc.Weak[ProjectHost] @[required]
	path    ProjectPath
}

pub struct AssetResult implements Owned {
pub:
	status  LoadStatus
	images  []arc.Arc[RenderImage]
	failure string
}

pub struct AssetContext implements Owned {
pub:
	owner        Handle @[required]
	use_asset_fn fn (&Handle, &ProjectImageSource) AssetResult @[required]
}

pub fn project_image_source(project arc.Weak[ProjectHost], path ProjectPath) ProjectImageSource {
	return ProjectImageSource{project, path}
}

pub fn (source &ProjectImageSource) use_data(context &AssetContext) AssetResult {
	return context.use_asset_fn(&context.owner, source)
}

pub fn load_project_image_asset(source ProjectImageSource) !arc.Arc[RenderImage] {
	project := source.project.upgrade() or { return error('error: project entity dropped') }
	image := project.get().open_image_fn(&project.get().owner, &source.path) or { return error('error: ${err.msg()}') }
	snapshot := image.snapshot()
	return project.get().render_fn(&project.get().owner, snapshot.image.get()) or { return error('error: ${err.msg()}') }
}
