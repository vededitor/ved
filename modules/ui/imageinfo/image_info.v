// SPDX-License-Identifier: GPL-3.0-or-later
module imageinfo

import modules.project.projectimagestore
import ui

pub enum ImageFileSizeUnit {
	decimal
	binary
}

// Observation tokens are owned by the view. The host supplies cancellation
// and notification through this adapter instead of a GPUI subscription.
pub struct Subscription implements Owned, Drop {
pub:
	id u64
	cancel fn (u64) @[required]
}

fn (mut subscription Subscription) drop() {
	subscription.cancel(subscription.id)
}

pub interface ImageInfoHost {
mut:
	metadata(image_view u64) ?projectimagestore.ImageMetadata
	observe_image_item(image_view u64) Subscription
	observe_active_image(image_view u64) Subscription
	notify()
	format_file_size(size u64, decimal bool) string
}

pub struct ImageInfo {
mut:
	metadata ?projectimagestore.ImageMetadata
	observe_active_image ?Subscription
	observe_image_item ?Subscription
}

pub fn new() ImageInfo {
	return ImageInfo{}
}

pub fn (mut info ImageInfo) update_metadata(image_view u64, mut host ImageInfoHost) {
	if current := host.metadata(image_view) {
		info.metadata = current
		host.notify()
	} else {
		info.observe_image_item = host.observe_image_item(image_view)
	}
}

pub fn (mut info ImageInfo) on_image_metadata(metadata ?projectimagestore.ImageMetadata, mut host ImageInfoHost) {
	info.metadata = metadata
	host.notify()
}

fn format_image_size(size u64, unit ImageFileSizeUnit, mut host ImageInfoHost) string {
	return host.format_file_size(size, unit == .decimal)
}

fn format_name(format projectimagestore.ImageFormat) string {
	if format.kind == .svg { return 'SVG' }
	return match format.raster {
		.png { 'PNG' }
		.jpeg { 'JPEG' }
		.gif { 'GIF' }
		.webp { 'WebP' }
		.tiff { 'TIFF' }
		.bmp { 'BMP' }
		.ico { 'ICO' }
		.avif { 'Avif' }
		else { 'Unknown' }
	}
}

pub fn (info &ImageInfo) label_text(unit ImageFileSizeUnit, mut host ImageInfoHost) ?string {
	metadata := info.metadata or { return none }
	mut components := []string{cap: 4}
	components << '${metadata.width}x${metadata.height}'
	components << format_image_size(metadata.file_size, unit, mut host)
	if colors := metadata.colors {
		components << '${colors.channels} channels, ${colors.bits_per_pixel()} bits per pixel'
	}
	components << format_name(metadata.format)
	return components.join(' • ')
}

// Render directly into V UI; no GPUI element is required. Absence represents
// the original hidden div.
pub fn (info &ImageInfo) render(unit ImageFileSizeUnit, frame ui.Rect, mut host ImageInfoHost) ?ui.Element {
	text := info.label_text(unit, mut host) or { return none }
	return ui.label('image-info', text, frame, ui.TextStyle{size: 12})
}

pub fn (mut info ImageInfo) set_active_pane_item(image_view ?u64, mut host ImageInfoHost) {
	info.observe_active_image = none
	info.observe_image_item = none
	if view := image_view {
		info.update_metadata(view, mut host)
		info.observe_active_image = host.observe_active_image(view)
	} else {
		info.metadata = none
	}
	host.notify()
}

pub fn (_ &ImageInfo) hide_setting() ?bool {
	// The image info is only visible when an image viewer item is active.
	return none
}
