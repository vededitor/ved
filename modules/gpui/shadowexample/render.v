// SPDX-License-Identifier: Apache-2.0
module shadowexample

pub fn (view &Shadow) render() Div {
	mut rows := []Div{}
	rows << row([
		example('Square', square().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded 4', rounded_small().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded 8', rounded_medium().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded 16', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Circle', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
	], false)
	rows << row([
		example('None', base()),
		example('2X Small', base().with_shadows(preset_shadows('shadow_2xs'))),
		example('Extra Small', base().with_shadows(preset_shadows('shadow_xs'))),
		example('Small', base().with_shadows(preset_shadows('shadow_sm'))),
		example('Medium', base().with_shadows(preset_shadows('shadow_md'))),
		example('Large', base().with_shadows(preset_shadows('shadow_lg'))),
		example('Extra Large', base().with_shadows(preset_shadows('shadow_xl'))),
		example('2X Large', base().with_shadows(preset_shadows('shadow_2xl'))),
	], true)
	rows << row([
		example('Blur 0', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 } }])),
		example('Blur 2', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 2.0 }])),
		example('Blur 4', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 4.0 }])),
		example('Blur 8', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0 }])),
		example('Blur 16', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 16.0 }])),
	], false)
	rows << row([
		example('Spread 0', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0 }])),
		example('Spread 2', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 }])),
		example('Spread 4', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 4.0 }])),
		example('Spread 8', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 8.0 }])),
		example('Spread 16', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 16.0 }])),
	], false)
	rows << row([
		example('Square Spread 0', square().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0 }])),
		example('Square Spread 8', square().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 8.0 }])),
		example('Square Spread 16', square().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 16.0 }])),
	], false)
	rows << row([
		example('Rounded Large Spread 0', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded Large Spread 8', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 8.0 }])),
		example('Rounded Large Spread 16', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.3 }, blur_radius: 8.0, spread_radius: 16.0 }])),
	], false)
	rows << row([
		example('Left', base().with_shadows([BoxShadow{ x: -8.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Right', base().with_shadows([BoxShadow{ x: 8.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Top', base().with_shadows([BoxShadow{ x: 0.0, y: -8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Bottom', base().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
	], false)
	rows << row([
		example('Square Left', square().with_shadows([BoxShadow{ x: -8.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Square Right', square().with_shadows([BoxShadow{ x: 8.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Square Top', square().with_shadows([BoxShadow{ x: 0.0, y: -8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Square Bottom', square().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
	], false)
	rows << row([
		example('Rounded Large Left', rounded_large().with_shadows([BoxShadow{ x: -8.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded Large Right', rounded_large().with_shadows([BoxShadow{ x: 8.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded Large Top', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: -8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
		example('Rounded Large Bottom', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.5, l: 0.5, a: 0.3 }, blur_radius: 8.0 }])),
	], false)
	rows << row([
		example('Circle Multiple', base().with_shadows([
			BoxShadow{ x: 0.0, y: -12.0, color: Hsla{ h: 0.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: 12.0, y: 0.0, color: Hsla{ h: 60.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: 0.0, y: 12.0, color: Hsla{ h: 120.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: -12.0, y: 0.0, color: Hsla{ h: 240.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
		])),
		example('Square Multiple', square().with_shadows([
			BoxShadow{ x: 0.0, y: -12.0, color: Hsla{ h: 0.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: 12.0, y: 0.0, color: Hsla{ h: 60.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: 0.0, y: 12.0, color: Hsla{ h: 120.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: -12.0, y: 0.0, color: Hsla{ h: 240.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
		])),
		example('Rounded Large Multiple', rounded_large().with_shadows([
			BoxShadow{ x: 0.0, y: -12.0, color: Hsla{ h: 0.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: 12.0, y: 0.0, color: Hsla{ h: 60.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: 0.0, y: 12.0, color: Hsla{ h: 120.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
			BoxShadow{ x: -12.0, y: 0.0, color: Hsla{ h: 240.0 / 360.0, s: 1.0, l: 0.5, a: 0.3 }, blur_radius: 8.0, spread_radius: 2.0 },
		])),
	], false)
	rows << row([
		example('Inset basic', base().with_shadows([BoxShadow{ x: 0.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.5 }, blur_radius: 12.0, inset: true }])),
		example('Inset offset', base().with_shadows([BoxShadow{ x: 6.0, y: 6.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.5 }, blur_radius: 8.0, inset: true }])),
		example('Inset spread', base().with_shadows([BoxShadow{ x: 0.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.5 }, blur_radius: 4.0, spread_radius: 8.0, inset: true }])),
		example('Inset rounded', rounded_large().with_shadows([BoxShadow{ x: 0.0, y: 4.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.5 }, blur_radius: 10.0, spread_radius: 2.0, inset: true }])),
		example('Inset sharp', square().with_shadows([BoxShadow{ x: 0.0, y: 0.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.6 }, spread_radius: 6.0, inset: true }])),
	], true)
	rows << row([
		example('Drop + Inset', rounded_medium().with_shadows([
			BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.25 }, blur_radius: 12.0 },
			BoxShadow{ x: 0.0, y: 2.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.4 }, blur_radius: 4.0, inset: true },
		])),
	], true)
	return Div{ id: 'shadow-example', style: Style{ overflow_y_scroll: true, width_full: true, height_full: true, background: Hsla{ l: 1, a: 1 }, text_xs: true }, children: [Div{ style: Style{ flex: true, column: true, width_full: true }, children: rows }] }
}
