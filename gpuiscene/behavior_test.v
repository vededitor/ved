module gpuiscene

import math
import sync.arc

fn square(x f32) Bounds { return Bounds{x, 0, 10, 10} }

fn quad_at(x f32) Quad { return Quad{ bounds: square(x), content_mask: ContentMask{square(x)} } }

fn underline_at(x f32) Underline {
	return Underline{ bounds: square(x), content_mask: ContentMask{square(x)}, thickness: 1 }
}

fn labels(scene &Scene) []string {
	mut iterator := scene.batches()
	mut result := []string{}
	for {
		batch := iterator.next() or { break }
		result << batch.label()
	}
	return result
}

fn test_native_view_splits_layer() {
	mut scene := new_scene()
	scene.push_layer()
	scene.insert_primitive(quad_at(0))
	scene.insert_primitive(PaintNativeView{ id: 1, hitbox_id: 1, bounds: square(0), content_mask: ContentMask{square(0)} })
	scene.insert_primitive(quad_at(0))
	scene.insert_primitive(quad_at(20))
	scene.pop_layer()
	scene.finish()
	assert labels(&scene) == ['quads (1)', 'native views (1)', 'quads (2)']
}

fn test_first_painted_native_view_survives_draw_sort() {
	mut scene := new_scene()
	scene.insert_primitive(underline_at(0))
	scene.insert_primitive(quad_at(0))
	scene.insert_primitive(PaintNativeView{ id: 1, hitbox_id: 10, bounds: square(0), content_mask: ContentMask{square(0)} })
	scene.insert_primitive(PaintNativeView{ id: 1, hitbox_id: 11, bounds: square(20), content_mask: ContentMask{square(20)} })
	scene.finish()
	assert scene.native_views.len == 1
	assert scene.native_views[0].hitbox_id == 10
	assert scene.native_views[0].bounds == square(0)
}

fn test_layers_above_prior_paint() {
	mut scene := new_scene()
	scene.insert_primitive(quad_at(0))
	scene.push_layer()
	scene.insert_primitive(underline_at(0))
	scene.insert_primitive(underline_at(5))
	scene.pop_layer()
	scene.insert_primitive(quad_at(5))
	scene.finish()
	assert labels(&scene) == ['quads (1)', 'underlines (2)', 'quads (1)']
}

fn test_nested_layers_draw_above_parent_and_stable_with_same_kind() {
	mut scene := new_scene()
	scene.push_layer()
	scene.insert_primitive(quad_at(0))
	scene.push_layer()
	scene.insert_primitive(quad_at(5))
	scene.pop_layer()
	scene.insert_primitive(quad_at(8))
	scene.pop_layer()
	scene.finish()
	assert labels(&scene) == ['quads (3)']
	assert scene.quads[0].bounds == square(0)
	assert scene.quads[1].bounds == square(8)
	assert scene.quads[2].bounds == square(5)
	scene.clear()
	assert scene.len() == 0
	assert labels(&scene).len == 0
}

fn test_clipping_and_transform_bounds() {
	mut scene := new_scene()
	assert !scene.try_insert_primitive(Quad{ bounds: square(30), content_mask: ContentMask{square(0)} })
	assert scene.len() == 0
	matrix := unit_matrix().translate(Point{5, 7}).rotate(f32(math.pi / 2))
	transformed := matrix.transform_bounds(Bounds{0, 0, 2, 3})
	assert math.abs(transformed.x - 2) < 0.0001
	assert math.abs(transformed.y - 7) < 0.0001
	assert math.abs(transformed.width - 3) < 0.0001
	assert math.abs(transformed.height - 2) < 0.0001
	assert unit_matrix().compose(unit_matrix()) == unit_matrix()
	assert unit_matrix().scale(Size{2, 3}).apply(Point{4, 5}) == Point{8, 15}
}

fn test_depth_scale_and_padded_boolean() {
	assert quad_depth_scale(0) == 1
	assert quad_depth_scale(1) == 0.5
	assert quad_depth_scale(2) == 0.25
	assert quad_depth_scale(0xffffffffffffffff) == f32(1) / 16777216
	assert quad_depth(1, 0.25) == 0.5
	assert quad_depth(10, 0.25) == 1
	assert padded_bool(true).as_bool()
	assert !padded_bool(false).as_bool()
}

fn pose_at_time(_ &TimedTransformation, elapsed u64) TransformationPose {
	return TransformationPose{ translation: Point{f32(elapsed), 0}, alpha: 0.5 }
}

fn test_animation_replay_assigns_new_scene_ids_and_sorted_indices() {
	mut old := new_scene()
	animation := new_sprite_animation(TimedTransformation{ min_interval: 20, pose_at: pose_at_time }, Point{}, 1)
	old.insert_animated_sprite(MonochromeSprite{ bounds: square(0), content_mask: ContentMask{Bounds{-100, -100, 300, 300}}, color: Hsla{ a: 0.8 } }, animation)
	old.finish()
	old.advance_animations(4)
	assert old.monochrome_sprites[0].transformation.translation[0] == 4
	assert old.monochrome_sprites[0].color.a == f32(0.4)
	assert (old.animation_frame_interval() or { 99 }) == 20
	mut scene := new_scene()
	scene.replay(IndexRange{0, old.len()}, &old)
	scene.finish()
	scene.advance_animations(7)
	assert scene.monochrome_sprites[0].transformation.translation[0] == 7
	assert scene.monochrome_sprites[0].color.a == f32(0.4)
	assert scene.animations[0].sprite_index == 0
}

fn test_texture_batches_preserve_ordering_thresholds() {
	mut scene := new_scene()
	for texture in [u32(3), 1, 3] {
		x := f32(scene.len() * 20)
		scene.insert_primitive(MonochromeSprite{ bounds: square(x), content_mask: ContentMask{square(x)}, tile: AtlasTile{ texture_id: AtlasTextureId{ index: texture } } })
	}
	scene.finish()
	assert labels(&scene) == ['monochrome sprites (1) on atlas 1', 'monochrome sprites (2) on atlas 3']
}

struct TestPath {}

fn (_ &TestPath) even_odd() bool { return true }

fn (_ &TestPath) bin(scale f32) PathTiles {
	return PathTiles{
		original_bounds: Bounds{0, 0, 20 * scale, 10 * scale}
		curves:          [PathCurve{ sign: 1 }]
		tiles:           [
			PathTile{ curve_count: 1, top_left: Point{0, 0}, bottom_right: Point{10 * scale, 10 * scale} },
			PathTile{ curve_count: 1, top_left: Point{10 * scale, 0}, bottom_right: Point{20 * scale, 10 * scale} },
		]
	}
}

fn test_path_shared_tiles_clipping_and_append_offsets() {
	path := new_painted_path(TestPath{}, 2, ContentMask{square(0)}, Background{})
	copy := path.clone()
	assert arc.ptr_eq(&path.tiles, &copy.tiles)
	assert path.tile_count() == 1
	assert path.paint.even_odd.as_bool()
	mut paints := []PathPaint{}
	mut curves := [PathCurve{}]
	mut tiles := []PathTile{}
	path.append_to(mut paints, mut curves, mut tiles)
	copy.append_to(mut paints, mut curves, mut tiles)
	assert paints.len == 2 && curves.len == 3 && tiles.len == 2
	assert tiles[0].curve_start == 1 && tiles[1].curve_start == 2
	assert tiles[0].paint == 0 && tiles[1].paint == 1
}

__global image_releases int

fn release_image(handle u64) {
	assert handle == 42
	image_releases++
}

fn create_and_clear_surface() {
	mut scene := new_scene()
	image := new_surface_image(42, release_image)
	weak := image.downgrade()
	scene.insert_primitive(PaintSurface{ bounds: square(0), content_mask: ContentMask{square(0)}, image_buffer: [image] })
	assert image_is_alive(&weak)
	scene.finish()
	scene.clear()
	assert !image_is_alive(&weak)
}

fn test_native_surface_has_exact_release() {
	image_releases = 0
	create_and_clear_surface()
	assert image_releases == 1
}

fn image_is_alive(weak &arc.Weak[SurfaceImage]) bool {
	if owned := weak.upgrade() {
		return owned.get().native_handle() == 42
	}
	return false
}

fn clip_surface_immediately() {
	mut scene := new_scene()
	image := new_surface_image(42, release_image)
	weak := image.downgrade()
	assert !scene.try_insert_primitive(PaintSurface{ bounds: square(20), content_mask: ContentMask{square(0)}, image_buffer: [image] })
	assert !image_is_alive(&weak)
}

fn test_clipped_native_resource_is_released() {
	image_releases = 0
	clip_surface_immediately()
	assert image_releases == 1
}
