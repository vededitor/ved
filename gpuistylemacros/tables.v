module gpuistylemacros

pub fn margin_box_style_prefixes() []BoxStylePrefix {
	return [
		BoxStylePrefix{ prefix: 'm', auto_allowed: true, fields: ['margin.top', 'margin.bottom',
			'margin.left', 'margin.right'], doc_string_prefix: 'Sets the margin of the element. [Docs](https://tailwindcss.com/docs/margin)' },
		BoxStylePrefix{ prefix: 'mt', auto_allowed: true, fields: ['margin.top'], doc_string_prefix: 'Sets the top margin of the element. [Docs](https://tailwindcss.com/docs/margin#add-margin-to-a-single-side)' },
		BoxStylePrefix{ prefix: 'mb', auto_allowed: true, fields: ['margin.bottom'], doc_string_prefix: 'Sets the bottom margin of the element. [Docs](https://tailwindcss.com/docs/margin#add-margin-to-a-single-side)' },
		BoxStylePrefix{ prefix: 'my', auto_allowed: true, fields: ['margin.top', 'margin.bottom'], doc_string_prefix: 'Sets the vertical margin of the element. [Docs](https://tailwindcss.com/docs/margin#add-vertical-margin)' },
		BoxStylePrefix{ prefix: 'mx', auto_allowed: true, fields: ['margin.left', 'margin.right'], doc_string_prefix: 'Sets the horizontal margin of the element. [Docs](https://tailwindcss.com/docs/margin#add-horizontal-margin)' },
		BoxStylePrefix{ prefix: 'ml', auto_allowed: true, fields: ['margin.left'], doc_string_prefix: 'Sets the left margin of the element. [Docs](https://tailwindcss.com/docs/margin#add-margin-to-a-single-side)' },
		BoxStylePrefix{ prefix: 'mr', auto_allowed: true, fields: ['margin.right'], doc_string_prefix: 'Sets the right margin of the element. [Docs](https://tailwindcss.com/docs/margin#add-margin-to-a-single-side)' },
	]
}

pub fn padding_box_style_prefixes() []BoxStylePrefix {
	return [
		BoxStylePrefix{ prefix: 'p', auto_allowed: false, fields: ['padding.top', 'padding.bottom',
			'padding.left', 'padding.right'], doc_string_prefix: 'Sets the padding of the element. [Docs](https://tailwindcss.com/docs/padding)' },
		BoxStylePrefix{ prefix: 'pt', auto_allowed: false, fields: ['padding.top'], doc_string_prefix: 'Sets the top padding of the element. [Docs](https://tailwindcss.com/docs/padding#add-padding-to-a-single-side)' },
		BoxStylePrefix{ prefix: 'pb', auto_allowed: false, fields: ['padding.bottom'], doc_string_prefix: 'Sets the bottom padding of the element. [Docs](https://tailwindcss.com/docs/padding#add-padding-to-a-single-side)' },
		BoxStylePrefix{ prefix: 'px', auto_allowed: false, fields: ['padding.left', 'padding.right'], doc_string_prefix: 'Sets the horizontal padding of the element. [Docs](https://tailwindcss.com/docs/padding#add-horizontal-padding)' },
		BoxStylePrefix{ prefix: 'py', auto_allowed: false, fields: ['padding.top', 'padding.bottom'], doc_string_prefix: 'Sets the vertical padding of the element. [Docs](https://tailwindcss.com/docs/padding#add-vertical-padding)' },
		BoxStylePrefix{ prefix: 'pl', auto_allowed: false, fields: ['padding.left'], doc_string_prefix: 'Sets the left padding of the element. [Docs](https://tailwindcss.com/docs/padding#add-padding-to-a-single-side)' },
		BoxStylePrefix{ prefix: 'pr', auto_allowed: false, fields: ['padding.right'], doc_string_prefix: 'Sets the right padding of the element. [Docs](https://tailwindcss.com/docs/padding#add-padding-to-a-single-side)' },
	]
}

pub fn position_box_style_prefixes() []BoxStylePrefix {
	return [
		BoxStylePrefix{ prefix: 'inset', auto_allowed: true, fields: ['inset.top', 'inset.right',
			'inset.bottom', 'inset.left'], doc_string_prefix: 'Sets the top, right, bottom, and left values of a positioned element. [Docs](https://tailwindcss.com/docs/top-right-bottom-left)' },
		BoxStylePrefix{ prefix: 'top', auto_allowed: true, fields: ['inset.top'], doc_string_prefix: 'Sets the top value of a positioned element. [Docs](https://tailwindcss.com/docs/top-right-bottom-left)' },
		BoxStylePrefix{ prefix: 'bottom', auto_allowed: true, fields: ['inset.bottom'], doc_string_prefix: 'Sets the bottom value of a positioned element. [Docs](https://tailwindcss.com/docs/top-right-bottom-left)' },
		BoxStylePrefix{ prefix: 'left', auto_allowed: true, fields: ['inset.left'], doc_string_prefix: 'Sets the left value of a positioned element. [Docs](https://tailwindcss.com/docs/top-right-bottom-left)' },
		BoxStylePrefix{ prefix: 'right', auto_allowed: true, fields: ['inset.right'], doc_string_prefix: 'Sets the right value of a positioned element. [Docs](https://tailwindcss.com/docs/top-right-bottom-left)' },
	]
}

pub fn box_prefixes() []BoxStylePrefix {
	return [
		BoxStylePrefix{ prefix: 'w', auto_allowed: true, fields: ['size.width'], doc_string_prefix: 'Sets the width of the element. [Docs](https://tailwindcss.com/docs/width)' },
		BoxStylePrefix{ prefix: 'h', auto_allowed: true, fields: ['size.height'], doc_string_prefix: 'Sets the height of the element. [Docs](https://tailwindcss.com/docs/height)' },
		BoxStylePrefix{ prefix: 'size', auto_allowed: true, fields: ['size.width', 'size.height'], doc_string_prefix: 'Sets the width and height of the element.' },
		BoxStylePrefix{ prefix: 'min_size', auto_allowed: true, fields: ['min_size.width',
			'min_size.height'], doc_string_prefix: 'Sets the minimum width and height of the element.' },
		BoxStylePrefix{ prefix: 'min_w', auto_allowed: true, fields: ['min_size.width'], doc_string_prefix: 'Sets the minimum width of the element. [Docs](https://tailwindcss.com/docs/min-width)' },
		// TODO: These don't use the same size ramp as the others
		// see https://tailwindcss.com/docs/max-width
		BoxStylePrefix{ prefix: 'min_h', auto_allowed: true, fields: ['min_size.height'], doc_string_prefix: 'Sets the minimum height of the element. [Docs](https://tailwindcss.com/docs/min-height)' },
		BoxStylePrefix{ prefix: 'max_size', auto_allowed: true, fields: ['max_size.width',
			'max_size.height'], doc_string_prefix: 'Sets the maximum width and height of the element.' },
		// TODO: These don't use the same size ramp as the others
		// see https://tailwindcss.com/docs/max-width
		BoxStylePrefix{ prefix: 'max_w', auto_allowed: true, fields: ['max_size.width'], doc_string_prefix: 'Sets the maximum width of the element. [Docs](https://tailwindcss.com/docs/max-width)' },
		// TODO: These don't use the same size ramp as the others
		// see https://tailwindcss.com/docs/max-width
		BoxStylePrefix{ prefix: 'max_h', auto_allowed: true, fields: ['max_size.height'], doc_string_prefix: 'Sets the maximum height of the element. [Docs](https://tailwindcss.com/docs/max-height)' },
		BoxStylePrefix{ prefix: 'gap', auto_allowed: false, fields: ['gap.width', 'gap.height'], doc_string_prefix: 'Sets the gap between rows and columns in flex layouts. [Docs](https://tailwindcss.com/docs/gap)' },
		BoxStylePrefix{ prefix: 'gap_x', auto_allowed: false, fields: ['gap.width'], doc_string_prefix: 'Sets the gap between columns in flex layouts. [Docs](https://tailwindcss.com/docs/gap#changing-row-and-column-gaps-independently)' },
		BoxStylePrefix{ prefix: 'gap_y', auto_allowed: false, fields: ['gap.height'], doc_string_prefix: 'Sets the gap between rows in flex layouts. [Docs](https://tailwindcss.com/docs/gap#changing-row-and-column-gaps-independently)' },
	]
}

pub fn corner_prefixes() []CornerStylePrefix {
	return [
		CornerStylePrefix{ prefix: 'rounded', fields: ['corner_radii.top_left', 'corner_radii.top_right',
			'corner_radii.bottom_right', 'corner_radii.bottom_left'], doc_string_prefix: 'Sets the border radius of the element. [Docs](https://tailwindcss.com/docs/border-radius)' },
		CornerStylePrefix{ prefix: 'rounded_t', fields: ['corner_radii.top_left',
			'corner_radii.top_right'], doc_string_prefix: 'Sets the border radius of the top side of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-sides-separately)' },
		CornerStylePrefix{ prefix: 'rounded_b', fields: ['corner_radii.bottom_left',
			'corner_radii.bottom_right'], doc_string_prefix: 'Sets the border radius of the bottom side of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-sides-separately)' },
		CornerStylePrefix{ prefix: 'rounded_r', fields: ['corner_radii.top_right',
			'corner_radii.bottom_right'], doc_string_prefix: 'Sets the border radius of the right side of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-sides-separately)' },
		CornerStylePrefix{ prefix: 'rounded_l', fields: ['corner_radii.top_left',
			'corner_radii.bottom_left'], doc_string_prefix: 'Sets the border radius of the left side of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-sides-separately)' },
		CornerStylePrefix{ prefix: 'rounded_tl', fields: ['corner_radii.top_left'], doc_string_prefix: 'Sets the border radius of the top left corner of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-corners-separately)' },
		CornerStylePrefix{ prefix: 'rounded_tr', fields: ['corner_radii.top_right'], doc_string_prefix: 'Sets the border radius of the top right corner of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-corners-separately)' },
		CornerStylePrefix{ prefix: 'rounded_bl', fields: ['corner_radii.bottom_left'], doc_string_prefix: 'Sets the border radius of the bottom left corner of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-corners-separately)' },
		CornerStylePrefix{ prefix: 'rounded_br', fields: ['corner_radii.bottom_right'], doc_string_prefix: 'Sets the border radius of the bottom right corner of the element. [Docs](https://tailwindcss.com/docs/border-radius#rounding-corners-separately)' },
	]
}

pub fn border_prefixes() []BorderStylePrefix {
	return [
		BorderStylePrefix{ prefix: 'border', fields: ['border_widths.top', 'border_widths.right',
			'border_widths.bottom', 'border_widths.left'], doc_string_prefix: 'Sets the border width of the element. [Docs](https://tailwindcss.com/docs/border-width)' },
		BorderStylePrefix{ prefix: 'border_t', fields: ['border_widths.top'], doc_string_prefix: 'Sets the border width of the top side of the element. [Docs](https://tailwindcss.com/docs/border-width#individual-sides)' },
		BorderStylePrefix{ prefix: 'border_b', fields: ['border_widths.bottom'], doc_string_prefix: 'Sets the border width of the bottom side of the element. [Docs](https://tailwindcss.com/docs/border-width#individual-sides)' },
		BorderStylePrefix{ prefix: 'border_r', fields: ['border_widths.right'], doc_string_prefix: 'Sets the border width of the right side of the element. [Docs](https://tailwindcss.com/docs/border-width#individual-sides)' },
		BorderStylePrefix{ prefix: 'border_l', fields: ['border_widths.left'], doc_string_prefix: 'Sets the border width of the left side of the element. [Docs](https://tailwindcss.com/docs/border-width#individual-sides)' },
		BorderStylePrefix{ prefix: 'border_x', fields: ['border_widths.left', 'border_widths.right'], doc_string_prefix: 'Sets the border width of the vertical sides of the element. [Docs](https://tailwindcss.com/docs/border-width#horizontal-and-vertical-sides)' },
		BorderStylePrefix{ prefix: 'border_y', fields: ['border_widths.top', 'border_widths.bottom'], doc_string_prefix: 'Sets the border width of the horizontal sides of the element. [Docs](https://tailwindcss.com/docs/border-width#horizontal-and-vertical-sides)' },
	]
}

pub fn box_style_suffixes() []BoxStyleSuffix {
	return [
		BoxStyleSuffix{ suffix: '0', length_tokens: Length{ kind: .px, value: 0.0 }, doc_string_suffix: '0px' },
		BoxStyleSuffix{ suffix: '0p5', length_tokens: Length{ kind: .rems, value: 0.125 }, doc_string_suffix: '2px (0.125rem)' },
		BoxStyleSuffix{ suffix: '1', length_tokens: Length{ kind: .rems, value: 0.25 }, doc_string_suffix: '4px (0.25rem)' },
		BoxStyleSuffix{ suffix: '1p5', length_tokens: Length{ kind: .rems, value: 0.375 }, doc_string_suffix: '6px (0.375rem)' },
		BoxStyleSuffix{ suffix: '2', length_tokens: Length{ kind: .rems, value: 0.5 }, doc_string_suffix: '8px (0.5rem)' },
		BoxStyleSuffix{ suffix: '2p5', length_tokens: Length{ kind: .rems, value: 0.625 }, doc_string_suffix: '10px (0.625rem)' },
		BoxStyleSuffix{ suffix: '3', length_tokens: Length{ kind: .rems, value: 0.75 }, doc_string_suffix: '12px (0.75rem)' },
		BoxStyleSuffix{ suffix: '3p5', length_tokens: Length{ kind: .rems, value: 0.875 }, doc_string_suffix: '14px (0.875rem)' },
		BoxStyleSuffix{ suffix: '4', length_tokens: Length{ kind: .rems, value: 1.0 }, doc_string_suffix: '16px (1rem)' },
		BoxStyleSuffix{ suffix: '5', length_tokens: Length{ kind: .rems, value: 1.25 }, doc_string_suffix: '20px (1.25rem)' },
		BoxStyleSuffix{ suffix: '6', length_tokens: Length{ kind: .rems, value: 1.5 }, doc_string_suffix: '24px (1.5rem)' },
		BoxStyleSuffix{ suffix: '7', length_tokens: Length{ kind: .rems, value: 1.75 }, doc_string_suffix: '28px (1.75rem)' },
		BoxStyleSuffix{ suffix: '8', length_tokens: Length{ kind: .rems, value: 2.0 }, doc_string_suffix: '32px (2rem)' },
		BoxStyleSuffix{ suffix: '9', length_tokens: Length{ kind: .rems, value: 2.25 }, doc_string_suffix: '36px (2.25rem)' },
		BoxStyleSuffix{ suffix: '10', length_tokens: Length{ kind: .rems, value: 2.5 }, doc_string_suffix: '40px (2.5rem)' },
		BoxStyleSuffix{ suffix: '11', length_tokens: Length{ kind: .rems, value: 2.75 }, doc_string_suffix: '44px (2.75rem)' },
		BoxStyleSuffix{ suffix: '12', length_tokens: Length{ kind: .rems, value: 3.0 }, doc_string_suffix: '48px (3rem)' },
		BoxStyleSuffix{ suffix: '16', length_tokens: Length{ kind: .rems, value: 4.0 }, doc_string_suffix: '64px (4rem)' },
		BoxStyleSuffix{ suffix: '20', length_tokens: Length{ kind: .rems, value: 5.0 }, doc_string_suffix: '80px (5rem)' },
		BoxStyleSuffix{ suffix: '24', length_tokens: Length{ kind: .rems, value: 6.0 }, doc_string_suffix: '96px (6rem)' },
		BoxStyleSuffix{ suffix: '32', length_tokens: Length{ kind: .rems, value: 8.0 }, doc_string_suffix: '128px (8rem)' },
		BoxStyleSuffix{ suffix: '40', length_tokens: Length{ kind: .rems, value: 10.0 }, doc_string_suffix: '160px (10rem)' },
		BoxStyleSuffix{ suffix: '48', length_tokens: Length{ kind: .rems, value: 12.0 }, doc_string_suffix: '192px (12rem)' },
		BoxStyleSuffix{ suffix: '56', length_tokens: Length{ kind: .rems, value: 14.0 }, doc_string_suffix: '224px (14rem)' },
		BoxStyleSuffix{ suffix: '64', length_tokens: Length{ kind: .rems, value: 16.0 }, doc_string_suffix: '256px (16rem)' },
		BoxStyleSuffix{ suffix: '72', length_tokens: Length{ kind: .rems, value: 18.0 }, doc_string_suffix: '288px (18rem)' },
		BoxStyleSuffix{ suffix: '80', length_tokens: Length{ kind: .rems, value: 20.0 }, doc_string_suffix: '320px (20rem)' },
		BoxStyleSuffix{ suffix: '96', length_tokens: Length{ kind: .rems, value: 24.0 }, doc_string_suffix: '384px (24rem)' },
		BoxStyleSuffix{ suffix: '112', length_tokens: Length{ kind: .rems, value: 28.0 }, doc_string_suffix: '448px (28rem)' },
		BoxStyleSuffix{ suffix: '128', length_tokens: Length{ kind: .rems, value: 32.0 }, doc_string_suffix: '512px (32rem)' },
		BoxStyleSuffix{ suffix: 'auto', length_tokens: Length{ kind: .auto }, doc_string_suffix: 'Auto' },
		BoxStyleSuffix{ suffix: 'px', length_tokens: Length{ kind: .px, value: 1.0 }, doc_string_suffix: '1px' },
		BoxStyleSuffix{ suffix: 'full', length_tokens: Length{ kind: .relative, value: 1.0 }, doc_string_suffix: '100%' },
		BoxStyleSuffix{ suffix: '1_2', length_tokens: Length{ kind: .relative, value: 0.5 }, doc_string_suffix: '50% (1/2)' },
		BoxStyleSuffix{ suffix: '1_3', length_tokens: Length{ kind: .relative, value: 1.0 / 3.0 }, doc_string_suffix: '33% (1/3)' },
		BoxStyleSuffix{ suffix: '2_3', length_tokens: Length{ kind: .relative, value: 2.0 / 3.0 }, doc_string_suffix: '66% (2/3)' },
		BoxStyleSuffix{ suffix: '1_4', length_tokens: Length{ kind: .relative, value: 0.25 }, doc_string_suffix: '25% (1/4)' },
		BoxStyleSuffix{ suffix: '2_4', length_tokens: Length{ kind: .relative, value: 0.5 }, doc_string_suffix: '50% (2/4)' },
		BoxStyleSuffix{ suffix: '3_4', length_tokens: Length{ kind: .relative, value: 0.75 }, doc_string_suffix: '75% (3/4)' },
		BoxStyleSuffix{ suffix: '1_5', length_tokens: Length{ kind: .relative, value: 0.2 }, doc_string_suffix: '20% (1/5)' },
		BoxStyleSuffix{ suffix: '2_5', length_tokens: Length{ kind: .relative, value: 0.4 }, doc_string_suffix: '40% (2/5)' },
		BoxStyleSuffix{ suffix: '3_5', length_tokens: Length{ kind: .relative, value: 0.6 }, doc_string_suffix: '60% (3/5)' },
		BoxStyleSuffix{ suffix: '4_5', length_tokens: Length{ kind: .relative, value: 0.8 }, doc_string_suffix: '80% (4/5)' },
		BoxStyleSuffix{ suffix: '1_6', length_tokens: Length{ kind: .relative, value: 1.0 / 6.0 }, doc_string_suffix: '16% (1/6)' },
		BoxStyleSuffix{ suffix: '5_6', length_tokens: Length{ kind: .relative, value: 5.0 / 6.0 }, doc_string_suffix: '80% (5/6)' },
		BoxStyleSuffix{ suffix: '1_12', length_tokens: Length{ kind: .relative, value: 1.0 / 12.0 }, doc_string_suffix: '8% (1/12)' },
	]
}

pub fn corner_suffixes() []CornerStyleSuffix {
	return [
		CornerStyleSuffix{ suffix: 'none', radius_tokens: Length{ kind: .px, value: 0.0 }, doc_string_suffix: '0px' },
		CornerStyleSuffix{ suffix: 'xs', radius_tokens: Length{ kind: .rems, value: 0.125 }, doc_string_suffix: '2px (0.125rem)' },
		CornerStyleSuffix{ suffix: 'sm', radius_tokens: Length{ kind: .rems, value: 0.25 }, doc_string_suffix: '4px (0.25rem)' },
		CornerStyleSuffix{ suffix: 'md', radius_tokens: Length{ kind: .rems, value: 0.375 }, doc_string_suffix: '6px (0.375rem)' },
		CornerStyleSuffix{ suffix: 'lg', radius_tokens: Length{ kind: .rems, value: 0.5 }, doc_string_suffix: '8px (0.5rem)' },
		CornerStyleSuffix{ suffix: 'xl', radius_tokens: Length{ kind: .rems, value: 0.75 }, doc_string_suffix: '12px (0.75rem)' },
		CornerStyleSuffix{ suffix: '2xl', radius_tokens: Length{ kind: .rems, value: 1.0 }, doc_string_suffix: '16px (1rem)' },
		CornerStyleSuffix{ suffix: '3xl', radius_tokens: Length{ kind: .rems, value: 1.5 }, doc_string_suffix: '24px (1.5rem)' },
		CornerStyleSuffix{ suffix: 'full', radius_tokens: Length{ kind: .px, value: 9999.0 }, doc_string_suffix: '9999px' },
	]
}

pub fn border_suffixes() []BorderStyleSuffix {
	return [
		BorderStyleSuffix{ suffix: '0', width_tokens: Length{ kind: .px, value: 0.0 }, doc_string_suffix: '0px' },
		BorderStyleSuffix{ suffix: '1', width_tokens: Length{ kind: .px, value: 1.0 }, doc_string_suffix: '1px' },
		BorderStyleSuffix{ suffix: '2', width_tokens: Length{ kind: .px, value: 2.0 }, doc_string_suffix: '2px' },
		BorderStyleSuffix{ suffix: '3', width_tokens: Length{ kind: .px, value: 3.0 }, doc_string_suffix: '3px' },
		BorderStyleSuffix{ suffix: '4', width_tokens: Length{ kind: .px, value: 4.0 }, doc_string_suffix: '4px' },
		BorderStyleSuffix{ suffix: '5', width_tokens: Length{ kind: .px, value: 5.0 }, doc_string_suffix: '5px' },
		BorderStyleSuffix{ suffix: '6', width_tokens: Length{ kind: .px, value: 6.0 }, doc_string_suffix: '6px' },
		BorderStyleSuffix{ suffix: '7', width_tokens: Length{ kind: .px, value: 7.0 }, doc_string_suffix: '7px' },
		BorderStyleSuffix{ suffix: '8', width_tokens: Length{ kind: .px, value: 8.0 }, doc_string_suffix: '8px' },
		BorderStyleSuffix{ suffix: '9', width_tokens: Length{ kind: .px, value: 9.0 }, doc_string_suffix: '9px' },
		BorderStyleSuffix{ suffix: '10', width_tokens: Length{ kind: .px, value: 10.0 }, doc_string_suffix: '10px' },
		BorderStyleSuffix{ suffix: '11', width_tokens: Length{ kind: .px, value: 11.0 }, doc_string_suffix: '11px' },
		BorderStyleSuffix{ suffix: '12', width_tokens: Length{ kind: .px, value: 12.0 }, doc_string_suffix: '12px' },
		BorderStyleSuffix{ suffix: '16', width_tokens: Length{ kind: .px, value: 16.0 }, doc_string_suffix: '16px' },
		BorderStyleSuffix{ suffix: '20', width_tokens: Length{ kind: .px, value: 20.0 }, doc_string_suffix: '20px' },
		BorderStyleSuffix{ suffix: '24', width_tokens: Length{ kind: .px, value: 24.0 }, doc_string_suffix: '24px' },
		BorderStyleSuffix{ suffix: '32', width_tokens: Length{ kind: .px, value: 32.0 }, doc_string_suffix: '32px' },
	]
}
