module primitivesbench

import math
import sync.arc

pub fn (case &Case) str() string {
	if case.pattern.kind == .random { return 'random-${case.count}-seed-${case.pattern.seed}' }
	return '${case.pattern.kind}-${case.count}'
}

pub fn cases(seeds &SeedServices) []Case {
	explicit := OwnedSeeds{}
	defer { drop_owned(explicit) }
	values := OwnedSeeds{ values: seeds.api.calculate_seeds(2, &explicit.values) }
	defer { drop_owned(values) }
	// There are exactly three groups of seeds followed by six fixed patterns.
	// Reserve their full size so no obsolete growth buffers remain retained.
	mut result := []Case{cap: 3 * (values.values.len + 6)}
	for count in [256, 1024, 4096] {
		for seed in values.values {
			result << Case{ pattern: Pattern{ kind: .random, seed: seed }, count: count }
		}
		for kind in [PatternKind.grid, .stripes, .overlap, .nested, .clusters, .overlay] {
			result << Case{ pattern: Pattern{ kind: kind }, count: count }
		}
	}
	return result
}

pub fn triangle(bounds Bounds, mut services FixtureServices) ?Path {
	return services.api.build_path(Path{
		fill:     true
		closed:   true
		vertices: [bounds.origin, Point{ x: bounds.origin.x + bounds.size.width, y: bounds.origin.y },
			Point{ x: bounds.origin.x + bounds.size.width / 2, y: bounds.origin.y + bounds.size.height }]
	})
}

pub fn random_rectangles(seed u64, count int, extent f32, mut services FixtureServices) arc.Arc[RectangleSet] {
	mut rng := services.api.new_rng(seed)
	defer { drop_owned(rng) }
	// Log-uniform sizes: mostly small primitives, with a long tail of large ones that
	// overlap many others, as in a real window.
	smallest := f32(math.log(2))
	largest := f32(math.log(f64(extent * 0.6)))
	mut result := []Rectangle{cap: count}
	for _ in 0 .. count {
		width := f32(math.exp(f64(rng.uniform_f32(smallest, largest))))
		height := f32(math.exp(f64(rng.uniform_f32(smallest, largest))))
		bounds := Bounds{
			origin: Point{ x: 32 + rng.uniform_f32(0, extent - width), y: 32 + rng.uniform_f32(0, extent - height) }
			size:   Size{ width: width, height: height }
		}
		color := Color{ h: rng.uniform_f32(0, 1), s: 0.8, l: 0.5, a: 1 }
		choice := rng.range_int(0, 20)
		mut kind := Kind(QuadKind{})
		if choice < 9 {
			kind = QuadKind{}
		} else if choice < 11 {
			kind = ShadowKind{}
		} else if choice < 13 {
			kind = UnderlineKind{}
		} else if choice < 16 {
			if path := triangle(bounds, mut services) {
				painted := services.api.prepare_path(path.clone(), 1, scene_content_mask(), color)
				kind = PathKind{ path: path, painted: painted }
			}
		} else {
			length := rng.range_int(1, 12)
			text := 'Ag3 Wq7 fixture'
			// Ownership mode returns an owned substring; move it into the shared
			// string instead of allocating and abandoning an extra clone.
			kind = TextKind{ text: arc.new(text[..length]) }
		}
		result << Rectangle{ bounds: bounds, background: color, color: color, kind: kind }
	}
	return rectangle_set(result)
}

pub fn rectangles(case &Case, extent f32, mut services FixtureServices) arc.Arc[RectangleSet] {
	if case.pattern.kind == .random {
		return random_rectangles(case.pattern.seed, case.count, extent, mut services)
	}
	columns := int(math.ceil(math.sqrt(f64(f32(case.count)))))
	cell := extent / f32(columns)
	stripe_count := int(math.floor(f64(extent / 4)))
	mut result := []Rectangle{cap: case.count}
	for index in 0 .. case.count {
		grid_origin := Point{ x: 32 + f32(index % columns) * cell, y: 32 + f32(index / columns) * cell }
		bounds := match case.pattern.kind {
			.grid { Bounds{ origin: grid_origin, size: Size{ width: cell * 0.4, height: cell * 0.4 } } }
			.stripes {
				Bounds{ origin: Point{ x: 32, y: 32 + f32(index % stripe_count) * 4 }, size: Size{ width: extent, height: 2 } }
			}
			.overlap {
				Bounds{ origin: Point{ x: 32, y: 32 }, size: Size{ width: extent, height: extent } }
			}
			.nested {
				inset := extent * 0.3 * f32(index) / f32(case.count)
				Bounds{ origin: Point{ x: 32 + inset, y: 32 + inset }, size: Size{ width: extent - 2 * inset, height: extent - 2 * inset } }
			}
			.clusters {
				origin := 32 + f32(index % 2) * extent * 0.55
				Bounds{ origin: Point{ x: origin, y: origin }, size: Size{ width: extent * 0.4, height: extent * 0.4 } }
			}
			.overlay {
				if index % 64 == 0 {
					Bounds{ origin: Point{ x: 32, y: 32 }, size: Size{ width: extent, height: extent } }
				} else {
					Bounds{ origin: grid_origin, size: Size{ width: cell * 0.4, height: cell * 0.4 } }
				}
			}
			.random {
				Bounds{ origin: grid_origin, size: Size{ width: cell * 0.4, height: cell * 0.4 } }
			}
		}
		color := Color{ h: f32(index) / f32(case.count), s: 1, l: 0.5, a: 1 }
		result << Rectangle{ bounds: bounds, background: color, color: color, kind: QuadKind{} }
	}
	return rectangle_set(result)
}
