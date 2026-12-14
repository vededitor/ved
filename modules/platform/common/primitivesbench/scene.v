module primitivesbench

/// Stands in for one glyph's atlas tile. Spread over a few textures, as glyphs of
/// different sizes and fonts are, so batching by texture is exercised.
pub fn glyph_tile(index int) AtlasTile {
	return AtlasTile{
		texture_id: AtlasTextureId{ index: u32(index % 3), kind: .monochrome }
		tile_id:    u32(index)
		padding:    0
		origin:     PixelPoint{}
		size:       PixelSize{ width: 16, height: 16 }
	}
}

pub fn scene_content_mask() Bounds {
	return Bounds{ origin: Point{}, size: Size{ width: 1024, height: 1024 } }
}

pub fn build_scene(mut target Scene, rectangles &RectangleSet) {
	insert_primitives(mut target, rectangles)
	target.api.finish()
}

pub fn insert_primitives(mut target Scene, rectangles &RectangleSet) {
	target.api.clear()
	content_mask := scene_content_mask()
	for index in 0 .. rectangles.items.len {
		rectangle := &rectangles.items[index]
		// Both source scale factors are 1, so bounds and mask remain unchanged.
		bounds := Bounds{
			origin: Point{ x: rectangle.bounds.origin.x, y: rectangle.bounds.origin.y }
			size:   Size{ width: rectangle.bounds.size.width, height: rectangle.bounds.size.height }
		}
		match rectangle.kind {
			QuadKind {
				target.api.insert(Quad{
					order:        0
					bounds:       bounds
					content_mask: content_mask
					background:   rectangle.background
				})
			}
			ShadowKind {
				target.api.insert(Shadow{
					order:              0
					blur_radius:        6
					bounds:             Bounds{
						origin: Point{ x: bounds.origin.x - 18, y: bounds.origin.y - 18 }
						size:   Size{ width: bounds.size.width + 36, height: bounds.size.height + 36 }
					}
					content_mask:       content_mask
					color:              rectangle.color
					shape_bounds:       bounds
					shape_corner_radii: [f32(4), 4, 4, 4]!
					inset:              false
					pad:                0
				})
			}
			UnderlineKind {
				target.api.insert(Underline{
					order:        0
					pad:          0
					bounds:       bounds
					content_mask: content_mask
					color:        rectangle.color
					thickness:    paint_minimum(bounds.size.height, 4)
					wavy:         false
				})
			}
			PathKind { target.api.insert(rectangle.kind.painted.clone()) }
			TextKind {
				glyph_size := paint_minimum(bounds.size.height, 32)
				for glyph in 0 .. rectangle.kind.text.get().len {
					origin := Point{ x: bounds.origin.x + glyph_size * (f32(glyph) * 0.6), y: bounds.origin.y }
					target.api.insert(MonochromeSprite{
						order:        0
						// SpriteAnimationId::NONE is u32::MAX in the pinned GPUI scene.
						animation:    u64(0xffffffff)
						tile:         glyph_tile(index + glyph)
						bounds:       Bounds{ origin: origin, size: Size{ width: glyph_size * 0.6, height: glyph_size } }
						content_mask: content_mask
						color:        rectangle.color
					})
				}
			}
		}
	}
}
