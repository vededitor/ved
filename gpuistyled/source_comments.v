// Original logic/documentation comments, preserved with Rust source line numbers.
module gpuistyled

// Rust source line 15
/// A trait for elements that can be styled.
// Rust source line 16
/// Use this to opt-in to a utility CSS-like styling API.
// Rust source line 17
// gate on rust-analyzer so rust-analyzer never needs to expand this macro, it takes up to 10 seconds to expand due to inefficiencies in rust-analyzers proc-macro srv
// Rust source line 23
/// Returns a reference to the style memory of this element.
// Rust source line 36
/// Sets the display type of the element to `block`.
// Rust source line 37
/// [Docs](https://tailwindcss.com/docs/display)
// Rust source line 43
/// Sets the display type of the element to `flex`.
// Rust source line 44
/// [Docs](https://tailwindcss.com/docs/display)
// Rust source line 50
/// Sets the display type of the element to `grid`.
// Rust source line 51
/// [Docs](https://tailwindcss.com/docs/display)
// Rust source line 57
/// Sets the display type of the element to `none`.
// Rust source line 58
/// [Docs](https://tailwindcss.com/docs/display)
// Rust source line 64
/// Set the space to be reserved for rendering the scrollbar.
// Rust source line 65
///
// Rust source line 66
/// This will only affect the layout of the element when overflow for this element is set to
// Rust source line 67
/// `Overflow::Scroll`.
// Rust source line 73
/// Sets the whitespace of the element to `normal`.
// Rust source line 74
/// [Docs](https://tailwindcss.com/docs/whitespace#normal)
// Rust source line 80
/// Sets the whitespace of the element to `nowrap`.
// Rust source line 81
/// [Docs](https://tailwindcss.com/docs/whitespace#nowrap)
// Rust source line 87
/// Sets the truncate overflowing text with an ellipsis (…) at the end if needed.
// Rust source line 88
/// [Docs](https://tailwindcss.com/docs/text-overflow#ellipsis)
// Rust source line 94
/// Sets the truncate overflowing text with an ellipsis (…) at the start if needed.
// Rust source line 95
/// Typically more adequate for file paths where the end is more important than the beginning.
// Rust source line 96
/// Note: This doesn't exist in Tailwind CSS.
// Rust source line 102
/// Sets the truncate overflowing text with an ellipsis (…) in the middle if needed.
// Rust source line 103
/// Preserves the beginning and end of the text. Useful for filenames.
// Rust source line 104
/// Note: This doesn't exist in Tailwind CSS.
// Rust source line 110
/// Sets the text overflow behavior of the element.
// Rust source line 116
/// Set the text alignment of the element.
// Rust source line 122
/// Sets the text alignment to left
// Rust source line 127
/// Sets the text alignment to center
// Rust source line 132
/// Sets the text alignment to right
// Rust source line 137
/// Sets the truncate to prevent text from wrapping and truncate overflowing text with an ellipsis (…) if needed.
// Rust source line 138
/// [Docs](https://tailwindcss.com/docs/text-overflow#truncate)
// Rust source line 143
/// Sets number of lines to show before truncating the text.
// Rust source line 144
/// [Docs](https://tailwindcss.com/docs/line-clamp)
// Rust source line 151
/// Sets the flex direction of the element to `column`.
// Rust source line 152
/// [Docs](https://tailwindcss.com/docs/flex-direction#column)
// Rust source line 158
/// Sets the flex direction of the element to `column-reverse`.
// Rust source line 159
/// [Docs](https://tailwindcss.com/docs/flex-direction#column-reverse)
// Rust source line 165
/// Sets the flex direction of the element to `row`.
// Rust source line 166
/// [Docs](https://tailwindcss.com/docs/flex-direction#row)
// Rust source line 172
/// Sets the flex direction of the element to `row-reverse`.
// Rust source line 173
/// [Docs](https://tailwindcss.com/docs/flex-direction#row-reverse)
// Rust source line 179
/// Sets the element to allow a flex item to grow and shrink as needed, ignoring its initial size.
// Rust source line 180
/// [Docs](https://tailwindcss.com/docs/flex#flex-1)
// Rust source line 188
/// Sets the element to allow a flex item to grow and shrink, taking into account its initial size.
// Rust source line 189
/// [Docs](https://tailwindcss.com/docs/flex#auto)
// Rust source line 197
/// Sets the element to allow a flex item to shrink but not grow, taking into account its initial size.
// Rust source line 198
/// [Docs](https://tailwindcss.com/docs/flex#initial)
// Rust source line 206
/// Sets the element to prevent a flex item from growing or shrinking.
// Rust source line 207
/// [Docs](https://tailwindcss.com/docs/flex#none)
// Rust source line 215
/// Sets the initial size of flex items for this element.
// Rust source line 216
/// [Docs](https://tailwindcss.com/docs/flex-basis)
// Rust source line 222
/// Sets the flex item's grow factor.
// Rust source line 223
/// [Docs](https://tailwindcss.com/docs/flex-grow)
// Rust source line 229
/// Disables flex item growth (flex-grow: 0).
// Rust source line 230
/// [Docs](https://tailwindcss.com/docs/flex-grow#dont-grow)
// Rust source line 236
/// Enables flex item growth (flex-grow: 1).
// Rust source line 237
/// [Docs](https://tailwindcss.com/docs/flex-grow#grow-1)
// Rust source line 243
/// Sets the flex item's shrink factor.
// Rust source line 244
/// [Docs](https://tailwindcss.com/docs/flex-shrink)
// Rust source line 250
/// Disables flex item shrinking (flex-shrink: 0).
// Rust source line 251
/// [Docs](https://tailwindcss.com/docs/flex-shrink#dont-shrink)
// Rust source line 257
/// Enables flex item shrinking (flex-shrink: 1).
// Rust source line 258
/// [Docs](https://tailwindcss.com/docs/flex-shrink#shrink-1)
// Rust source line 264
/// Sets the element to allow flex items to wrap.
// Rust source line 265
/// [Docs](https://tailwindcss.com/docs/flex-wrap#wrap-normally)
// Rust source line 271
/// Sets the element wrap flex items in the reverse direction.
// Rust source line 272
/// [Docs](https://tailwindcss.com/docs/flex-wrap#wrap-reversed)
// Rust source line 278
/// Sets the element to prevent flex items from wrapping, causing inflexible items to overflow the container if necessary.
// Rust source line 279
/// [Docs](https://tailwindcss.com/docs/flex-wrap#dont-wrap)
// Rust source line 285
/// Sets the element to align flex items to the start of the container's cross axis.
// Rust source line 286
/// [Docs](https://tailwindcss.com/docs/align-items#start)
// Rust source line 292
/// Sets the element to align flex items to the end of the container's cross axis.
// Rust source line 293
/// [Docs](https://tailwindcss.com/docs/align-items#end)
// Rust source line 299
/// Sets the element to align flex items along the center of the container's cross axis.
// Rust source line 300
/// [Docs](https://tailwindcss.com/docs/align-items#center)
// Rust source line 306
/// Sets the element to align flex items along the baseline of the container's cross axis.
// Rust source line 307
/// [Docs](https://tailwindcss.com/docs/align-items#baseline)
// Rust source line 313
/// Sets the element to stretch flex items to fill the available space along the container's cross axis.
// Rust source line 314
/// [Docs](https://tailwindcss.com/docs/align-items#stretch)
// Rust source line 320
/// Sets how this specific element is aligned along the container's cross axis.
// Rust source line 321
/// [Docs](https://tailwindcss.com/docs/align-self#start)
// Rust source line 327
/// Sets this element to align against the end of the container's cross axis.
// Rust source line 328
/// [Docs](https://tailwindcss.com/docs/align-self#end)
// Rust source line 334
/// Sets this element to align against the start of the container's cross axis.
// Rust source line 335
/// [Docs](https://tailwindcss.com/docs/align-self#start)
// Rust source line 341
/// Sets this element to align against the end of the container's cross axis.
// Rust source line 342
/// [Docs](https://tailwindcss.com/docs/align-self#end)
// Rust source line 348
/// Sets this element to align along the center of the container's cross axis.
// Rust source line 349
/// [Docs](https://tailwindcss.com/docs/align-self#center)
// Rust source line 355
/// Sets this element to align along the baseline of the container's cross axis.
// Rust source line 356
/// [Docs](https://tailwindcss.com/docs/align-self#baseline)
// Rust source line 362
/// Sets this element to stretch to fill the available space along the container's cross axis.
// Rust source line 363
/// [Docs](https://tailwindcss.com/docs/align-self#stretch)
// Rust source line 369
/// Sets the element to justify flex items against the start of the container's main axis.
// Rust source line 370
/// [Docs](https://tailwindcss.com/docs/justify-content#start)
// Rust source line 376
/// Sets the element to justify flex items against the end of the container's main axis.
// Rust source line 377
/// [Docs](https://tailwindcss.com/docs/justify-content#end)
// Rust source line 383
/// Sets the element to justify flex items along the center of the container's main axis.
// Rust source line 384
/// [Docs](https://tailwindcss.com/docs/justify-content#center)
// Rust source line 390
/// Sets the element to justify flex items along the container's main axis
// Rust source line 391
/// such that there is an equal amount of space between each item.
// Rust source line 392
/// [Docs](https://tailwindcss.com/docs/justify-content#space-between)
// Rust source line 398
/// Sets the element to justify items along the container's main axis such
// Rust source line 399
/// that there is an equal amount of space on each side of each item.
// Rust source line 400
/// [Docs](https://tailwindcss.com/docs/justify-content#space-around)
// Rust source line 406
/// Sets the element to justify items along the container's main axis such
// Rust source line 407
/// that there is an equal amount of space around each item, but also
// Rust source line 408
/// accounting for the doubling of space you would normally see between
// Rust source line 409
/// each item when using justify-around.
// Rust source line 410
/// [Docs](https://tailwindcss.com/docs/justify-content#space-evenly)
// Rust source line 416
/// Sets the element to pack content items in their default position as if no align-content value was set.
// Rust source line 417
/// [Docs](https://tailwindcss.com/docs/align-content#normal)
// Rust source line 423
/// Sets the element to pack content items in the center of the container's cross axis.
// Rust source line 424
/// [Docs](https://tailwindcss.com/docs/align-content#center)
// Rust source line 430
/// Sets the element to pack content items against the start of the container's cross axis.
// Rust source line 431
/// [Docs](https://tailwindcss.com/docs/align-content#start)
// Rust source line 437
/// Sets the element to pack content items against the end of the container's cross axis.
// Rust source line 438
/// [Docs](https://tailwindcss.com/docs/align-content#end)
// Rust source line 444
/// Sets the element to pack content items along the container's cross axis
// Rust source line 445
/// such that there is an equal amount of space between each item.
// Rust source line 446
/// [Docs](https://tailwindcss.com/docs/align-content#space-between)
// Rust source line 452
/// Sets the element to pack content items along the container's cross axis
// Rust source line 453
/// such that there is an equal amount of space on each side of each item.
// Rust source line 454
/// [Docs](https://tailwindcss.com/docs/align-content#space-around)
// Rust source line 460
/// Sets the element to pack content items along the container's cross axis
// Rust source line 461
/// such that there is an equal amount of space between each item.
// Rust source line 462
/// [Docs](https://tailwindcss.com/docs/align-content#space-evenly)
// Rust source line 468
/// Sets the element to allow content items to fill the available space along the container's cross axis.
// Rust source line 469
/// [Docs](https://tailwindcss.com/docs/align-content#stretch)
// Rust source line 475
/// Sets the aspect ratio of the element.
// Rust source line 476
/// [Docs](https://tailwindcss.com/docs/aspect-ratio)
// Rust source line 482
/// Sets the aspect ratio of the element to 1/1 – equal width and height.
// Rust source line 483
/// [Docs](https://tailwindcss.com/docs/aspect-ratio)
// Rust source line 489
/// Sets the background color of the element.
// Rust source line 499
/// Sets the border style of the element.
// Rust source line 505
/// Returns a mutable reference to the text style that has been configured on this element.
// Rust source line 511
/// Sets the text color of this element.
// Rust source line 512
///
// Rust source line 513
/// This value cascades to its child elements.
// Rust source line 519
/// Sets the font weight of this element
// Rust source line 520
///
// Rust source line 521
/// This value cascades to its child elements.
// Rust source line 527
/// Sets the background color of this element.
// Rust source line 528
///
// Rust source line 529
/// This value cascades to its child elements.
// Rust source line 535
/// Sets the text size of this element.
// Rust source line 536
///
// Rust source line 537
/// This value cascades to its child elements.
// Rust source line 543
/// Sets the text size to 'extra small'.
// Rust source line 544
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 550
/// Sets the text size to 'small'.
// Rust source line 551
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 557
/// Sets the text size to 'base'.
// Rust source line 558
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 564
/// Sets the text size to 'large'.
// Rust source line 565
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 571
/// Sets the text size to 'extra large'.
// Rust source line 572
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 578
/// Sets the text size to 'extra extra large'.
// Rust source line 579
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 585
/// Sets the text size to 'extra extra extra large'.
// Rust source line 586
/// [Docs](https://tailwindcss.com/docs/font-size#setting-the-font-size)
// Rust source line 592
/// Sets the font style of the element to italic.
// Rust source line 593
/// [Docs](https://tailwindcss.com/docs/font-style#italicizing-text)
// Rust source line 599
/// Sets the font style of the element to normal (not italic).
// Rust source line 600
/// [Docs](https://tailwindcss.com/docs/font-style#displaying-text-normally)
// Rust source line 606
/// Sets the text decoration to underline.
// Rust source line 607
/// [Docs](https://tailwindcss.com/docs/text-decoration-line#underling-text)
// Rust source line 617
/// Sets the decoration of the text to have a line through it.
// Rust source line 618
/// [Docs](https://tailwindcss.com/docs/text-decoration-line#adding-a-line-through-text)
// Rust source line 628
/// Removes the text decoration on this element.
// Rust source line 629
///
// Rust source line 630
/// This value cascades to its child elements.
// Rust source line 636
/// Sets the color for the underline on this element
// Rust source line 644
/// Sets the text decoration style to a solid line.
// Rust source line 645
/// [Docs](https://tailwindcss.com/docs/text-decoration-style)
// Rust source line 653
/// Sets the text decoration style to a wavy line.
// Rust source line 654
/// [Docs](https://tailwindcss.com/docs/text-decoration-style)
// Rust source line 662
/// Sets the text decoration to be 0px thick.
// Rust source line 663
/// [Docs](https://tailwindcss.com/docs/text-decoration-thickness)
// Rust source line 671
/// Sets the text decoration to be 1px thick.
// Rust source line 672
/// [Docs](https://tailwindcss.com/docs/text-decoration-thickness)
// Rust source line 680
/// Sets the text decoration to be 2px thick.
// Rust source line 681
/// [Docs](https://tailwindcss.com/docs/text-decoration-thickness)
// Rust source line 689
/// Sets the text decoration to be 4px thick.
// Rust source line 690
/// [Docs](https://tailwindcss.com/docs/text-decoration-thickness)
// Rust source line 698
/// Sets the text decoration to be 8px thick.
// Rust source line 699
/// [Docs](https://tailwindcss.com/docs/text-decoration-thickness)
// Rust source line 707
/// Sets the font family of this element and its children.
// Rust source line 713
/// Sets the font features of this element and its children.
// Rust source line 719
/// Sets the font of this element and its children.
// Rust source line 739
/// Sets the line height of this element and its children.
// Rust source line 745
/// Sets the opacity of this element and its children.
// Rust source line 751
/// Sets the grid columns of this element.
// Rust source line 760
/// Sets the grid columns with min-content minimum sizing.
// Rust source line 761
/// Unlike grid_cols, it won't shrink to width 0 in AvailableSpace::MinContent constraints.
// Rust source line 770
/// Sets the grid columns with max-content maximum sizing for content-based column widths.
// Rust source line 779
/// Sets the grid rows of this element.
// Rust source line 788
/// Sets the grid rows with min-content minimum sizing.
// Rust source line 789
/// Unlike grid_rows, it won't shrink to height 0 in AvailableSpace::MinContent constraints.
// Rust source line 798
/// Sets the grid rows with max-content maximum sizing for content-based row heights.
// Rust source line 807
/// Sets the column start of this element.
// Rust source line 814
/// Sets the column start of this element to auto.
// Rust source line 821
/// Sets the column end of this element.
// Rust source line 828
/// Sets the column end of this element to auto.
// Rust source line 835
/// Sets the column span of this element.
// Rust source line 842
/// Sets the row span of this element.
// Rust source line 849
/// Sets the row start of this element.
// Rust source line 856
/// Sets the row start of this element to "auto"
// Rust source line 863
/// Sets the row end of this element.
// Rust source line 870
/// Sets the row end of this element to "auto"
// Rust source line 877
/// Sets the row span of this element.
// Rust source line 884
/// Sets the row span of this element.
// Rust source line 891
/// Draws a debug border around this element.
// Rust source line 898
/// Draws a debug border on all conforming elements below this element.
