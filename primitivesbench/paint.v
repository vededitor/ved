module primitivesbench

pub fn paint(rectangle &Rectangle, mut target Painter) {
	match rectangle.kind {
		QuadKind {
			target.api.paint_quad(QuadPaint{ bounds: rectangle.bounds, background: rectangle.background })
		}
		ShadowKind {
			shadows := [BoxShadow{
				color:         rectangle.color
				offset:        Point{ x: 0, y: 2 }
				blur_radius:   6
				spread_radius: 0
				inset:         false
			}]
			defer { drop_owned(shadows) }
			target.api.paint_drop_shadows(rectangle.bounds, 4, &shadows)
		}
		UnderlineKind {
			style := UnderlineStyle{
				thickness: paint_minimum(rectangle.bounds.size.height, 4)
				color:     rectangle.color
				wavy:      false
			}
			target.api.paint_underline(rectangle.bounds.origin, rectangle.bounds.size.width, &style)
		}
		PathKind { target.api.paint_path(rectangle.kind.path.clone(), rectangle.color) }
		TextKind {
			// Shaped every frame, as the text element does; the line layout cache makes
			// repeated shaping a lookup.
			font_size := if rectangle.bounds.size.height < 8 {
				f32(8)
			} else {
				paint_minimum(rectangle.bounds.size.height, 32)
			}
			run := TextRun{ len: rectangle.kind.text.get().len, font: target.api.font(), color: rectangle.color }
			line := target.api.shape_line(rectangle.kind.text.clone(), font_size, run)
			// The current compiler can omit lexical release after mutable interface
			// calls. This scoped owner mirrors the Rust shaped line's lifetime.
			defer { drop_owned(line) }
			target.api.paint_line(&line, rectangle.bounds.origin, font_size, .left) or {
				target.api.log_error('failed to paint text: ${err.msg()}')
				drop_owned(err)
			}
		}
	}
}

fn paint_minimum(a f32, b f32) f32 { return if a < b { a } else { b } }
