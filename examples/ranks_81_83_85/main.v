module main

import modules.agent.completionprovider
import modules.gpui.geometry
import modules.application.visualtestrunner

fn main() {
	line := '@file src/main.v'.to_owned()
	modes := [completionprovider.PromptContextType.file]
	mention := completionprovider.parse_mention(&line, 0, &modes) or {
		panic('file mention was not recognized')
	}
	assert mention.mode.present && mention.mode.value == .file
	assert mention.argument.value == 'src/main.v'
	assert mention.source_range.end == line.len
	println('Completion provider: borrowed mention parsing passed')

	viewport := geometry.bounds(geometry.point(geometry.px(10), geometry.px(20)),
		geometry.size(geometry.px(100), geometry.px(50)))
	inside := geometry.point(geometry.px(109), geometry.px(69))
	edge := geometry.point(geometry.px(110), geometry.px(70))
	assert viewport.contains(&inside)
	assert !viewport.contains(&edge)
	println('Geometry: unit-preserving half-open bounds passed')

	actual := visualtestrunner.Image{
		width:  1
		height: 1
		pixels: [[u8(10), 20, 30, 255]!]
	}
	expected := visualtestrunner.Image{
		width:  1
		height: 1
		pixels: [[u8(12), 18, 32, 253]!]
	}
	comparison := visualtestrunner.compare_images(&actual, &expected)
	assert comparison.match_percentage == 1.0
	assert comparison.diff_pixel_count == 0
	assert actual.pixels[0][0] == 10
	println('Visual test runner: borrowed RGBA comparison passed')
}
