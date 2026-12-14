// SPDX-License-Identifier: Apache-2.0
// Original source comments retained verbatim for exact auditing.
module gpuicolor

// Rust source line 13
// /// Convert an RGB hex color code number to a color type

// Rust source line 19
// /// Convert an RGBA hex color code number to [`Rgba`]

// Rust source line 25
// /// Swap from RGBA with premultiplied alpha to BGRA

// Rust source line 36
// /// An RGBA color

// Rust source line 40
// /// The red component of the color, in the range 0.0 to 1.0

// Rust source line 42
// /// The green component of the color, in the range 0.0 to 1.0

// Rust source line 44
// /// The blue component of the color, in the range 0.0 to 1.0

// Rust source line 46
// /// The alpha component of the color, in the range 0.0 to 1.0

// Rust source line 57
// /// Create a new [`Rgba`] color by blending this and another color together

// Rust source line 73
// /// Returns a new RGBA color with the same red, green and blue channels, but

// Rust source line 74
// /// with a new alpha value.

// Rust source line 75
// ///

// Rust source line 76
// /// Example:

// Rust source line 77
// /// ```

// Rust source line 78
// /// use gpui::rgba;

// Rust source line 79
// /// let color = rgba(0xFF0000FF);

// Rust source line 80
// /// let faded = color.alpha(0.25);

// Rust source line 81
// /// assert_eq!(faded.a, 0.25);

// Rust source line 82
// /// ```

// Rust source line 83
// ///

// Rust source line 84
// /// This will return a red color with 25% opacity.

// Rust source line 85
// ///

// Rust source line 86
// /// Example:

// Rust source line 87
// /// ```

// Rust source line 88
// /// use gpui::rgba;

// Rust source line 89
// /// let color = rgba(0x3399FFCC);

// Rust source line 90
// /// let transparent = color.alpha(0.0);

// Rust source line 91
// /// assert_eq!(transparent.a, 0.0);

// Rust source line 92
// /// ```

// Rust source line 93
// ///

// Rust source line 94
// /// This will return the same blue color, fully transparent.

// Rust source line 104
// /// Returns a new RGBA color with the same red, green, and blue channels,

// Rust source line 105
// /// but with the alpha channel multiplied by the given factor.

// Rust source line 106
// ///

// Rust source line 107
// /// Example:

// Rust source line 108
// /// ```

// Rust source line 109
// /// use gpui::rgba;

// Rust source line 110
// /// let color = rgba(0xFF0000FF); // Fully opaque red

// Rust source line 111
// /// let faded = color.opacity(0.5);

// Rust source line 112
// /// assert_eq!(faded.a, 0.5);

// Rust source line 113
// /// ```

// Rust source line 114
// ///

// Rust source line 115
// /// This will return a red color with 50% opacity.

// Rust source line 116
// ///

// Rust source line 117
// /// Example:

// Rust source line 118
// /// ```

// Rust source line 119
// /// use gpui::rgba;

// Rust source line 120
// /// let color = rgba(0x3399FFCC); // A light blue with 80% opacity

// Rust source line 121
// /// let faded = color.opacity(0.5);

// Rust source line 122
// /// assert!((faded.a - 0.4).abs() < 1e-6);

// Rust source line 123
// /// ```

// Rust source line 124
// ///

// Rust source line 125
// /// This will return the same blue color scaled down to 40% opacity.

// Rust source line 271
// /// Duplicates a given hex digit.

// Rust source line 272
// /// E.g., `0xf` -> `0xff`.

// Rust source line 331
// /// An HSLA color

// Rust source line 335
// /// Hue, in a range from 0 to 1

// Rust source line 338
// /// Saturation, in a range from 0 to 1

// Rust source line 341
// /// Lightness, in a range from 0 to 1

// Rust source line 344
// /// Alpha, in a range from 0 to 1

// Rust source line 354
// /// Proptest [`Strategy`] that produces opaque colors (i.e. alpha = 1).

// Rust source line 355
// ///

// Rust source line 356
// /// For truly arbitrary colors, use the [`Arbitrary`] implementation.

// Rust source line 423
// /// Construct an [`Hsla`] object from plain values

// Rust source line 433
// /// Pure black in [`Hsla`]

// Rust source line 443
// /// Transparent black in [`Hsla`]

// Rust source line 453
// /// Transparent white in [`Hsla`]

// Rust source line 463
// /// Opaque grey in [`Hsla`], values will be clamped to the range [0, 1]

// Rust source line 473
// /// Pure white in [`Hsla`]

// Rust source line 483
// /// The color red in [`Hsla`]

// Rust source line 493
// /// The color blue in [`Hsla`]

// Rust source line 503
// /// The color green in [`Hsla`]

// Rust source line 513
// /// The color yellow in [`Hsla`]

// Rust source line 524
// /// Converts this HSLA color to an RGBA color.

// Rust source line 529
// /// The color red

// Rust source line 534
// /// The color green

// Rust source line 539
// /// The color blue

// Rust source line 544
// /// The color black

// Rust source line 549
// /// The color white

// Rust source line 554
// /// The color transparent black

// Rust source line 559
// /// Returns true if the HSLA color is fully transparent, false otherwise.

// Rust source line 564
// /// Returns true if the HSLA color is fully opaque, false otherwise.

// Rust source line 569
// /// Blends `other` on top of `self` based on `other`'s alpha value. The resulting color is a combination of `self`'s and `other`'s colors.

// Rust source line 570
// ///

// Rust source line 571
// /// If `other`'s alpha value is 1.0 or greater, `other` color is fully opaque, thus `other` is returned as the output color.

// Rust source line 572
// /// If `other`'s alpha value is 0.0 or less, `other` color is fully transparent, thus `self` is returned as the output color.

// Rust source line 573
// /// Else, the output color is calculated as a blend of `self` and `other` based on their weighted alpha values.

// Rust source line 574
// ///

// Rust source line 575
// /// Assumptions:

// Rust source line 576
// /// - Alpha values are contained in the range [0, 1], with 1 as fully opaque and 0 as fully transparent.

// Rust source line 577
// /// - The relative contributions of `self` and `other` is based on `self`'s alpha value (`self.a`) and `other`'s  alpha value (`other.a`), `self` contributing `self.a * (1.0 - other.a)` and `other` contributing its own alpha value.

// Rust source line 578
// /// - RGB color components are contained in the range [0, 1].

// Rust source line 579
// /// - If `self` and `other` colors are out of the valid range, the blend operation's output and behavior is undefined.

// Rust source line 595
// /// Returns a new HSLA color with the same hue, and lightness, but with no saturation.

// Rust source line 605
// /// Fade out the color by a given factor. This factor should be between 0.0 and 1.0.

// Rust source line 606
// /// Where 0.0 will leave the color unchanged, and 1.0 will completely fade out the color.

// Rust source line 611
// /// Multiplies the alpha value of the color by a given factor

// Rust source line 612
// /// and returns a new HSLA color.

// Rust source line 613
// ///

// Rust source line 614
// /// Useful for transforming colors with dynamic opacity,

// Rust source line 615
// /// like a color from an external source.

// Rust source line 616
// ///

// Rust source line 617
// /// Example:

// Rust source line 618
// /// ```

// Rust source line 619
// /// let color = gpui::red();

// Rust source line 620
// /// let faded_color = color.opacity(0.5);

// Rust source line 621
// /// assert_eq!(faded_color.a, 0.5);

// Rust source line 622
// /// ```

// Rust source line 623
// ///

// Rust source line 624
// /// This will return a red color with half the opacity.

// Rust source line 625
// ///

// Rust source line 626
// /// Example:

// Rust source line 627
// /// ```

// Rust source line 628
// /// use gpui::hsla;

// Rust source line 629
// /// let color = hsla(0.7, 1.0, 0.5, 0.7); // A saturated blue

// Rust source line 630
// /// let faded_color = color.opacity(0.16);

// Rust source line 631
// /// assert!((faded_color.a - 0.112).abs() < 1e-6);

// Rust source line 632
// /// ```

// Rust source line 633
// ///

// Rust source line 634
// /// This will return a blue color with around ~10% opacity,

// Rust source line 635
// /// suitable for an element's hover or selected state.

// Rust source line 636
// ///

// Rust source line 646
// /// Returns a new HSLA color with the same hue, saturation,

// Rust source line 647
// /// and lightness, but with a new alpha value.

// Rust source line 648
// ///

// Rust source line 649
// /// Example:

// Rust source line 650
// /// ```

// Rust source line 651
// /// let color = gpui::red();

// Rust source line 652
// /// let red_color = color.alpha(0.25);

// Rust source line 653
// /// assert_eq!(red_color.a, 0.25);

// Rust source line 654
// /// ```

// Rust source line 655
// ///

// Rust source line 656
// /// This will return a red color with 25% opacity.

// Rust source line 657
// ///

// Rust source line 658
// /// Example:

// Rust source line 659
// /// ```

// Rust source line 660
// /// use gpui::hsla;

// Rust source line 661
// /// let color = hsla(0.7, 1.0, 0.5, 0.7); // A saturated blue

// Rust source line 662
// /// let faded_color = color.alpha(0.25);

// Rust source line 663
// /// assert_eq!(faded_color.a, 0.25);

// Rust source line 664
// /// ```

// Rust source line 665
// ///

// Rust source line 666
// /// This will return a blue color with 25% opacity.

// Rust source line 752
// /// A color space for color interpolation.

// Rust source line 753
// ///

// Rust source line 754
// /// References:

// Rust source line 755
// /// - <https://developer.mozilla.org/en-US/docs/Web/CSS/color-interpolation-method>

// Rust source line 756
// /// - <https://www.w3.org/TR/css-color-4/#typedef-color-space>

// Rust source line 761
// /// The sRGB color space.

// Rust source line 763
// /// The Oklab color space.

// Rust source line 776
// /// A background color, which can be either a solid color or a linear gradient.

// Rust source line 785
// /// Padding for alignment for repr(C) layout.

// Rust source line 826
// /// Creates a hash pattern background

// Rust source line 840
// /// Creates a checkerboard pattern background

// Rust source line 850
// /// Creates a solid background color.

// Rust source line 858
// /// Creates a LinearGradient background color.

// Rust source line 859
// ///

// Rust source line 860
// /// The gradient line's angle of direction. A value of `0.` is equivalent to top; increasing values rotate clockwise from there.

// Rust source line 861
// ///

// Rust source line 862
// /// The `angle` is in degrees value in the range 0.0 to 360.0.

// Rust source line 863
// ///

// Rust source line 864
// /// <https://developer.mozilla.org/en-US/docs/Web/CSS/gradient/linear-gradient>

// Rust source line 878
// /// A color stop in a linear gradient.

// Rust source line 879
// ///

// Rust source line 880
// /// <https://developer.mozilla.org/en-US/docs/Web/CSS/gradient/linear-gradient#linear-color-stop>

// Rust source line 884
// /// The color of the color stop.

// Rust source line 886
// /// The percentage of the gradient, in the range 0.0 to 1.0.

// Rust source line 890
// /// Creates a new linear color stop.

// Rust source line 891
// ///

// Rust source line 892
// /// The percentage of the gradient, in the range 0.0 to 1.0.

// Rust source line 901
// /// Returns a new color stop with the same color, but with a modified alpha value.

// Rust source line 911
// /// Returns the solid color if this is a solid background, None otherwise.

// Rust source line 920
// /// Use specified color space for color interpolation.

// Rust source line 921
// ///

// Rust source line 922
// /// <https://developer.mozilla.org/en-US/docs/Web/CSS/color-interpolation-method>

// Rust source line 928
// /// Returns a new background color with the same hue, saturation, and lightness, but with a modified alpha value.

// Rust source line 939
// /// Returns whether the background color is transparent.

