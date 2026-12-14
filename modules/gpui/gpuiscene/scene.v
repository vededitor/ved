// SPDX-License-Identifier: Apache-2.0
module gpuiscene

import modules.gpui.boundstree

struct StartLayer {}

struct EndLayer {}

struct PrimitiveOwner implements Owned {
	primitive Primitive
}

struct PrimitivePaint {
	primitive Primitive
}

type PaintOperation = StartLayer | EndLayer | PrimitivePaint

struct Layer {
mut:
	primitives      []IndexRange
	bounds          Bounds
	max_kind        PrimitiveKind = .shadow
	max_shared_kind PrimitiveKind = .native_view
	has_native_view bool
}

pub struct Scene implements Owned {
mut:
	paint_operations []PaintOperation
	primitive_bounds boundstree.BoundsTree[f32]
	layer_stack      []int
	layers           []Layer
	animations       []SpriteAnimation
pub mut:
	shadows            []Shadow
	quads              []Quad
	paths              []PaintedPath
	underlines         []Underline
	monochrome_sprites []MonochromeSprite
	subpixel_sprites   []SubpixelSprite
	polychrome_sprites []PolychromeSprite
	surfaces           []PaintSurface
	native_views       []PaintNativeView
}

pub fn new_scene() Scene { return Scene{} }

pub fn (mut scene Scene) clear() {
	scene.paint_operations.clear()
	scene.primitive_bounds.clear()
	scene.layer_stack.clear()
	scene.layers.clear()
	scene.paths.clear()
	scene.shadows.clear()
	scene.quads.clear()
	scene.underlines.clear()
	scene.monochrome_sprites.clear()
	scene.subpixel_sprites.clear()
	scene.polychrome_sprites.clear()
	scene.surfaces.clear()
	scene.native_views.clear()
	scene.animations.clear()
}

pub fn (scene &Scene) len() int { return scene.paint_operations.len }

pub fn (mut scene Scene) insert_animated_sprite(sprite MonochromeSprite, animation SpriteAnimation) {
	mut inserted := sprite
	mut moving := animation
	inserted.animation = SpriteAnimationId{u32(scene.animations.len)}
	moving.base_color = sprite.color
	if scene.try_insert_primitive(inserted) { scene.animations << moving }
}

pub fn (scene &Scene) animation_frame_interval() ?u64 {
	if scene.animations.len == 0 { return none }
	mut interval := u64(0xffffffffffffffff)
	for animation in scene.animations {
		current := animation.transformation.min_interval or { u64(0) }
		if current < interval { interval = current }
	}
	return interval
}

pub fn (mut scene Scene) advance_animations(elapsed u64) {
	for animation in scene.animations {
		index := animation.sprite_index
		if index < 0 || index >= scene.monochrome_sprites.len { continue }
		pose := animation.transformation.pose_at(&animation.transformation, elapsed)
		scene.monochrome_sprites[index].transformation = pose.into_matrix(animation.center, animation.scale_factor)
		scene.monochrome_sprites[index].color = animation.base_color.opacity(pose.alpha)
	}
}

pub fn (mut scene Scene) push_layer() {
	scene.layer_stack << scene.layers.len
	scene.layers << Layer{}
	scene.paint_operations << StartLayer{}
}

pub fn (mut scene Scene) pop_layer() {
	if scene.layer_stack.len > 0 { scene.layer_stack.pop() }
	if scene.layer_stack.len == 0 {
		for scene.layers.len > 0 {
			layer := scene.layers.pop_left()
			scene.insert_layer(layer)
		}
	}
	scene.paint_operations << EndLayer{}
}

fn (mut scene Scene) order_for(bounds Bounds, kind PrimitiveKind, shared PrimitiveKind) u32 {
	return scene.primitive_bounds.insert(boundstree.Bounds[f32]{ x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height }, boundstree.PrimitiveKind(u8(kind)), boundstree.PrimitiveKind(u8(shared)))
}

fn (scene &Scene) copied_primitive(index int) ?Primitive {
	operation := &scene.paint_operations[index]
	if operation is PrimitivePaint { return operation.primitive.clone() }
	return none
}

fn (mut scene Scene) insert_layer(layer Layer) {
	if layer.primitives.len == 0 { return }
	if layer.has_native_view {
		scene.insert_layer_around_native_views(layer)
		return
	}
	order := scene.order_for(layer.bounds, layer.max_kind, layer.max_shared_kind)
	for range in layer.primitives {
		for index in range.start .. range.end {
			primitive := scene.copied_primitive(index) or { continue }
			scene.push_primitive(primitive, order)
		}
	}
}

fn (mut scene Scene) insert_layer_around_native_views(layer Layer) {
	mut part := []Primitive{}
	for range in layer.primitives {
		for index in range.start .. range.end {
			primitive := scene.copied_primitive(index) or { continue }
			if primitive.kind() == .native_view {
				scene.insert_layer_part(part)
				part = []Primitive{}
				scene.insert_layer_part([primitive])
			} else {
				part << primitive
			}
		}
	}
	scene.insert_layer_part(part)
}

fn (mut scene Scene) insert_layer_part(primitives []Primitive) {
	if primitives.len == 0 { return }
	mut bounds := primitives[0].clipped_bounds()
	mut max_kind := PrimitiveKind.shadow
	mut max_shared_kind := PrimitiveKind.native_view
	for primitive in primitives {
		kind := primitive.kind()
		bounds = bounds.join(primitive.clipped_bounds())
		if int(kind) > int(max_kind) { max_kind = kind }
		shared := kind.max_shared_kind()
		if int(shared) < int(max_shared_kind) { max_shared_kind = shared }
	}
	order := scene.order_for(bounds, max_kind, max_shared_kind)
	mut owned := primitives
	for owned.len > 0 { scene.push_primitive(owned.pop_left(), order) }
}

pub fn (mut scene Scene) insert_primitive(primitive Primitive) {
	scene.try_insert_primitive(primitive)
}

pub fn (mut scene Scene) try_insert_primitive(primitive Primitive) bool {
	owner := PrimitiveOwner{ primitive: primitive }

	clipped_bounds := owner.primitive.clipped_bounds()
	if clipped_bounds.is_empty() { return reject_primitive(owner) }
	kind := owner.primitive.kind()
	mut in_layer := false
	if scene.layer_stack.len > 0 {
		index := scene.layer_stack.last()
		if index >= 0 && index < scene.layers.len {
			in_layer = true
			mut layer := &scene.layers[index]
			layer.bounds = layer.bounds.join(clipped_bounds)
			if int(kind) > int(layer.max_kind) { layer.max_kind = kind }
			shared := kind.max_shared_kind()
			if int(shared) < int(layer.max_shared_kind) { layer.max_shared_kind = shared }
			layer.has_native_view = layer.has_native_view || kind == .native_view
			operation_index := scene.paint_operations.len
			last := layer.primitives.len - 1
			if last >= 0 && layer.primitives[last].end == operation_index {
				layer.primitives[last].end++
			} else {
				layer.primitives << IndexRange{operation_index, operation_index + 1}
			}
		}
	}
	if !in_layer {
		order := scene.order_for(clipped_bounds, kind, kind.max_shared_kind())
		scene.push_primitive(owner.primitive.clone(), order)
	}
	scene.paint_operations << PrimitivePaint{owner.primitive}
	return true
}

fn (mut scene Scene) push_primitive(primitive Primitive, order u32) {
	owner := PrimitiveOwner{ primitive: primitive }
	match owner.primitive {
		Shadow { scene.shadows << Shadow{ ...owner.primitive, order: order } }
		Quad { scene.quads << Quad{ ...owner.primitive, order: order } }
		PaintedPath {
			mut path := owner.primitive
			path.order = order
			scene.paths << path
		}
		Underline { scene.underlines << Underline{ ...owner.primitive, order: order } }
		MonochromeSprite {
			scene.monochrome_sprites << MonochromeSprite{ ...owner.primitive, order: order }
		}
		SubpixelSprite {
			scene.subpixel_sprites << SubpixelSprite{ ...owner.primitive, order: order }
		}
		PolychromeSprite {
			scene.polychrome_sprites << PolychromeSprite{ ...owner.primitive, order: order }
		}
		PaintSurface {
			mut surface := owner.primitive
			surface.order = order
			scene.surfaces << surface
		}
		PaintNativeView {
			scene.native_views << PaintNativeView{ ...owner.primitive, order: order }
		}
	}
}

pub fn (mut scene Scene) replay(range IndexRange, prev &Scene) {
	assert range.start >= 0 && range.end <= prev.paint_operations.len && range.end >= range.start
	for index in range.start .. range.end {
		operation := &prev.paint_operations[index]
		match operation {
			StartLayer { scene.push_layer() }
			EndLayer { scene.pop_layer() }
			PrimitivePaint {
				primitive := &operation.primitive
				if primitive is MonochromeSprite {
					animation := u64(primitive.animation.value)
					if animation < u64(prev.animations.len) {
						scene.insert_animated_sprite(primitive, prev.animations[int(animation)])
						continue
					}
				}
				scene.insert_primitive(primitive.clone())
			}
		}
	}
}

struct SortKey {
	key u64
mut:
	source int
}

pub struct SortPair {
pub:
	major u32
	minor u32
}

fn sort_in_place[T](mut primitives []T, mut keys []SortKey, key fn (&T) SortPair) {
	mut sorted := true
	for index in 1 .. primitives.len {
		a := key(&primitives[index - 1])
		b := key(&primitives[index])
		if a.major > b.major || (a.major == b.major && a.minor > b.minor) {
			sorted = false
			break
		}
	}
	if sorted { return }
	keys.clear()
	for index, primitive in primitives {
		pair := key(&primitive)
		keys << SortKey{(u64(pair.major) << 32) | u64(pair.minor), index}
	}
	keys.sort_with_compare(fn (a &SortKey, b &SortKey) int {
		if a.key < b.key { return -1 }
		if a.key > b.key { return 1 }
		return a.source - b.source
	})
	for start in 0 .. primitives.len {
		if keys[start].source == start { continue }
		displaced := primitives[start]
		mut target := start
		for {
			source := keys[target].source
			keys[target].source = target
			if source == start {
				primitives[target] = displaced
				break
			}
			primitives[target] = primitives[source]
			target = source
		}
	}
}

pub fn (mut scene Scene) finish() {
	assert scene.layer_stack.len == 0, 'unbalanced scene layers'
	mut keys := []SortKey{}
	sort_in_place(mut scene.shadows, mut keys, fn (p &Shadow) SortPair {
		return SortPair{p.order, 0}
	})
	sort_in_place(mut scene.quads, mut keys, fn (p &Quad) SortPair { return SortPair{p.order, 0} })
	for i in 0 .. scene.paths.len { scene.paths[i].sort_index = i }
	scene.paths.sort_with_compare(fn (a &PaintedPath, b &PaintedPath) int {
		if a.order < b.order { return -1 }
		if a.order > b.order { return 1 }
		return a.sort_index - b.sort_index
	})
	sort_in_place(mut scene.underlines, mut keys, fn (p &Underline) SortPair {
		return SortPair{p.order, 0}
	})
	sort_in_place(mut scene.monochrome_sprites, mut keys, fn (p &MonochromeSprite) SortPair {
		return SortPair{p.order, p.tile.texture_id.index}
	})
	sort_in_place(mut scene.subpixel_sprites, mut keys, fn (p &SubpixelSprite) SortPair {
		return SortPair{p.order, p.tile.texture_id.index}
	})
	sort_in_place(mut scene.polychrome_sprites, mut keys, fn (p &PolychromeSprite) SortPair {
		return SortPair{p.order, p.tile.texture_id.index}
	})
	for i in 0 .. scene.surfaces.len { scene.surfaces[i].sort_index = i }
	scene.surfaces.sort_with_compare(fn (a &PaintSurface, b &PaintSurface) int {
		if a.order < b.order { return -1 }
		if a.order > b.order { return 1 }
		return a.sort_index - b.sort_index
	})
	sort_in_place(mut scene.native_views, mut keys, fn (p &PaintNativeView) SortPair {
		return SortPair{p.order, 0}
	})
	scene.keep_first_painted_native_views()
	for index, sprite in scene.monochrome_sprites {
		if u64(sprite.animation.value) < u64(scene.animations.len) {
			scene.animations[int(sprite.animation.value)].sprite_index = index
		}
	}
}

fn (mut scene Scene) keep_first_painted_native_views() {
	mut repeated := false
	for index, view in scene.native_views {
		for earlier in scene.native_views[..index] {
			if earlier.id == view.id {
				repeated = true
				break
			}
		}
	}
	if !repeated { return }
	mut first := map[u64]u64{}
	for operation in scene.paint_operations {
		if operation is PrimitivePaint {
			primitive := &operation.primitive
			if primitive is PaintNativeView {
				if primitive.id !in first { first[primitive.id] = primitive.hitbox_id }
			}
		}
	}
	mut kept := []PaintNativeView{}
	for view in scene.native_views {
		if hitbox := first[view.id] {
			if hitbox == view.hitbox_id { kept << view }
		}
	}
	scene.native_views = kept
}

pub fn quad_depth_scale(quad_count u64) f32 {
	count := if quad_count > 0xffffff { u64(0xffffff) } else { quad_count }
	mut denominator := u64(1)
	for denominator < count + 1 { denominator <<= 1 }
	return f32(1) / f32(denominator)
}

pub fn quad_depth(quad_id u32, scale f32) f32 {
	value := f32(quad_id + 1) * scale
	return if value > 1 { f32(1) } else { value }
}

pub struct PrimitiveBatch {
pub:
	kind       PrimitiveKind
	range      IndexRange
	texture_id AtlasTextureId
}

pub fn (batch &PrimitiveBatch) label() string {
	count := batch.range.end - batch.range.start
	return match batch.kind {
		.shadow { 'shadows (${count})' }
		.quad { 'quads (${count})' }
		.path { 'paths (${count})' }
		.underline { 'underlines (${count})' }
		.monochrome_sprite { 'monochrome sprites (${count}) on atlas ${batch.texture_id.index}' }
		.subpixel_sprite { 'subpixel sprites (${count}) on atlas ${batch.texture_id.index}' }
		.polychrome_sprite { 'polychrome sprites (${count}) on atlas ${batch.texture_id.index}' }
		.surface { 'surfaces (${count})' }
		.native_view { 'native views (${count})' }
	}
}

pub struct BatchIterator['a] {
	scene &'a Scene
mut:
	positions [9]int
}

pub fn (scene &'a Scene) batches['a]() BatchIterator['a] {
	return BatchIterator['a]{ scene: scene }
}

fn (scene &Scene) count(kind PrimitiveKind) int {
	return match kind {
		.shadow { scene.shadows.len }
		.quad { scene.quads.len }
		.path { scene.paths.len }
		.underline { scene.underlines.len }
		.monochrome_sprite { scene.monochrome_sprites.len }
		.subpixel_sprite { scene.subpixel_sprites.len }
		.polychrome_sprite { scene.polychrome_sprites.len }
		.surface { scene.surfaces.len }
		.native_view { scene.native_views.len }
	}
}

fn (scene &Scene) order_at(kind PrimitiveKind, index int) u32 {
	return match kind {
		.shadow { scene.shadows[index].order }
		.quad { scene.quads[index].order }
		.path { scene.paths[index].order }
		.underline { scene.underlines[index].order }
		.monochrome_sprite { scene.monochrome_sprites[index].order }
		.subpixel_sprite { scene.subpixel_sprites[index].order }
		.polychrome_sprite { scene.polychrome_sprites[index].order }
		.surface { scene.surfaces[index].order }
		.native_view { scene.native_views[index].order }
	}
}

fn (scene &Scene) texture_at(kind PrimitiveKind, index int) AtlasTextureId {
	return match kind {
		.monochrome_sprite { scene.monochrome_sprites[index].tile.texture_id }
		.subpixel_sprite { scene.subpixel_sprites[index].tile.texture_id }
		.polychrome_sprite { scene.polychrome_sprites[index].tile.texture_id }
		else { AtlasTextureId{} }
	}
}

struct OrderKind {
	order u32
	kind  PrimitiveKind
	valid bool
}

pub fn (mut iterator BatchIterator['a]) next['a]() ?PrimitiveBatch {
	mut heads := []OrderKind{cap: 9}
	for k in 0 .. 9 {
		kind := [PrimitiveKind.shadow, .quad, .path, .underline, .monochrome_sprite, .subpixel_sprite,
			.polychrome_sprite, .surface, .native_view]![k]
		index := iterator.positions[k]
		valid := index < iterator.scene.count(kind)
		heads << OrderKind{if valid {
			iterator.scene.order_at(kind, index)
		} else {
			u32(0xffffffff)
		}, kind, valid}
	}
	heads.sort_with_compare(fn (a &OrderKind, b &OrderKind) int {
		if a.order < b.order { return -1 }
		if a.order > b.order { return 1 }
		return int(a.kind) - int(b.kind)
	})
	first := heads[0]
	second := heads[1]
	if !first.valid { return none }
	kind := first.kind
	start := iterator.positions[int(kind)]
	mut end := start + 1
	texture := iterator.scene.texture_at(kind, start)
	for end < iterator.scene.count(kind) {
		order := iterator.scene.order_at(kind, end)
		if !(order < second.order || (order == second.order && int(kind) < int(second.kind))) {
			break
		}
		if kind in [.monochrome_sprite, .subpixel_sprite, .polychrome_sprite] && iterator.scene.texture_at(kind, end) != texture {
			break
		}
		end++
	}
	iterator.positions[int(kind)] = end
	return PrimitiveBatch{kind, IndexRange{start, end}, texture}
}

// Keep rejection in a consuming scope: the current compiler otherwise treats
// the later successful field move as live on this early return too.
fn reject_primitive(owner PrimitiveOwner) bool {
	_ = owner.primitive.kind()
	return false
}
