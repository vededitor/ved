// SPDX-License-Identifier: Apache-2.0
// Exact upstream comments for audit; adapted V documentation accompanies implementations.
module geometry

// geometry.rs:L1:C0001
// //! The GPUI geometry module is a collection of types and traits that

// geometry.rs:L2:C0002
// //! can be used to describe common units, concepts, and the relationships

// geometry.rs:L3:C0003
// //! between them.

// geometry.rs:L24:C0004
// /// Axis in a 2D cartesian space.

// geometry.rs:L27:C0005
// /// The y axis, or up and down

// geometry.rs:L29:C0006
// /// The x axis, or left and right

// geometry.rs:L34:C0007
// /// Swap this axis to the opposite axis.

// geometry.rs:L43:C0008
// /// A trait for accessing the given unit along a certain axis.

// geometry.rs:L45:C0009
// /// The unit associated with this type

// geometry.rs:L48:C0010
// /// Returns the unit along the given axis.

// geometry.rs:L51:C0011
// /// Applies the given function to the unit along the given axis and returns a new value.

// geometry.rs:L55:C0012
// /// Describes a location in a 2D cartesian space.

// geometry.rs:L56:C0013
// ///

// geometry.rs:L57:C0014
// /// It holds two public fields, `x` and `y`, which represent the coordinates in the space.

// geometry.rs:L58:C0015
// /// The type `T` for the coordinates can be any type that implements `Default`, `Clone`, and `Debug`.

// geometry.rs:L59:C0016
// ///

// geometry.rs:L60:C0017
// /// # Examples

// geometry.rs:L61:C0018
// ///

// geometry.rs:L62:C0019
// /// ```

// geometry.rs:L63:C0020
// /// # use gpui::Point;

// geometry.rs:L64:C0021
// /// let point = Point { x: 10, y: 20 };

// geometry.rs:L65:C0022
// /// println!("{:?}", point); // Outputs: Point { x: 10, y: 20 }

// geometry.rs:L66:C0023
// /// ```

// geometry.rs:L87:C0024
// /// The x coordinate of the point.

// geometry.rs:L89:C0025
// /// The y coordinate of the point.

// geometry.rs:L93:C0026
// /// Constructs a new `Point<T>` with the given x and y coordinates.

// geometry.rs:L94:C0027
// ///

// geometry.rs:L95:C0028
// /// # Arguments

// geometry.rs:L96:C0029
// ///

// geometry.rs:L97:C0030
// /// * `x` - The x coordinate of the point.

// geometry.rs:L98:C0031
// /// * `y` - The y coordinate of the point.

// geometry.rs:L99:C0032
// ///

// geometry.rs:L100:C0033
// /// # Returns

// geometry.rs:L101:C0034
// ///

// geometry.rs:L102:C0035
// /// Returns a `Point<T>` with the specified coordinates.

// geometry.rs:L103:C0036
// ///

// geometry.rs:L104:C0037
// /// # Examples

// geometry.rs:L105:C0038
// ///

// geometry.rs:L106:C0039
// /// ```

// geometry.rs:L107:C0040
// /// use gpui::point;

// geometry.rs:L108:C0041
// /// let p = point(10, 20);

// geometry.rs:L109:C0042
// /// assert_eq!(p.x, 10);

// geometry.rs:L110:C0043
// /// assert_eq!(p.y, 20);

// geometry.rs:L111:C0044
// /// ```

// geometry.rs:L117:C0045
// /// Creates a new `Point` with the specified `x` and `y` coordinates.

// geometry.rs:L118:C0046
// ///

// geometry.rs:L119:C0047
// /// # Arguments

// geometry.rs:L120:C0048
// ///

// geometry.rs:L121:C0049
// /// * `x` - The horizontal coordinate of the point.

// geometry.rs:L122:C0050
// /// * `y` - The vertical coordinate of the point.

// geometry.rs:L123:C0051
// ///

// geometry.rs:L124:C0052
// /// # Examples

// geometry.rs:L125:C0053
// ///

// geometry.rs:L126:C0054
// /// ```

// geometry.rs:L127:C0055
// /// use gpui::Point;

// geometry.rs:L128:C0056
// /// let p = Point::new(10, 20);

// geometry.rs:L129:C0057
// /// assert_eq!(p.x, 10);

// geometry.rs:L130:C0058
// /// assert_eq!(p.y, 20);

// geometry.rs:L131:C0059
// /// ```

// geometry.rs:L136:C0060
// /// Transforms the point to a `Point<U>` by applying the given function to both coordinates.

// geometry.rs:L137:C0061
// ///

// geometry.rs:L138:C0062
// /// This method allows for converting a `Point<T>` to a `Point<U>` by specifying a closure

// geometry.rs:L139:C0063
// /// that defines how to convert between the two types. The closure is applied to both the `x`

// geometry.rs:L140:C0064
// /// and `y` coordinates, resulting in a new point of the desired type.

// geometry.rs:L141:C0065
// ///

// geometry.rs:L142:C0066
// /// # Arguments

// geometry.rs:L143:C0067
// ///

// geometry.rs:L144:C0068
// /// * `f` - A closure that takes a value of type `T` and returns a value of type `U`.

// geometry.rs:L145:C0069
// ///

// geometry.rs:L146:C0070
// /// # Examples

// geometry.rs:L147:C0071
// ///

// geometry.rs:L148:C0072
// /// ```

// geometry.rs:L149:C0073
// /// # use gpui::Point;

// geometry.rs:L150:C0074
// /// let p = Point { x: 3, y: 4 };

// geometry.rs:L151:C0075
// /// let p_float = p.map(|coord| coord as f32);

// geometry.rs:L152:C0076
// /// assert_eq!(p_float, Point { x: 3.0, y: 4.0 });

// geometry.rs:L153:C0077
// /// ```

// geometry.rs:L188:C0078
// /// Scales the point by a given factor, which is typically derived from the resolution

// geometry.rs:L189:C0079
// /// of a target display to ensure proper sizing of UI elements.

// geometry.rs:L190:C0080
// ///

// geometry.rs:L191:C0081
// /// # Arguments

// geometry.rs:L192:C0082
// ///

// geometry.rs:L193:C0083
// /// * `factor` - The scaling factor to apply to both the x and y coordinates.

// geometry.rs:L194:C0084
// ///

// geometry.rs:L195:C0085
// /// # Examples

// geometry.rs:L196:C0086
// ///

// geometry.rs:L197:C0087
// /// ```

// geometry.rs:L198:C0088
// /// # use gpui::{Point, Pixels, ScaledPixels};

// geometry.rs:L199:C0089
// /// let p = Point { x: Pixels::from(10.0), y: Pixels::from(20.0) };

// geometry.rs:L200:C0090
// /// let scaled_p = p.scale(1.5);

// geometry.rs:L201:C0091
// /// assert_eq!(scaled_p, Point { x: ScaledPixels::from(15.0), y: ScaledPixels::from(30.0) });

// geometry.rs:L202:C0092
// /// ```

// geometry.rs:L210:C0093
// /// Calculates the Euclidean distance from the origin (0, 0) to this point.

// geometry.rs:L211:C0094
// ///

// geometry.rs:L212:C0095
// /// # Examples

// geometry.rs:L213:C0096
// ///

// geometry.rs:L214:C0097
// /// ```

// geometry.rs:L215:C0098
// /// # use gpui::{Pixels, Point};

// geometry.rs:L216:C0099
// /// let p = Point { x: Pixels::from(3.0), y: Pixels::from(4.0) };

// geometry.rs:L217:C0100
// /// assert_eq!(p.magnitude(), 5.0);

// geometry.rs:L218:C0101
// /// ```

// geometry.rs:L228:C0102
// /// Get the position of this point, relative to the given origin

// geometry.rs:L282:C0103
// /// Returns a new point with the maximum values of each dimension from `self` and `other`.

// geometry.rs:L283:C0104
// ///

// geometry.rs:L284:C0105
// /// # Arguments

// geometry.rs:L285:C0106
// ///

// geometry.rs:L286:C0107
// /// * `other` - A reference to another `Point` to compare with `self`.

// geometry.rs:L287:C0108
// ///

// geometry.rs:L288:C0109
// /// # Examples

// geometry.rs:L289:C0110
// ///

// geometry.rs:L290:C0111
// /// ```

// geometry.rs:L291:C0112
// /// # use gpui::Point;

// geometry.rs:L292:C0113
// /// let p1 = Point { x: 3, y: 7 };

// geometry.rs:L293:C0114
// /// let p2 = Point { x: 5, y: 2 };

// geometry.rs:L294:C0115
// /// let max_point = p1.max(&p2);

// geometry.rs:L295:C0116
// /// assert_eq!(max_point, Point { x: 5, y: 7 });

// geometry.rs:L296:C0117
// /// ```

// geometry.rs:L312:C0118
// /// Returns a new point with the minimum values of each dimension from `self` and `other`.

// geometry.rs:L313:C0119
// ///

// geometry.rs:L314:C0120
// /// # Arguments

// geometry.rs:L315:C0121
// ///

// geometry.rs:L316:C0122
// /// * `other` - A reference to another `Point` to compare with `self`.

// geometry.rs:L317:C0123
// ///

// geometry.rs:L318:C0124
// /// # Examples

// geometry.rs:L319:C0125
// ///

// geometry.rs:L320:C0126
// /// ```

// geometry.rs:L321:C0127
// /// # use gpui::Point;

// geometry.rs:L322:C0128
// /// let p1 = Point { x: 3, y: 7 };

// geometry.rs:L323:C0129
// /// let p2 = Point { x: 5, y: 2 };

// geometry.rs:L324:C0130
// /// let min_point = p1.min(&p2);

// geometry.rs:L325:C0131
// /// assert_eq!(min_point, Point { x: 3, y: 2 });

// geometry.rs:L326:C0132
// /// ```

// geometry.rs:L342:C0133
// /// Clamps the point to a specified range.

// geometry.rs:L343:C0134
// ///

// geometry.rs:L344:C0135
// /// Given a minimum point and a maximum point, this method constrains the current point

// geometry.rs:L345:C0136
// /// such that its coordinates do not exceed the range defined by the minimum and maximum points.

// geometry.rs:L346:C0137
// /// If the current point's coordinates are less than the minimum, they are set to the minimum.

// geometry.rs:L347:C0138
// /// If they are greater than the maximum, they are set to the maximum.

// geometry.rs:L348:C0139
// ///

// geometry.rs:L349:C0140
// /// # Arguments

// geometry.rs:L350:C0141
// ///

// geometry.rs:L351:C0142
// /// * `min` - A reference to a `Point` representing the minimum allowable coordinates.

// geometry.rs:L352:C0143
// /// * `max` - A reference to a `Point` representing the maximum allowable coordinates.

// geometry.rs:L353:C0144
// ///

// geometry.rs:L354:C0145
// /// # Examples

// geometry.rs:L355:C0146
// ///

// geometry.rs:L356:C0147
// /// ```

// geometry.rs:L357:C0148
// /// # use gpui::Point;

// geometry.rs:L358:C0149
// /// let p = Point { x: 10, y: 20 };

// geometry.rs:L359:C0150
// /// let min = Point { x: 0, y: 5 };

// geometry.rs:L360:C0151
// /// let max = Point { x: 15, y: 25 };

// geometry.rs:L361:C0152
// /// let clamped_p = p.clamp(&min, &max);

// geometry.rs:L362:C0153
// /// assert_eq!(clamped_p, Point { x: 10, y: 20 });

// geometry.rs:L363:C0154
// ///

// geometry.rs:L364:C0155
// /// let p_out_of_bounds = Point { x: -5, y: 30 };

// geometry.rs:L365:C0156
// /// let clamped_p_out_of_bounds = p_out_of_bounds.clamp(&min, &max);

// geometry.rs:L366:C0157
// /// assert_eq!(clamped_p_out_of_bounds, Point { x: 0, y: 25 });

// geometry.rs:L367:C0158
// /// ```

// geometry.rs:L388:C0159
// /// A structure representing a two-dimensional size with width and height in a given unit.

// geometry.rs:L389:C0160
// ///

// geometry.rs:L390:C0161
// /// This struct is generic over the type `T`, which can be any type that implements `Clone`, `Default`, and `Debug`.

// geometry.rs:L391:C0162
// /// It is commonly used to specify dimensions for elements in a UI, such as a window or element.

// geometry.rs:L398:C0163
// /// The width component of the size.

// geometry.rs:L400:C0164
// /// The height component of the size.

// geometry.rs:L405:C0165
// /// Create a new Size, a synonym for [`size`]

// geometry.rs:L411:C0166
// /// Constructs a new `Size<T>` with the provided width and height.

// geometry.rs:L412:C0167
// ///

// geometry.rs:L413:C0168
// /// # Arguments

// geometry.rs:L414:C0169
// ///

// geometry.rs:L415:C0170
// /// * `width` - The width component of the `Size`.

// geometry.rs:L416:C0171
// /// * `height` - The height component of the `Size`.

// geometry.rs:L417:C0172
// ///

// geometry.rs:L418:C0173
// /// # Examples

// geometry.rs:L419:C0174
// ///

// geometry.rs:L420:C0175
// /// ```

// geometry.rs:L421:C0176
// /// use gpui::size;

// geometry.rs:L422:C0177
// /// let my_size = size(10, 20);

// geometry.rs:L423:C0178
// /// assert_eq!(my_size.width, 10);

// geometry.rs:L424:C0179
// /// assert_eq!(my_size.height, 20);

// geometry.rs:L425:C0180
// /// ```

// geometry.rs:L437:C0181
// /// Applies a function to the width and height of the size, producing a new `Size<U>`.

// geometry.rs:L438:C0182
// ///

// geometry.rs:L439:C0183
// /// This method allows for converting a `Size<T>` to a `Size<U>` by specifying a closure

// geometry.rs:L440:C0184
// /// that defines how to convert between the two types. The closure is applied to both the `width`

// geometry.rs:L441:C0185
// /// and `height`, resulting in a new size of the desired type.

// geometry.rs:L442:C0186
// ///

// geometry.rs:L443:C0187
// /// # Arguments

// geometry.rs:L444:C0188
// ///

// geometry.rs:L445:C0189
// /// * `f` - A closure that takes a value of type `T` and returns a value of type `U`.

// geometry.rs:L446:C0190
// ///

// geometry.rs:L447:C0191
// /// # Examples

// geometry.rs:L448:C0192
// ///

// geometry.rs:L449:C0193
// /// ```

// geometry.rs:L450:C0194
// /// # use gpui::Size;

// geometry.rs:L451:C0195
// /// let my_size = Size { width: 10, height: 20 };

// geometry.rs:L452:C0196
// /// let my_new_size = my_size.map(|dimension| dimension as f32 * 1.5);

// geometry.rs:L453:C0197
// /// assert_eq!(my_new_size, Size { width: 15.0, height: 30.0 });

// geometry.rs:L454:C0198
// /// ```

// geometry.rs:L470:C0199
// /// Compute the center point of the size.g

// geometry.rs:L480:C0200
// /// Scales the size by a given factor.

// geometry.rs:L481:C0201
// ///

// geometry.rs:L482:C0202
// /// This method multiplies both the width and height by the provided scaling factor,

// geometry.rs:L483:C0203
// /// resulting in a new `Size<ScaledPixels>` that is proportionally larger or smaller

// geometry.rs:L484:C0204
// /// depending on the factor.

// geometry.rs:L485:C0205
// ///

// geometry.rs:L486:C0206
// /// # Arguments

// geometry.rs:L487:C0207
// ///

// geometry.rs:L488:C0208
// /// * `factor` - The scaling factor to apply to the width and height.

// geometry.rs:L489:C0209
// ///

// geometry.rs:L490:C0210
// /// # Examples

// geometry.rs:L491:C0211
// ///

// geometry.rs:L492:C0212
// /// ```

// geometry.rs:L493:C0213
// /// # use gpui::{Size, Pixels, ScaledPixels};

// geometry.rs:L494:C0214
// /// let size = Size { width: Pixels::from(100.0), height: Pixels::from(50.0) };

// geometry.rs:L495:C0215
// /// let scaled_size = size.scale(2.0);

// geometry.rs:L496:C0216
// /// assert_eq!(scaled_size, Size { width: ScaledPixels::from(200.0), height: ScaledPixels::from(100.0) });

// geometry.rs:L497:C0217
// /// ```

// geometry.rs:L519:C0218
// /// Returns the value of this size along the given axis.

// geometry.rs:L538:C0219
// /// Returns a new `Size` with the maximum width and height from `self` and `other`.

// geometry.rs:L539:C0220
// ///

// geometry.rs:L540:C0221
// /// # Arguments

// geometry.rs:L541:C0222
// ///

// geometry.rs:L542:C0223
// /// * `other` - A reference to another `Size` to compare with `self`.

// geometry.rs:L543:C0224
// ///

// geometry.rs:L544:C0225
// /// # Examples

// geometry.rs:L545:C0226
// ///

// geometry.rs:L546:C0227
// /// ```

// geometry.rs:L547:C0228
// /// # use gpui::Size;

// geometry.rs:L548:C0229
// /// let size1 = Size { width: 30, height: 40 };

// geometry.rs:L549:C0230
// /// let size2 = Size { width: 50, height: 20 };

// geometry.rs:L550:C0231
// /// let max_size = size1.max(&size2);

// geometry.rs:L551:C0232
// /// assert_eq!(max_size, Size { width: 50, height: 40 });

// geometry.rs:L552:C0233
// /// ```

// geometry.rs:L568:C0234
// /// Returns a new `Size` with the minimum width and height from `self` and `other`.

// geometry.rs:L569:C0235
// ///

// geometry.rs:L570:C0236
// /// # Arguments

// geometry.rs:L571:C0237
// ///

// geometry.rs:L572:C0238
// /// * `other` - A reference to another `Size` to compare with `self`.

// geometry.rs:L573:C0239
// ///

// geometry.rs:L574:C0240
// /// # Examples

// geometry.rs:L575:C0241
// ///

// geometry.rs:L576:C0242
// /// ```

// geometry.rs:L577:C0243
// /// # use gpui::Size;

// geometry.rs:L578:C0244
// /// let size1 = Size { width: 30, height: 40 };

// geometry.rs:L579:C0245
// /// let size2 = Size { width: 50, height: 20 };

// geometry.rs:L580:C0246
// /// let min_size = size1.min(&size2);

// geometry.rs:L581:C0247
// /// assert_eq!(min_size, Size { width: 30, height: 20 });

// geometry.rs:L582:C0248
// /// ```

// geometry.rs:L670:C0249
// /// Returns a `Size` with both width and height set to fill the available space.

// geometry.rs:L671:C0250
// ///

// geometry.rs:L672:C0251
// /// This function creates a `Size` instance where both the width and height are set to `Length::Definite(DefiniteLength::Fraction(1.0))`,

// geometry.rs:L673:C0252
// /// which represents 100% of the available space in both dimensions.

// geometry.rs:L674:C0253
// ///

// geometry.rs:L675:C0254
// /// # Returns

// geometry.rs:L676:C0255
// ///

// geometry.rs:L677:C0256
// /// A `Size<Length>` that will fill the available space when used in a layout.

// geometry.rs:L687:C0257
// /// Returns a `Size` with both width and height set to `auto`, which allows the layout engine to determine the size.

// geometry.rs:L688:C0258
// ///

// geometry.rs:L689:C0259
// /// This function creates a `Size` instance where both the width and height are set to `Length::Auto`,

// geometry.rs:L690:C0260
// /// indicating that their size should be computed based on the layout context, such as the content size or

// geometry.rs:L691:C0261
// /// available space.

// geometry.rs:L692:C0262
// ///

// geometry.rs:L693:C0263
// /// # Returns

// geometry.rs:L694:C0264
// ///

// geometry.rs:L695:C0265
// /// A `Size<Length>` with width and height set to `Length::Auto`.

// geometry.rs:L704:C0266
// /// Represents a rectangular area in a 2D space with an origin point and a size.

// geometry.rs:L705:C0267
// ///

// geometry.rs:L706:C0268
// /// The `Bounds` struct is generic over a type `T` which represents the type of the coordinate system.

// geometry.rs:L707:C0269
// /// The origin is represented as a `Point<T>` which defines the top left corner of the rectangle,

// geometry.rs:L708:C0270
// /// and the size is represented as a `Size<T>` which defines the width and height of the rectangle.

// geometry.rs:L709:C0271
// ///

// geometry.rs:L710:C0272
// /// # Examples

// geometry.rs:L711:C0273
// ///

// geometry.rs:L712:C0274
// /// ```

// geometry.rs:L713:C0275
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L714:C0276
// /// let origin = Point { x: 0, y: 0 };

// geometry.rs:L715:C0277
// /// let size = Size { width: 10, height: 20 };

// geometry.rs:L716:C0278
// /// let bounds = Bounds::new(origin, size);

// geometry.rs:L717:C0279
// ///

// geometry.rs:L718:C0280
// /// assert_eq!(bounds.origin, origin);

// geometry.rs:L719:C0281
// /// assert_eq!(bounds.size, size);

// geometry.rs:L720:C0282
// /// ```

// geometry.rs:L725:C0283
// /// The origin point of this area.

// geometry.rs:L727:C0284
// /// The size of the rectangle.

// geometry.rs:L731:C0285
// /// Create a bounds with the given origin and size

// geometry.rs:L740:C0286
// /// Generate a centered bounds for the given display or primary display if none is provided

// geometry.rs:L757:C0287
// /// Generate maximized bounds for the given display or primary display if none is provided

// geometry.rs:L776:C0288
// /// Creates a new `Bounds` with the specified origin and size.

// geometry.rs:L777:C0289
// ///

// geometry.rs:L778:C0290
// /// # Arguments

// geometry.rs:L779:C0291
// ///

// geometry.rs:L780:C0292
// /// * `origin` - A `Point<T>` representing the origin of the bounds.

// geometry.rs:L781:C0293
// /// * `size` - A `Size<T>` representing the size of the bounds.

// geometry.rs:L782:C0294
// ///

// geometry.rs:L783:C0295
// /// # Returns

// geometry.rs:L784:C0296
// ///

// geometry.rs:L785:C0297
// /// Returns a `Bounds<T>` that has the given origin and size.

// geometry.rs:L795:C0298
// /// Constructs a `Bounds` from two corner points: the top left and bottom right corners.

// geometry.rs:L796:C0299
// ///

// geometry.rs:L797:C0300
// /// This function calculates the origin and size of the `Bounds` based on the provided corner points.

// geometry.rs:L798:C0301
// /// The origin is set to the top left corner, and the size is determined by the difference between

// geometry.rs:L799:C0302
// /// the x and y coordinates of the bottom right and top left points.

// geometry.rs:L800:C0303
// ///

// geometry.rs:L801:C0304
// /// # Arguments

// geometry.rs:L802:C0305
// ///

// geometry.rs:L803:C0306
// /// * `top_left` - A `Point<T>` representing the top left corner of the rectangle.

// geometry.rs:L804:C0307
// /// * `bottom_right` - A `Point<T>` representing the bottom right corner of the rectangle.

// geometry.rs:L805:C0308
// ///

// geometry.rs:L806:C0309
// /// # Returns

// geometry.rs:L807:C0310
// ///

// geometry.rs:L808:C0311
// /// Returns a `Bounds<T>` that encompasses the area defined by the two corner points.

// geometry.rs:L809:C0312
// ///

// geometry.rs:L810:C0313
// /// # Examples

// geometry.rs:L811:C0314
// ///

// geometry.rs:L812:C0315
// /// ```

// geometry.rs:L813:C0316
// /// # use gpui::{Bounds, Point};

// geometry.rs:L814:C0317
// /// let top_left = Point { x: 0, y: 0 };

// geometry.rs:L815:C0318
// /// let bottom_right = Point { x: 10, y: 10 };

// geometry.rs:L816:C0319
// /// let bounds = Bounds::from_corners(top_left, bottom_right);

// geometry.rs:L817:C0320
// ///

// geometry.rs:L818:C0321
// /// assert_eq!(bounds.origin, top_left);

// geometry.rs:L819:C0322
// /// assert_eq!(bounds.size.width, 10);

// geometry.rs:L820:C0323
// /// assert_eq!(bounds.size.height, 10);

// geometry.rs:L821:C0324
// /// ```

// geometry.rs:L839:C0325
// /// Constructs a `Bounds` from a corner point and size. The specified corner will be placed at

// geometry.rs:L840:C0326
// /// the specified origin.

// geometry.rs:L882:C0327
// /// Creates a new bounds centered at the given point.

// geometry.rs:L896:C0328
// /// Returns the top center point of the bounds.

// geometry.rs:L904:C0329
// /// Returns the bottom center point of the bounds.

// geometry.rs:L912:C0330
// /// Returns the left center point of the bounds.

// geometry.rs:L920:C0331
// /// Returns the right center point of the bounds.

// geometry.rs:L933:C0332
// /// Checks if this `Bounds` intersects with another `Bounds`.

// geometry.rs:L934:C0333
// ///

// geometry.rs:L935:C0334
// /// Two `Bounds` instances intersect if they overlap in the 2D space they occupy.

// geometry.rs:L936:C0335
// /// This method checks if there is any overlapping area between the two bounds.

// geometry.rs:L937:C0336
// ///

// geometry.rs:L938:C0337
// /// # Arguments

// geometry.rs:L939:C0338
// ///

// geometry.rs:L940:C0339
// /// * `other` - A reference to another `Bounds` to check for intersection with.

// geometry.rs:L941:C0340
// ///

// geometry.rs:L942:C0341
// /// # Returns

// geometry.rs:L943:C0342
// ///

// geometry.rs:L944:C0343
// /// Returns `true` if there is any intersection between the two bounds, `false` otherwise.

// geometry.rs:L945:C0344
// ///

// geometry.rs:L946:C0345
// /// # Examples

// geometry.rs:L947:C0346
// ///

// geometry.rs:L948:C0347
// /// ```

// geometry.rs:L949:C0348
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L950:C0349
// /// let bounds1 = Bounds {

// geometry.rs:L951:C0350
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L952:C0351
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L953:C0352
// /// };

// geometry.rs:L954:C0353
// /// let bounds2 = Bounds {

// geometry.rs:L955:C0354
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L956:C0355
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L957:C0356
// /// };

// geometry.rs:L958:C0357
// /// let bounds3 = Bounds {

// geometry.rs:L959:C0358
// ///     origin: Point { x: 20, y: 20 },

// geometry.rs:L960:C0359
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L961:C0360
// /// };

// geometry.rs:L962:C0361
// ///

// geometry.rs:L963:C0362
// /// assert_eq!(bounds1.intersects(&bounds2), true); // Overlapping bounds

// geometry.rs:L964:C0363
// /// assert_eq!(bounds1.intersects(&bounds3), false); // Non-overlapping bounds

// geometry.rs:L965:C0364
// /// ```

// geometry.rs:L981:C0365
// /// Returns the center point of the bounds.

// geometry.rs:L982:C0366
// ///

// geometry.rs:L983:C0367
// /// Calculates the center by taking the origin's x and y coordinates and adding half the width and height

// geometry.rs:L984:C0368
// /// of the bounds, respectively. The center is represented as a `Point<T>` where `T` is the type of the

// geometry.rs:L985:C0369
// /// coordinate system.

// geometry.rs:L986:C0370
// ///

// geometry.rs:L987:C0371
// /// # Returns

// geometry.rs:L988:C0372
// ///

// geometry.rs:L989:C0373
// /// A `Point<T>` representing the center of the bounds.

// geometry.rs:L990:C0374
// ///

// geometry.rs:L991:C0375
// /// # Examples

// geometry.rs:L992:C0376
// ///

// geometry.rs:L993:C0377
// /// ```

// geometry.rs:L994:C0378
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L995:C0379
// /// let bounds = Bounds {

// geometry.rs:L996:C0380
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L997:C0381
// ///     size: Size { width: 10, height: 20 },

// geometry.rs:L998:C0382
// /// };

// geometry.rs:L999:C0383
// /// let center = bounds.center();

// geometry.rs:L1000:C0384
// /// assert_eq!(center, Point { x: 5, y: 10 });

// geometry.rs:L1001:C0385
// /// ```

// geometry.rs:L1014:C0386
// /// Calculates the half perimeter of a rectangle defined by the bounds.

// geometry.rs:L1015:C0387
// ///

// geometry.rs:L1016:C0388
// /// The half perimeter is calculated as the sum of the width and the height of the rectangle.

// geometry.rs:L1017:C0389
// /// This method is generic over the type `T` which must implement the `Sub` trait to allow

// geometry.rs:L1018:C0390
// /// calculation of the width and height from the bounds' origin and size, as well as the `Add` trait

// geometry.rs:L1019:C0391
// /// to sum the width and height for the half perimeter.

// geometry.rs:L1020:C0392
// ///

// geometry.rs:L1021:C0393
// /// # Examples

// geometry.rs:L1022:C0394
// ///

// geometry.rs:L1023:C0395
// /// ```

// geometry.rs:L1024:C0396
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1025:C0397
// /// let bounds = Bounds {

// geometry.rs:L1026:C0398
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1027:C0399
// ///     size: Size { width: 10, height: 20 },

// geometry.rs:L1028:C0400
// /// };

// geometry.rs:L1029:C0401
// /// let half_perimeter = bounds.half_perimeter();

// geometry.rs:L1030:C0402
// /// assert_eq!(half_perimeter, 30);

// geometry.rs:L1031:C0403
// /// ```

// geometry.rs:L1041:C0404
// /// Dilates the bounds by a specified amount in all directions.

// geometry.rs:L1042:C0405
// ///

// geometry.rs:L1043:C0406
// /// This method expands the bounds by the given `amount`, increasing the size

// geometry.rs:L1044:C0407
// /// and adjusting the origin so that the bounds grow outwards equally in all directions.

// geometry.rs:L1045:C0408
// /// The resulting bounds will have its width and height increased by twice the `amount`

// geometry.rs:L1046:C0409
// /// (since it grows in both directions), and the origin will be moved by `-amount`

// geometry.rs:L1047:C0410
// /// in both the x and y directions.

// geometry.rs:L1048:C0411
// ///

// geometry.rs:L1049:C0412
// /// # Arguments

// geometry.rs:L1050:C0413
// ///

// geometry.rs:L1051:C0414
// /// * `amount` - The amount by which to dilate the bounds.

// geometry.rs:L1052:C0415
// ///

// geometry.rs:L1053:C0416
// /// # Examples

// geometry.rs:L1054:C0417
// ///

// geometry.rs:L1055:C0418
// /// ```

// geometry.rs:L1056:C0419
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1057:C0420
// /// let mut bounds = Bounds {

// geometry.rs:L1058:C0421
// ///     origin: Point { x: 10, y: 10 },

// geometry.rs:L1059:C0422
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1060:C0423
// /// };

// geometry.rs:L1061:C0424
// /// let expanded_bounds = bounds.dilate(5);

// geometry.rs:L1062:C0425
// /// assert_eq!(expanded_bounds, Bounds {

// geometry.rs:L1063:C0426
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L1064:C0427
// ///     size: Size { width: 20, height: 20 },

// geometry.rs:L1065:C0428
// /// });

// geometry.rs:L1066:C0429
// /// ```

// geometry.rs:L1076:C0430
// /// Extends the bounds different amounts in each direction.

// geometry.rs:L1100:C0431
// /// Inset the bounds by a specified amount. Equivalent to `dilate` with the amount negated.

// geometry.rs:L1101:C0432
// ///

// geometry.rs:L1102:C0433
// /// Note that this may panic if T does not support negative values.

// geometry.rs:L1111:C0434
// /// Calculates the intersection of two `Bounds` objects.

// geometry.rs:L1112:C0435
// ///

// geometry.rs:L1113:C0436
// /// This method computes the overlapping region of two `Bounds`. If the bounds do not intersect,

// geometry.rs:L1114:C0437
// /// the resulting `Bounds` will have a size with width and height of zero.

// geometry.rs:L1115:C0438
// ///

// geometry.rs:L1116:C0439
// /// # Arguments

// geometry.rs:L1117:C0440
// ///

// geometry.rs:L1118:C0441
// /// * `other` - A reference to another `Bounds` to intersect with.

// geometry.rs:L1119:C0442
// ///

// geometry.rs:L1120:C0443
// /// # Returns

// geometry.rs:L1121:C0444
// ///

// geometry.rs:L1122:C0445
// /// Returns a `Bounds` representing the intersection area. If there is no intersection,

// geometry.rs:L1123:C0446
// /// the returned `Bounds` will have a size with width and height of zero.

// geometry.rs:L1124:C0447
// ///

// geometry.rs:L1125:C0448
// /// # Examples

// geometry.rs:L1126:C0449
// ///

// geometry.rs:L1127:C0450
// /// ```

// geometry.rs:L1128:C0451
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1129:C0452
// /// let bounds1 = Bounds {

// geometry.rs:L1130:C0453
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1131:C0454
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1132:C0455
// /// };

// geometry.rs:L1133:C0456
// /// let bounds2 = Bounds {

// geometry.rs:L1134:C0457
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L1135:C0458
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1136:C0459
// /// };

// geometry.rs:L1137:C0460
// /// let intersection = bounds1.intersect(&bounds2);

// geometry.rs:L1138:C0461
// ///

// geometry.rs:L1139:C0462
// /// assert_eq!(intersection, Bounds {

// geometry.rs:L1140:C0463
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L1141:C0464
// ///     size: Size { width: 5, height: 5 },

// geometry.rs:L1142:C0465
// /// });

// geometry.rs:L1143:C0466
// /// ```

// geometry.rs:L1153:C0467
// /// Computes the union of two `Bounds`.

// geometry.rs:L1154:C0468
// ///

// geometry.rs:L1155:C0469
// /// This method calculates the smallest `Bounds` that contains both the current `Bounds` and the `other` `Bounds`.

// geometry.rs:L1156:C0470
// /// The resulting `Bounds` will have an origin that is the minimum of the origins of the two `Bounds`,

// geometry.rs:L1157:C0471
// /// and a size that encompasses the furthest extents of both `Bounds`.

// geometry.rs:L1158:C0472
// ///

// geometry.rs:L1159:C0473
// /// # Arguments

// geometry.rs:L1160:C0474
// ///

// geometry.rs:L1161:C0475
// /// * `other` - A reference to another `Bounds` to create a union with.

// geometry.rs:L1162:C0476
// ///

// geometry.rs:L1163:C0477
// /// # Returns

// geometry.rs:L1164:C0478
// ///

// geometry.rs:L1165:C0479
// /// Returns a `Bounds` representing the union of the two `Bounds`.

// geometry.rs:L1166:C0480
// ///

// geometry.rs:L1167:C0481
// /// # Examples

// geometry.rs:L1168:C0482
// ///

// geometry.rs:L1169:C0483
// /// ```

// geometry.rs:L1170:C0484
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1171:C0485
// /// let bounds1 = Bounds {

// geometry.rs:L1172:C0486
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1173:C0487
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1174:C0488
// /// };

// geometry.rs:L1175:C0489
// /// let bounds2 = Bounds {

// geometry.rs:L1176:C0490
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L1177:C0491
// ///     size: Size { width: 15, height: 15 },

// geometry.rs:L1178:C0492
// /// };

// geometry.rs:L1179:C0493
// /// let union_bounds = bounds1.union(&bounds2);

// geometry.rs:L1180:C0494
// ///

// geometry.rs:L1181:C0495
// /// assert_eq!(union_bounds, Bounds {

// geometry.rs:L1182:C0496
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1183:C0497
// ///     size: Size { width: 20, height: 20 },

// geometry.rs:L1184:C0498
// /// });

// geometry.rs:L1185:C0499
// /// ```

// geometry.rs:L1192:C0500
// /// Computes the smallest `Bounds` that covers the area of both `Bounds`.

// geometry.rs:L1193:C0501
// ///

// geometry.rs:L1194:C0502
// /// Unlike [`Bounds::union`], an empty `Bounds` covers nothing, so joining with it returns

// geometry.rs:L1195:C0503
// /// the other `Bounds` unchanged.

// geometry.rs:L1196:C0504
// ///

// geometry.rs:L1197:C0505
// /// # Examples

// geometry.rs:L1198:C0506
// ///

// geometry.rs:L1199:C0507
// /// ```

// geometry.rs:L1200:C0508
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1201:C0509
// /// let bounds = Bounds {

// geometry.rs:L1202:C0510
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L1203:C0511
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1204:C0512
// /// };

// geometry.rs:L1205:C0513
// /// let empty = Bounds {

// geometry.rs:L1206:C0514
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1207:C0515
// ///     size: Size { width: 0, height: 10 },

// geometry.rs:L1208:C0516
// /// };

// geometry.rs:L1209:C0517
// ///

// geometry.rs:L1210:C0518
// /// assert_eq!(bounds.join(&empty), bounds);

// geometry.rs:L1211:C0519
// /// assert_eq!(empty.join(&bounds), bounds);

// geometry.rs:L1212:C0520
// /// ```

// geometry.rs:L1228:C0521
// /// Computes the space available within outer bounds.

// geometry.rs:L1323:C0522
// /// Returns the top edge of the bounds.

// geometry.rs:L1324:C0523
// ///

// geometry.rs:L1325:C0524
// /// # Returns

// geometry.rs:L1326:C0525
// ///

// geometry.rs:L1327:C0526
// /// A value of type `T` representing the y-coordinate of the top edge of the bounds.

// geometry.rs:L1332:C0527
// /// Returns the bottom edge of the bounds.

// geometry.rs:L1333:C0528
// ///

// geometry.rs:L1334:C0529
// /// # Returns

// geometry.rs:L1335:C0530
// ///

// geometry.rs:L1336:C0531
// /// A value of type `T` representing the y-coordinate of the bottom edge of the bounds.

// geometry.rs:L1341:C0532
// /// Returns the left edge of the bounds.

// geometry.rs:L1342:C0533
// ///

// geometry.rs:L1343:C0534
// /// # Returns

// geometry.rs:L1344:C0535
// ///

// geometry.rs:L1345:C0536
// /// A value of type `T` representing the x-coordinate of the left edge of the bounds.

// geometry.rs:L1350:C0537
// /// Returns the right edge of the bounds.

// geometry.rs:L1351:C0538
// ///

// geometry.rs:L1352:C0539
// /// # Returns

// geometry.rs:L1353:C0540
// ///

// geometry.rs:L1354:C0541
// /// A value of type `T` representing the x-coordinate of the right edge of the bounds.

// geometry.rs:L1359:C0542
// /// Returns the top right corner point of the bounds.

// geometry.rs:L1360:C0543
// ///

// geometry.rs:L1361:C0544
// /// # Returns

// geometry.rs:L1362:C0545
// ///

// geometry.rs:L1363:C0546
// /// A `Point<T>` representing the top right corner of the bounds.

// geometry.rs:L1364:C0547
// ///

// geometry.rs:L1365:C0548
// /// # Examples

// geometry.rs:L1366:C0549
// ///

// geometry.rs:L1367:C0550
// /// ```

// geometry.rs:L1368:C0551
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1369:C0552
// /// let bounds = Bounds {

// geometry.rs:L1370:C0553
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1371:C0554
// ///     size: Size { width: 10, height: 20 },

// geometry.rs:L1372:C0555
// /// };

// geometry.rs:L1373:C0556
// /// let top_right = bounds.top_right();

// geometry.rs:L1374:C0557
// /// assert_eq!(top_right, Point { x: 10, y: 0 });

// geometry.rs:L1375:C0558
// /// ```

// geometry.rs:L1383:C0559
// /// Returns the bottom right corner point of the bounds.

// geometry.rs:L1384:C0560
// ///

// geometry.rs:L1385:C0561
// /// # Returns

// geometry.rs:L1386:C0562
// ///

// geometry.rs:L1387:C0563
// /// A `Point<T>` representing the bottom right corner of the bounds.

// geometry.rs:L1388:C0564
// ///

// geometry.rs:L1389:C0565
// /// # Examples

// geometry.rs:L1390:C0566
// ///

// geometry.rs:L1391:C0567
// /// ```

// geometry.rs:L1392:C0568
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1393:C0569
// /// let bounds = Bounds {

// geometry.rs:L1394:C0570
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1395:C0571
// ///     size: Size { width: 10, height: 20 },

// geometry.rs:L1396:C0572
// /// };

// geometry.rs:L1397:C0573
// /// let bottom_right = bounds.bottom_right();

// geometry.rs:L1398:C0574
// /// assert_eq!(bottom_right, Point { x: 10, y: 20 });

// geometry.rs:L1399:C0575
// /// ```

// geometry.rs:L1407:C0576
// /// Returns the bottom left corner point of the bounds.

// geometry.rs:L1408:C0577
// ///

// geometry.rs:L1409:C0578
// /// # Returns

// geometry.rs:L1410:C0579
// ///

// geometry.rs:L1411:C0580
// /// A `Point<T>` representing the bottom left corner of the bounds.

// geometry.rs:L1412:C0581
// ///

// geometry.rs:L1413:C0582
// /// # Examples

// geometry.rs:L1414:C0583
// ///

// geometry.rs:L1415:C0584
// /// ```

// geometry.rs:L1416:C0585
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1417:C0586
// /// let bounds = Bounds {

// geometry.rs:L1418:C0587
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1419:C0588
// ///     size: Size { width: 10, height: 20 },

// geometry.rs:L1420:C0589
// /// };

// geometry.rs:L1421:C0590
// /// let bottom_left = bounds.bottom_left();

// geometry.rs:L1422:C0591
// /// assert_eq!(bottom_left, Point { x: 0, y: 20 });

// geometry.rs:L1423:C0592
// /// ```

// geometry.rs:L1436:C0593
// /// Returns the requested corner point of the bounds.

// geometry.rs:L1437:C0594
// ///

// geometry.rs:L1438:C0595
// /// # Returns

// geometry.rs:L1439:C0596
// ///

// geometry.rs:L1440:C0597
// /// A `Point<T>` representing the corner of the bounds requested by the parameter.

// geometry.rs:L1441:C0598
// ///

// geometry.rs:L1442:C0599
// /// # Examples

// geometry.rs:L1443:C0600
// ///

// geometry.rs:L1444:C0601
// /// ```

// geometry.rs:L1445:C0602
// /// use gpui::{Bounds, Anchor, Point, Size};

// geometry.rs:L1446:C0603
// /// let bounds = Bounds {

// geometry.rs:L1447:C0604
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1448:C0605
// ///     size: Size { width: 10, height: 20 },

// geometry.rs:L1449:C0606
// /// };

// geometry.rs:L1450:C0607
// /// let bottom_left = bounds.corner(Anchor::BottomLeft);

// geometry.rs:L1451:C0608
// /// assert_eq!(bottom_left, Point { x: 0, y: 20 });

// geometry.rs:L1452:C0609
// /// ```

// geometry.rs:L1471:C0610
// /// Checks if the given point is within the bounds.

// geometry.rs:L1472:C0611
// ///

// geometry.rs:L1473:C0612
// /// This method determines whether a point lies inside the rectangle defined by the bounds,

// geometry.rs:L1474:C0613
// /// including the edges. The point is considered inside if its x-coordinate is greater than

// geometry.rs:L1475:C0614
// /// or equal to the left edge and less than or equal to the right edge, and its y-coordinate

// geometry.rs:L1476:C0615
// /// is greater than or equal to the top edge and less than or equal to the bottom edge of the bounds.

// geometry.rs:L1477:C0616
// ///

// geometry.rs:L1478:C0617
// /// # Arguments

// geometry.rs:L1479:C0618
// ///

// geometry.rs:L1480:C0619
// /// * `point` - A reference to a `Point<T>` that represents the point to check.

// geometry.rs:L1481:C0620
// ///

// geometry.rs:L1482:C0621
// /// # Returns

// geometry.rs:L1483:C0622
// ///

// geometry.rs:L1484:C0623
// /// Returns `true` if the point is within the bounds, `false` otherwise.

// geometry.rs:L1485:C0624
// ///

// geometry.rs:L1486:C0625
// /// # Examples

// geometry.rs:L1487:C0626
// ///

// geometry.rs:L1488:C0627
// /// ```

// geometry.rs:L1489:C0628
// /// # use gpui::{Point, Bounds, Size};

// geometry.rs:L1490:C0629
// /// let bounds = Bounds {

// geometry.rs:L1491:C0630
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1492:C0631
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1493:C0632
// /// };

// geometry.rs:L1494:C0633
// /// let inside_point = Point { x: 5, y: 5 };

// geometry.rs:L1495:C0634
// /// let outside_point = Point { x: 15, y: 15 };

// geometry.rs:L1496:C0635
// ///

// geometry.rs:L1497:C0636
// /// assert!(bounds.contains(&inside_point));

// geometry.rs:L1498:C0637
// /// assert!(!bounds.contains(&outside_point));

// geometry.rs:L1499:C0638
// /// ```

// geometry.rs:L1507:C0639
// /// Checks if this bounds is completely contained within another bounds.

// geometry.rs:L1508:C0640
// ///

// geometry.rs:L1509:C0641
// /// This method determines whether the current bounds is entirely enclosed by the given bounds.

// geometry.rs:L1510:C0642
// /// A bounds is considered to be contained within another if its origin (top-left corner) and

// geometry.rs:L1511:C0643
// /// its bottom-right corner are both contained within the other bounds.

// geometry.rs:L1512:C0644
// ///

// geometry.rs:L1513:C0645
// /// # Arguments

// geometry.rs:L1514:C0646
// ///

// geometry.rs:L1515:C0647
// /// * `other` - A reference to another `Bounds` that might contain this bounds.

// geometry.rs:L1516:C0648
// ///

// geometry.rs:L1517:C0649
// /// # Returns

// geometry.rs:L1518:C0650
// ///

// geometry.rs:L1519:C0651
// /// Returns `true` if this bounds is completely inside the other bounds, `false` otherwise.

// geometry.rs:L1520:C0652
// ///

// geometry.rs:L1521:C0653
// /// # Examples

// geometry.rs:L1522:C0654
// ///

// geometry.rs:L1523:C0655
// /// ```

// geometry.rs:L1524:C0656
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1525:C0657
// /// let outer_bounds = Bounds {

// geometry.rs:L1526:C0658
// ///     origin: Point { x: 0, y: 0 },

// geometry.rs:L1527:C0659
// ///     size: Size { width: 20, height: 20 },

// geometry.rs:L1528:C0660
// /// };

// geometry.rs:L1529:C0661
// /// let inner_bounds = Bounds {

// geometry.rs:L1530:C0662
// ///     origin: Point { x: 5, y: 5 },

// geometry.rs:L1531:C0663
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1532:C0664
// /// };

// geometry.rs:L1533:C0665
// /// let overlapping_bounds = Bounds {

// geometry.rs:L1534:C0666
// ///     origin: Point { x: 15, y: 15 },

// geometry.rs:L1535:C0667
// ///     size: Size { width: 10, height: 10 },

// geometry.rs:L1536:C0668
// /// };

// geometry.rs:L1537:C0669
// ///

// geometry.rs:L1538:C0670
// /// assert!(inner_bounds.is_contained_within(&outer_bounds));

// geometry.rs:L1539:C0671
// /// assert!(!overlapping_bounds.is_contained_within(&outer_bounds));

// geometry.rs:L1540:C0672
// /// ```

// geometry.rs:L1545:C0673
// /// Applies a function to the origin and size of the bounds, producing a new `Bounds<U>`.

// geometry.rs:L1546:C0674
// ///

// geometry.rs:L1547:C0675
// /// This method allows for converting a `Bounds<T>` to a `Bounds<U>` by specifying a closure

// geometry.rs:L1548:C0676
// /// that defines how to convert between the two types. The closure is applied to the `origin` and

// geometry.rs:L1549:C0677
// /// `size` fields, resulting in new bounds of the desired type.

// geometry.rs:L1550:C0678
// ///

// geometry.rs:L1551:C0679
// /// # Arguments

// geometry.rs:L1552:C0680
// ///

// geometry.rs:L1553:C0681
// /// * `f` - A closure that takes a value of type `T` and returns a value of type `U`.

// geometry.rs:L1554:C0682
// ///

// geometry.rs:L1555:C0683
// /// # Returns

// geometry.rs:L1556:C0684
// ///

// geometry.rs:L1557:C0685
// /// Returns a new `Bounds<U>` with the origin and size mapped by the provided function.

// geometry.rs:L1558:C0686
// ///

// geometry.rs:L1559:C0687
// /// # Examples

// geometry.rs:L1560:C0688
// ///

// geometry.rs:L1561:C0689
// /// ```

// geometry.rs:L1562:C0690
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1563:C0691
// /// let bounds = Bounds {

// geometry.rs:L1564:C0692
// ///     origin: Point { x: 10.0, y: 10.0 },

// geometry.rs:L1565:C0693
// ///     size: Size { width: 10.0, height: 20.0 },

// geometry.rs:L1566:C0694
// /// };

// geometry.rs:L1567:C0695
// /// let new_bounds = bounds.map(|value| value as f64 * 1.5);

// geometry.rs:L1568:C0696
// ///

// geometry.rs:L1569:C0697
// /// assert_eq!(new_bounds, Bounds {

// geometry.rs:L1570:C0698
// ///     origin: Point { x: 15.0, y: 15.0 },

// geometry.rs:L1571:C0699
// ///     size: Size { width: 15.0, height: 30.0 },

// geometry.rs:L1572:C0700
// /// });

// geometry.rs:L1573:C0701
// /// ```

// geometry.rs:L1584:C0702
// /// Applies a function to the origin  of the bounds, producing a new `Bounds` with the new origin

// geometry.rs:L1585:C0703
// ///

// geometry.rs:L1586:C0704
// /// # Examples

// geometry.rs:L1587:C0705
// ///

// geometry.rs:L1588:C0706
// /// ```

// geometry.rs:L1589:C0707
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1590:C0708
// /// let bounds = Bounds {

// geometry.rs:L1591:C0709
// ///     origin: Point { x: 10.0, y: 10.0 },

// geometry.rs:L1592:C0710
// ///     size: Size { width: 10.0, height: 20.0 },

// geometry.rs:L1593:C0711
// /// };

// geometry.rs:L1594:C0712
// /// let new_bounds = bounds.map_origin(|value| value * 1.5);

// geometry.rs:L1595:C0713
// ///

// geometry.rs:L1596:C0714
// /// assert_eq!(new_bounds, Bounds {

// geometry.rs:L1597:C0715
// ///     origin: Point { x: 15.0, y: 15.0 },

// geometry.rs:L1598:C0716
// ///     size: Size { width: 10.0, height: 20.0 },

// geometry.rs:L1599:C0717
// /// });

// geometry.rs:L1600:C0718
// /// ```

// geometry.rs:L1608:C0719
// /// Applies a function to the origin  of the bounds, producing a new `Bounds` with the new origin

// geometry.rs:L1609:C0720
// ///

// geometry.rs:L1610:C0721
// /// # Examples

// geometry.rs:L1611:C0722
// ///

// geometry.rs:L1612:C0723
// /// ```

// geometry.rs:L1613:C0724
// /// # use gpui::{Bounds, Point, Size};

// geometry.rs:L1614:C0725
// /// let bounds = Bounds {

// geometry.rs:L1615:C0726
// ///     origin: Point { x: 10.0, y: 10.0 },

// geometry.rs:L1616:C0727
// ///     size: Size { width: 10.0, height: 20.0 },

// geometry.rs:L1617:C0728
// /// };

// geometry.rs:L1618:C0729
// /// let new_bounds = bounds.map_size(|value| value * 1.5);

// geometry.rs:L1619:C0730
// ///

// geometry.rs:L1620:C0731
// /// assert_eq!(new_bounds, Bounds {

// geometry.rs:L1621:C0732
// ///     origin: Point { x: 10.0, y: 10.0 },

// geometry.rs:L1622:C0733
// ///     size: Size { width: 15.0, height: 30.0 },

// geometry.rs:L1623:C0734
// /// });

// geometry.rs:L1624:C0735
// /// ```

// geometry.rs:L1637:C0736
// /// Convert a point to the coordinate space defined by this Bounds

// geometry.rs:L1644:C0737
// /// Checks if the bounds represent an empty area.

// geometry.rs:L1645:C0738
// ///

// geometry.rs:L1646:C0739
// /// # Returns

// geometry.rs:L1647:C0740
// ///

// geometry.rs:L1648:C0741
// /// Returns `true` if either the width or the height of the bounds is less than or equal to zero, indicating an empty area.

// geometry.rs:L1650:C0742
// /// Checks if the bounds represent an empty area.

// geometry.rs:L1651:C0743
// ///

// geometry.rs:L1652:C0744
// /// # Returns

// geometry.rs:L1653:C0745
// ///

// geometry.rs:L1654:C0746
// /// Returns `true` if either the width or the height of the bounds is less than or equal to zero, indicating an empty area.

// geometry.rs:L1674:C0747
// /// Converts the size from physical to logical pixels.

// geometry.rs:L1684:C0748
// /// Converts the size from logical to physical pixels.

// geometry.rs:L1694:C0749
// /// Scales the bounds by a given factor, typically used to adjust for display scaling.

// geometry.rs:L1695:C0750
// ///

// geometry.rs:L1696:C0751
// /// This method multiplies the origin and size of the bounds by the provided scaling factor,

// geometry.rs:L1697:C0752
// /// resulting in a new `Bounds<ScaledPixels>` that is proportionally larger or smaller

// geometry.rs:L1698:C0753
// /// depending on the scaling factor. This can be used to ensure that the bounds are properly

// geometry.rs:L1699:C0754
// /// scaled for different display densities.

// geometry.rs:L1700:C0755
// ///

// geometry.rs:L1701:C0756
// /// # Arguments

// geometry.rs:L1702:C0757
// ///

// geometry.rs:L1703:C0758
// /// * `factor` - The scaling factor to apply to the origin and size, typically the display's scaling factor.

// geometry.rs:L1704:C0759
// ///

// geometry.rs:L1705:C0760
// /// # Returns

// geometry.rs:L1706:C0761
// ///

// geometry.rs:L1707:C0762
// /// Returns a new `Bounds<ScaledPixels>` that represents the scaled bounds.

// geometry.rs:L1708:C0763
// ///

// geometry.rs:L1709:C0764
// /// # Examples

// geometry.rs:L1710:C0765
// ///

// geometry.rs:L1711:C0766
// /// ```

// geometry.rs:L1712:C0767
// /// # use gpui::{Bounds, Point, Size, Pixels, ScaledPixels, DevicePixels};

// geometry.rs:L1713:C0768
// /// let bounds = Bounds {

// geometry.rs:L1714:C0769
// ///     origin: Point { x: Pixels::from(10.0), y: Pixels::from(20.0) },

// geometry.rs:L1715:C0770
// ///     size: Size { width: Pixels::from(30.0), height: Pixels::from(40.0) },

// geometry.rs:L1716:C0771
// /// };

// geometry.rs:L1717:C0772
// /// let display_scale_factor = 2.0;

// geometry.rs:L1718:C0773
// /// let scaled_bounds = bounds.scale(display_scale_factor);

// geometry.rs:L1719:C0774
// /// assert_eq!(scaled_bounds, Bounds {

// geometry.rs:L1720:C0775
// ///     origin: Point {

// geometry.rs:L1721:C0776
// ///         x: ScaledPixels::from(20.0),

// geometry.rs:L1722:C0777
// ///         y: ScaledPixels::from(40.0),

// geometry.rs:L1723:C0778
// ///     },

// geometry.rs:L1724:C0779
// ///     size: Size {

// geometry.rs:L1725:C0780
// ///         width: ScaledPixels::from(60.0),

// geometry.rs:L1726:C0781
// ///         height: ScaledPixels::from(80.0)

// geometry.rs:L1727:C0782
// ///     },

// geometry.rs:L1728:C0783
// /// });

// geometry.rs:L1729:C0784
// /// ```

// geometry.rs:L1737:C0785
// /// Convert the bounds from logical pixels to physical pixels

// geometry.rs:L1750:C0786
// /// Convert the bounds from physical pixels to logical pixels

// geometry.rs:L1762:C0787
// /// Represents the edges of a box in a 2D space, such as padding or margin.

// geometry.rs:L1763:C0788
// ///

// geometry.rs:L1764:C0789
// /// Each field represents the size of the edge on one side of the box: `top`, `right`, `bottom`, and `left`.

// geometry.rs:L1765:C0790
// ///

// geometry.rs:L1766:C0791
// /// # Examples

// geometry.rs:L1767:C0792
// ///

// geometry.rs:L1768:C0793
// /// ```

// geometry.rs:L1769:C0794
// /// # use gpui::Edges;

// geometry.rs:L1770:C0795
// /// let edges = Edges {

// geometry.rs:L1771:C0796
// ///     top: 10.0,

// geometry.rs:L1772:C0797
// ///     right: 20.0,

// geometry.rs:L1773:C0798
// ///     bottom: 30.0,

// geometry.rs:L1774:C0799
// ///     left: 40.0,

// geometry.rs:L1775:C0800
// /// };

// geometry.rs:L1776:C0801
// ///

// geometry.rs:L1777:C0802
// /// assert_eq!(edges.top, 10.0);

// geometry.rs:L1778:C0803
// /// assert_eq!(edges.right, 20.0);

// geometry.rs:L1779:C0804
// /// assert_eq!(edges.bottom, 30.0);

// geometry.rs:L1780:C0805
// /// assert_eq!(edges.left, 40.0);

// geometry.rs:L1781:C0806
// /// ```

// geometry.rs:L1786:C0807
// /// The size of the top edge.

// geometry.rs:L1788:C0808
// /// The size of the right edge.

// geometry.rs:L1790:C0809
// /// The size of the bottom edge.

// geometry.rs:L1792:C0810
// /// The size of the left edge.

// geometry.rs:L1844:C0811
// /// Constructs `Edges` where all sides are set to the same specified value.

// geometry.rs:L1845:C0812
// ///

// geometry.rs:L1846:C0813
// /// This function creates an `Edges` instance with the `top`, `right`, `bottom`, and `left` fields all initialized

// geometry.rs:L1847:C0814
// /// to the same value provided as an argument. This is useful when you want to have uniform edges around a box,

// geometry.rs:L1848:C0815
// /// such as padding or margin with the same size on all sides.

// geometry.rs:L1849:C0816
// ///

// geometry.rs:L1850:C0817
// /// # Arguments

// geometry.rs:L1851:C0818
// ///

// geometry.rs:L1852:C0819
// /// * `value` - The value to set for all four sides of the edges.

// geometry.rs:L1853:C0820
// ///

// geometry.rs:L1854:C0821
// /// # Returns

// geometry.rs:L1855:C0822
// ///

// geometry.rs:L1856:C0823
// /// An `Edges` instance with all sides set to the given value.

// geometry.rs:L1857:C0824
// ///

// geometry.rs:L1858:C0825
// /// # Examples

// geometry.rs:L1859:C0826
// ///

// geometry.rs:L1860:C0827
// /// ```

// geometry.rs:L1861:C0828
// /// # use gpui::Edges;

// geometry.rs:L1862:C0829
// /// let uniform_edges = Edges::all(10.0);

// geometry.rs:L1863:C0830
// /// assert_eq!(uniform_edges.top, 10.0);

// geometry.rs:L1864:C0831
// /// assert_eq!(uniform_edges.right, 10.0);

// geometry.rs:L1865:C0832
// /// assert_eq!(uniform_edges.bottom, 10.0);

// geometry.rs:L1866:C0833
// /// assert_eq!(uniform_edges.left, 10.0);

// geometry.rs:L1867:C0834
// /// ```

// geometry.rs:L1877:C0835
// /// Applies a function to each field of the `Edges`, producing a new `Edges<U>`.

// geometry.rs:L1878:C0836
// ///

// geometry.rs:L1879:C0837
// /// This method allows for converting an `Edges<T>` to an `Edges<U>` by specifying a closure

// geometry.rs:L1880:C0838
// /// that defines how to convert between the two types. The closure is applied to each field

// geometry.rs:L1881:C0839
// /// (`top`, `right`, `bottom`, `left`), resulting in new edges of the desired type.

// geometry.rs:L1882:C0840
// ///

// geometry.rs:L1883:C0841
// /// # Arguments

// geometry.rs:L1884:C0842
// ///

// geometry.rs:L1885:C0843
// /// * `f` - A closure that takes a reference to a value of type `T` and returns a value of type `U`.

// geometry.rs:L1886:C0844
// ///

// geometry.rs:L1887:C0845
// /// # Returns

// geometry.rs:L1888:C0846
// ///

// geometry.rs:L1889:C0847
// /// Returns a new `Edges<U>` with each field mapped by the provided function.

// geometry.rs:L1890:C0848
// ///

// geometry.rs:L1891:C0849
// /// # Examples

// geometry.rs:L1892:C0850
// ///

// geometry.rs:L1893:C0851
// /// ```

// geometry.rs:L1894:C0852
// /// # use gpui::Edges;

// geometry.rs:L1895:C0853
// /// let edges = Edges { top: 10, right: 20, bottom: 30, left: 40 };

// geometry.rs:L1896:C0854
// /// let edges_float = edges.map(|&value| value as f32 * 1.1);

// geometry.rs:L1897:C0855
// /// assert_eq!(edges_float, Edges { top: 11.0, right: 22.0, bottom: 33.0, left: 44.0 });

// geometry.rs:L1898:C0856
// /// ```

// geometry.rs:L1911:C0857
// /// Checks if any of the edges satisfy a given predicate.

// geometry.rs:L1912:C0858
// ///

// geometry.rs:L1913:C0859
// /// This method applies a predicate function to each field of the `Edges` and returns `true` if any field satisfies the predicate.

// geometry.rs:L1914:C0860
// ///

// geometry.rs:L1915:C0861
// /// # Arguments

// geometry.rs:L1916:C0862
// ///

// geometry.rs:L1917:C0863
// /// * `predicate` - A closure that takes a reference to a value of type `T` and returns a `bool`.

// geometry.rs:L1918:C0864
// ///

// geometry.rs:L1919:C0865
// /// # Returns

// geometry.rs:L1920:C0866
// ///

// geometry.rs:L1921:C0867
// /// Returns `true` if the predicate returns `true` for any of the edge values, `false` otherwise.

// geometry.rs:L1922:C0868
// ///

// geometry.rs:L1923:C0869
// /// # Examples

// geometry.rs:L1924:C0870
// ///

// geometry.rs:L1925:C0871
// /// ```

// geometry.rs:L1926:C0872
// /// # use gpui::Edges;

// geometry.rs:L1927:C0873
// /// let edges = Edges {

// geometry.rs:L1928:C0874
// ///     top: 10,

// geometry.rs:L1929:C0875
// ///     right: 0,

// geometry.rs:L1930:C0876
// ///     bottom: 5,

// geometry.rs:L1931:C0877
// ///     left: 0,

// geometry.rs:L1932:C0878
// /// };

// geometry.rs:L1933:C0879
// ///

// geometry.rs:L1934:C0880
// /// assert!(edges.any(|value| *value == 0));

// geometry.rs:L1935:C0881
// /// assert!(edges.any(|value| *value > 0));

// geometry.rs:L1936:C0882
// /// assert!(!edges.any(|value| *value > 10));

// geometry.rs:L1937:C0883
// /// ```

// geometry.rs:L1947:C0884
// /// Sets the edges of the `Edges` struct to `auto`, which is a special value that allows the layout engine to automatically determine the size of the edges.

// geometry.rs:L1948:C0885
// ///

// geometry.rs:L1949:C0886
// /// This is typically used in layout contexts where the exact size of the edges is not important, or when the size should be calculated based on the content or container.

// geometry.rs:L1950:C0887
// ///

// geometry.rs:L1951:C0888
// /// # Returns

// geometry.rs:L1952:C0889
// ///

// geometry.rs:L1953:C0890
// /// Returns an `Edges<Length>` with all edges set to `Length::Auto`.

// geometry.rs:L1954:C0891
// ///

// geometry.rs:L1955:C0892
// /// # Examples

// geometry.rs:L1956:C0893
// ///

// geometry.rs:L1957:C0894
// /// ```

// geometry.rs:L1958:C0895
// /// # use gpui::{Edges, Length};

// geometry.rs:L1959:C0896
// /// let auto_edges = Edges::auto();

// geometry.rs:L1960:C0897
// /// assert_eq!(auto_edges.top, Length::Auto);

// geometry.rs:L1961:C0898
// /// assert_eq!(auto_edges.right, Length::Auto);

// geometry.rs:L1962:C0899
// /// assert_eq!(auto_edges.bottom, Length::Auto);

// geometry.rs:L1963:C0900
// /// assert_eq!(auto_edges.left, Length::Auto);

// geometry.rs:L1964:C0901
// /// ```

// geometry.rs:L1974:C0902
// /// Sets the edges of the `Edges` struct to zero, which means no size or thickness.

// geometry.rs:L1975:C0903
// ///

// geometry.rs:L1976:C0904
// /// This is typically used when you want to specify that a box (like a padding or margin area)

// geometry.rs:L1977:C0905
// /// should have no edges, effectively making it non-existent or invisible in layout calculations.

// geometry.rs:L1978:C0906
// ///

// geometry.rs:L1979:C0907
// /// # Returns

// geometry.rs:L1980:C0908
// ///

// geometry.rs:L1981:C0909
// /// Returns an `Edges<Length>` with all edges set to zero length.

// geometry.rs:L1982:C0910
// ///

// geometry.rs:L1983:C0911
// /// # Examples

// geometry.rs:L1984:C0912
// ///

// geometry.rs:L1985:C0913
// /// ```

// geometry.rs:L1986:C0914
// /// # use gpui::{DefiniteLength, Edges, Length, Pixels};

// geometry.rs:L1987:C0915
// /// let no_edges = Edges::<Length>::zero();

// geometry.rs:L1988:C0916
// /// assert_eq!(no_edges.top, Length::Definite(DefiniteLength::from(Pixels::ZERO)));

// geometry.rs:L1989:C0917
// /// assert_eq!(no_edges.right, Length::Definite(DefiniteLength::from(Pixels::ZERO)));

// geometry.rs:L1990:C0918
// /// assert_eq!(no_edges.bottom, Length::Definite(DefiniteLength::from(Pixels::ZERO)));

// geometry.rs:L1991:C0919
// /// assert_eq!(no_edges.left, Length::Definite(DefiniteLength::from(Pixels::ZERO)));

// geometry.rs:L1992:C0920
// /// ```

// geometry.rs:L2004:C0921
// /// Sets the edges of the `Edges` struct to zero, which means no size or thickness.

// geometry.rs:L2005:C0922
// ///

// geometry.rs:L2006:C0923
// /// This is typically used when you want to specify that a box (like a padding or margin area)

// geometry.rs:L2007:C0924
// /// should have no edges, effectively making it non-existent or invisible in layout calculations.

// geometry.rs:L2008:C0925
// ///

// geometry.rs:L2009:C0926
// /// # Returns

// geometry.rs:L2010:C0927
// ///

// geometry.rs:L2011:C0928
// /// Returns an `Edges<DefiniteLength>` with all edges set to zero length.

// geometry.rs:L2012:C0929
// ///

// geometry.rs:L2013:C0930
// /// # Examples

// geometry.rs:L2014:C0931
// ///

// geometry.rs:L2015:C0932
// /// ```

// geometry.rs:L2016:C0933
// /// # use gpui::{px, DefiniteLength, Edges};

// geometry.rs:L2017:C0934
// /// let no_edges = Edges::<DefiniteLength>::zero();

// geometry.rs:L2018:C0935
// /// assert_eq!(no_edges.top, DefiniteLength::from(px(0.)));

// geometry.rs:L2019:C0936
// /// assert_eq!(no_edges.right, DefiniteLength::from(px(0.)));

// geometry.rs:L2020:C0937
// /// assert_eq!(no_edges.bottom, DefiniteLength::from(px(0.)));

// geometry.rs:L2021:C0938
// /// assert_eq!(no_edges.left, DefiniteLength::from(px(0.)));

// geometry.rs:L2022:C0939
// /// ```

// geometry.rs:L2032:C0940
// /// Converts the `DefiniteLength` to `Pixels` based on the parent size and the REM size.

// geometry.rs:L2033:C0941
// ///

// geometry.rs:L2034:C0942
// /// This method allows for a `DefiniteLength` value to be converted into pixels, taking into account

// geometry.rs:L2035:C0943
// /// the size of the parent element (for percentage-based lengths) and the size of a rem unit (for rem-based lengths).

// geometry.rs:L2036:C0944
// ///

// geometry.rs:L2037:C0945
// /// # Arguments

// geometry.rs:L2038:C0946
// ///

// geometry.rs:L2039:C0947
// /// * `parent_size` - `Size<AbsoluteLength>` representing the size of the parent element.

// geometry.rs:L2040:C0948
// /// * `rem_size` - `Pixels` representing the size of one REM unit.

// geometry.rs:L2041:C0949
// ///

// geometry.rs:L2042:C0950
// /// # Returns

// geometry.rs:L2043:C0951
// ///

// geometry.rs:L2044:C0952
// /// Returns an `Edges<Pixels>` representing the edges with lengths converted to pixels.

// geometry.rs:L2045:C0953
// ///

// geometry.rs:L2046:C0954
// /// # Examples

// geometry.rs:L2047:C0955
// ///

// geometry.rs:L2048:C0956
// /// ```

// geometry.rs:L2049:C0957
// /// # use gpui::{Edges, DefiniteLength, px, AbsoluteLength, rems, Size};

// geometry.rs:L2050:C0958
// /// let edges = Edges {

// geometry.rs:L2051:C0959
// ///     top: DefiniteLength::Absolute(AbsoluteLength::Pixels(px(10.0))),

// geometry.rs:L2052:C0960
// ///     right: DefiniteLength::Fraction(0.5),

// geometry.rs:L2053:C0961
// ///     bottom: DefiniteLength::Absolute(AbsoluteLength::Rems(rems(2.0))),

// geometry.rs:L2054:C0962
// ///     left: DefiniteLength::Fraction(0.25),

// geometry.rs:L2055:C0963
// /// };

// geometry.rs:L2056:C0964
// /// let parent_size = Size {

// geometry.rs:L2057:C0965
// ///     width: AbsoluteLength::Pixels(px(200.0)),

// geometry.rs:L2058:C0966
// ///     height: AbsoluteLength::Pixels(px(100.0)),

// geometry.rs:L2059:C0967
// /// };

// geometry.rs:L2060:C0968
// /// let rem_size = px(16.0);

// geometry.rs:L2061:C0969
// /// let edges_in_pixels = edges.to_pixels(parent_size, rem_size);

// geometry.rs:L2062:C0970
// ///

// geometry.rs:L2063:C0971
// /// assert_eq!(edges_in_pixels.top, px(10.0)); // Absolute length in pixels

// geometry.rs:L2064:C0972
// /// assert_eq!(edges_in_pixels.right, px(100.0)); // 50% of parent width

// geometry.rs:L2065:C0973
// /// assert_eq!(edges_in_pixels.bottom, px(32.0)); // 2 rems

// geometry.rs:L2066:C0974
// /// assert_eq!(edges_in_pixels.left, px(50.0)); // 25% of parent width

// geometry.rs:L2067:C0975
// /// ```

// geometry.rs:L2079:C0976
// /// Sets the edges of the `Edges` struct to zero, which means no size or thickness.

// geometry.rs:L2080:C0977
// ///

// geometry.rs:L2081:C0978
// /// This is typically used when you want to specify that a box (like a padding or margin area)

// geometry.rs:L2082:C0979
// /// should have no edges, effectively making it non-existent or invisible in layout calculations.

// geometry.rs:L2083:C0980
// ///

// geometry.rs:L2084:C0981
// /// # Returns

// geometry.rs:L2085:C0982
// ///

// geometry.rs:L2086:C0983
// /// Returns an `Edges<AbsoluteLength>` with all edges set to zero length.

// geometry.rs:L2087:C0984
// ///

// geometry.rs:L2088:C0985
// /// # Examples

// geometry.rs:L2089:C0986
// ///

// geometry.rs:L2090:C0987
// /// ```

// geometry.rs:L2091:C0988
// /// # use gpui::{AbsoluteLength, Edges, Pixels};

// geometry.rs:L2092:C0989
// /// let no_edges = Edges::<AbsoluteLength>::zero();

// geometry.rs:L2093:C0990
// /// assert_eq!(no_edges.top, AbsoluteLength::Pixels(Pixels::ZERO));

// geometry.rs:L2094:C0991
// /// assert_eq!(no_edges.right, AbsoluteLength::Pixels(Pixels::ZERO));

// geometry.rs:L2095:C0992
// /// assert_eq!(no_edges.bottom, AbsoluteLength::Pixels(Pixels::ZERO));

// geometry.rs:L2096:C0993
// /// assert_eq!(no_edges.left, AbsoluteLength::Pixels(Pixels::ZERO));

// geometry.rs:L2097:C0994
// /// ```

// geometry.rs:L2107:C0995
// /// Converts the `AbsoluteLength` to `Pixels` based on the `rem_size`.

// geometry.rs:L2108:C0996
// ///

// geometry.rs:L2109:C0997
// /// If the `AbsoluteLength` is already in pixels, it simply returns the corresponding `Pixels` value.

// geometry.rs:L2110:C0998
// /// If the `AbsoluteLength` is in rems, it multiplies the number of rems by the `rem_size` to convert it to pixels.

// geometry.rs:L2111:C0999
// ///

// geometry.rs:L2112:C1000
// /// # Arguments

// geometry.rs:L2113:C1001
// ///

// geometry.rs:L2114:C1002
// /// * `rem_size` - The size of one rem unit in pixels.

// geometry.rs:L2115:C1003
// ///

// geometry.rs:L2116:C1004
// /// # Returns

// geometry.rs:L2117:C1005
// ///

// geometry.rs:L2118:C1006
// /// Returns an `Edges<Pixels>` representing the edges with lengths converted to pixels.

// geometry.rs:L2119:C1007
// ///

// geometry.rs:L2120:C1008
// /// # Examples

// geometry.rs:L2121:C1009
// ///

// geometry.rs:L2122:C1010
// /// ```

// geometry.rs:L2123:C1011
// /// # use gpui::{Edges, AbsoluteLength, Pixels, px, rems};

// geometry.rs:L2124:C1012
// /// let edges = Edges {

// geometry.rs:L2125:C1013
// ///     top: AbsoluteLength::Pixels(px(10.0)),

// geometry.rs:L2126:C1014
// ///     right: AbsoluteLength::Rems(rems(1.0)),

// geometry.rs:L2127:C1015
// ///     bottom: AbsoluteLength::Pixels(px(20.0)),

// geometry.rs:L2128:C1016
// ///     left: AbsoluteLength::Rems(rems(2.0)),

// geometry.rs:L2129:C1017
// /// };

// geometry.rs:L2130:C1018
// /// let rem_size = px(16.0);

// geometry.rs:L2131:C1019
// /// let edges_in_pixels = edges.to_pixels(rem_size);

// geometry.rs:L2132:C1020
// ///

// geometry.rs:L2133:C1021
// /// assert_eq!(edges_in_pixels.top, px(10.0)); // Already in pixels

// geometry.rs:L2134:C1022
// /// assert_eq!(edges_in_pixels.right, px(16.0)); // 1 rem converted to pixels

// geometry.rs:L2135:C1023
// /// assert_eq!(edges_in_pixels.bottom, px(20.0)); // Already in pixels

// geometry.rs:L2136:C1024
// /// assert_eq!(edges_in_pixels.left, px(32.0)); // 2 rems converted to pixels

// geometry.rs:L2137:C1025
// /// ```

// geometry.rs:L2149:C1026
// /// Scales the `Edges<Pixels>` by a given factor, returning `Edges<ScaledPixels>`.

// geometry.rs:L2150:C1027
// ///

// geometry.rs:L2151:C1028
// /// This method is typically used for adjusting the edge sizes for different display densities or scaling factors.

// geometry.rs:L2152:C1029
// ///

// geometry.rs:L2153:C1030
// /// # Arguments

// geometry.rs:L2154:C1031
// ///

// geometry.rs:L2155:C1032
// /// * `factor` - The scaling factor to apply to each edge.

// geometry.rs:L2156:C1033
// ///

// geometry.rs:L2157:C1034
// /// # Returns

// geometry.rs:L2158:C1035
// ///

// geometry.rs:L2159:C1036
// /// Returns a new `Edges<ScaledPixels>` where each edge is the result of scaling the original edge by the given factor.

// geometry.rs:L2160:C1037
// ///

// geometry.rs:L2161:C1038
// /// # Examples

// geometry.rs:L2162:C1039
// ///

// geometry.rs:L2163:C1040
// /// ```

// geometry.rs:L2164:C1041
// /// # use gpui::{Edges, Pixels, ScaledPixels};

// geometry.rs:L2165:C1042
// /// let edges = Edges {

// geometry.rs:L2166:C1043
// ///     top: Pixels::from(10.0),

// geometry.rs:L2167:C1044
// ///     right: Pixels::from(20.0),

// geometry.rs:L2168:C1045
// ///     bottom: Pixels::from(30.0),

// geometry.rs:L2169:C1046
// ///     left: Pixels::from(40.0),

// geometry.rs:L2170:C1047
// /// };

// geometry.rs:L2171:C1048
// /// let scaled_edges = edges.scale(2.0);

// geometry.rs:L2172:C1049
// /// assert_eq!(scaled_edges.top, ScaledPixels::from(20.0));

// geometry.rs:L2173:C1050
// /// assert_eq!(scaled_edges.right, ScaledPixels::from(40.0));

// geometry.rs:L2174:C1051
// /// assert_eq!(scaled_edges.bottom, ScaledPixels::from(60.0));

// geometry.rs:L2175:C1052
// /// assert_eq!(scaled_edges.left, ScaledPixels::from(80.0));

// geometry.rs:L2176:C1053
// /// ```

// geometry.rs:L2186:C1054
// /// Returns the maximum value of any edge.

// geometry.rs:L2187:C1055
// ///

// geometry.rs:L2188:C1056
// /// # Returns

// geometry.rs:L2189:C1057
// ///

// geometry.rs:L2190:C1058
// /// The maximum `Pixels` value among all four edges.

// geometry.rs:L2245:C1059
// /// Identifies a reference point on a 2D box, used to anchor positioned elements.

// geometry.rs:L2248:C1060
// /// The top left corner

// geometry.rs:L2250:C1061
// /// The top right corner

// geometry.rs:L2252:C1062
// /// The bottom left corner

// geometry.rs:L2254:C1063
// /// The bottom right corner

// geometry.rs:L2256:C1064
// /// The top center position

// geometry.rs:L2258:C1065
// /// The bottom center position

// geometry.rs:L2260:C1066
// /// The left center position

// geometry.rs:L2262:C1067
// /// The right center position

// geometry.rs:L2267:C1068
// /// Returns the directly opposite corner.

// geometry.rs:L2268:C1069
// ///

// geometry.rs:L2269:C1070
// /// # Examples

// geometry.rs:L2270:C1071
// ///

// geometry.rs:L2271:C1072
// /// ```

// geometry.rs:L2272:C1073
// /// # use gpui::Anchor;

// geometry.rs:L2273:C1074
// /// assert_eq!(Anchor::TopLeft.opposite(), Anchor::BottomRight);

// geometry.rs:L2274:C1075
// /// ```

// geometry.rs:L2289:C1076
// /// Returns the corner across from this corner, moving along the specified axis.

// geometry.rs:L2290:C1077
// ///

// geometry.rs:L2291:C1078
// /// # Examples

// geometry.rs:L2292:C1079
// ///

// geometry.rs:L2293:C1080
// /// ```

// geometry.rs:L2294:C1081
// /// # use gpui::{Axis, Anchor};

// geometry.rs:L2295:C1082
// /// let result = Anchor::TopLeft.other_side_along(Axis::Horizontal);

// geometry.rs:L2296:C1083
// /// assert_eq!(result, Anchor::TopRight);

// geometry.rs:L2297:C1084
// /// ```

// geometry.rs:L2324:C1085
// /// Returns whether the anchor is center-positioned.

// geometry.rs:L2333:C1086
// /// Returns whether the anchor is bottom-positioned.

// geometry.rs:L2343:C1087
// /// Represents the corners of a box in a 2D space, such as border radius.

// geometry.rs:L2344:C1088
// ///

// geometry.rs:L2345:C1089
// /// Each field represents the size of the corner on one side of the box: `top_left`, `top_right`, `bottom_right`, and `bottom_left`.

// geometry.rs:L2350:C1090
// /// The value associated with the top left corner.

// geometry.rs:L2352:C1091
// /// The value associated with the top right corner.

// geometry.rs:L2354:C1092
// /// The value associated with the bottom right corner.

// geometry.rs:L2356:C1093
// /// The value associated with the bottom left corner.

// geometry.rs:L2364:C1094
// /// Constructs `Corners` where all sides are set to the same specified value.

// geometry.rs:L2365:C1095
// ///

// geometry.rs:L2366:C1096
// /// This function creates a `Corners` instance with the `top_left`, `top_right`, `bottom_right`, and `bottom_left` fields all initialized

// geometry.rs:L2367:C1097
// /// to the same value provided as an argument. This is useful when you want to have uniform corners around a box,

// geometry.rs:L2368:C1098
// /// such as a uniform border radius on a rectangle.

// geometry.rs:L2369:C1099
// ///

// geometry.rs:L2370:C1100
// /// # Arguments

// geometry.rs:L2371:C1101
// ///

// geometry.rs:L2372:C1102
// /// * `value` - The value to set for all four corners.

// geometry.rs:L2373:C1103
// ///

// geometry.rs:L2374:C1104
// /// # Returns

// geometry.rs:L2375:C1105
// ///

// geometry.rs:L2376:C1106
// /// An `Corners` instance with all corners set to the given value.

// geometry.rs:L2377:C1107
// ///

// geometry.rs:L2378:C1108
// /// # Examples

// geometry.rs:L2379:C1109
// ///

// geometry.rs:L2380:C1110
// /// ```

// geometry.rs:L2381:C1111
// /// # use gpui::Corners;

// geometry.rs:L2382:C1112
// /// let uniform_corners = Corners::all(5.0);

// geometry.rs:L2383:C1113
// /// assert_eq!(uniform_corners.top_left, 5.0);

// geometry.rs:L2384:C1114
// /// assert_eq!(uniform_corners.top_right, 5.0);

// geometry.rs:L2385:C1115
// /// assert_eq!(uniform_corners.bottom_right, 5.0);

// geometry.rs:L2386:C1116
// /// assert_eq!(uniform_corners.bottom_left, 5.0);

// geometry.rs:L2387:C1117
// /// ```

// geometry.rs:L2397:C1118
// /// Returns the requested corner value, supporting all eight corner positions.

// geometry.rs:L2398:C1119
// ///

// geometry.rs:L2399:C1120
// /// For the four basic corners (TopLeft, TopRight, BottomLeft, BottomRight),

// geometry.rs:L2400:C1121
// /// this returns the corresponding field value directly.

// geometry.rs:L2401:C1122
// ///

// geometry.rs:L2402:C1123
// /// For the center positions (TopCenter, BottomCenter, LeftCenter, RightCenter),

// geometry.rs:L2403:C1124
// /// this calculates the average of the two adjacent corners.

// geometry.rs:L2404:C1125
// ///

// geometry.rs:L2405:C1126
// /// # Returns

// geometry.rs:L2406:C1127
// ///

// geometry.rs:L2407:C1128
// /// A value of type `T` representing the corner requested by the parameter.

// geometry.rs:L2408:C1129
// ///

// geometry.rs:L2409:C1130
// /// # Examples

// geometry.rs:L2410:C1131
// ///

// geometry.rs:L2411:C1132
// /// Basic corner positions:

// geometry.rs:L2412:C1133
// ///

// geometry.rs:L2413:C1134
// /// ```

// geometry.rs:L2414:C1135
// /// # use gpui::{Anchor, Corners};

// geometry.rs:L2415:C1136
// /// let corners = Corners {

// geometry.rs:L2416:C1137
// ///     top_left: 10,

// geometry.rs:L2417:C1138
// ///     top_right: 20,

// geometry.rs:L2418:C1139
// ///     bottom_left: 30,

// geometry.rs:L2419:C1140
// ///     bottom_right: 40

// geometry.rs:L2420:C1141
// /// };

// geometry.rs:L2421:C1142
// /// assert_eq!(corners.corner(Anchor::TopLeft), 10);

// geometry.rs:L2422:C1143
// /// assert_eq!(corners.corner(Anchor::BottomRight), 40);

// geometry.rs:L2423:C1144
// /// ```

// geometry.rs:L2424:C1145
// ///

// geometry.rs:L2425:C1146
// /// Center positions (calculated as average of adjacent corners):

// geometry.rs:L2426:C1147
// ///

// geometry.rs:L2427:C1148
// /// ```

// geometry.rs:L2428:C1149
// /// # use gpui::{Anchor, Corners};

// geometry.rs:L2429:C1150
// /// let corners = Corners {

// geometry.rs:L2430:C1151
// ///     top_left: 10,

// geometry.rs:L2431:C1152
// ///     top_right: 20,

// geometry.rs:L2432:C1153
// ///     bottom_left: 30,

// geometry.rs:L2433:C1154
// ///     bottom_right: 40

// geometry.rs:L2434:C1155
// /// };

// geometry.rs:L2435:C1156
// /// assert_eq!(corners.corner(Anchor::TopCenter), 15);

// geometry.rs:L2436:C1157
// /// assert_eq!(corners.corner(Anchor::BottomCenter), 35);

// geometry.rs:L2437:C1158
// /// assert_eq!(corners.corner(Anchor::LeftCenter), 20);

// geometry.rs:L2438:C1159
// /// assert_eq!(corners.corner(Anchor::RightCenter), 30);

// geometry.rs:L2439:C1160
// /// ```

// geometry.rs:L2456:C1161
// /// Converts the `AbsoluteLength` to `Pixels` based on the provided rem size.

// geometry.rs:L2457:C1162
// ///

// geometry.rs:L2458:C1163
// /// # Arguments

// geometry.rs:L2459:C1164
// ///

// geometry.rs:L2460:C1165
// /// * `rem_size` - The size of one REM unit in pixels, used for conversion if the `AbsoluteLength` is in REMs.

// geometry.rs:L2461:C1166
// ///

// geometry.rs:L2462:C1167
// /// # Returns

// geometry.rs:L2463:C1168
// ///

// geometry.rs:L2464:C1169
// /// Returns a `Corners<Pixels>` instance with each corner's length converted to pixels.

// geometry.rs:L2465:C1170
// ///

// geometry.rs:L2466:C1171
// /// # Examples

// geometry.rs:L2467:C1172
// ///

// geometry.rs:L2468:C1173
// /// ```

// geometry.rs:L2469:C1174
// /// # use gpui::{Corners, AbsoluteLength, Pixels, Rems, Size};

// geometry.rs:L2470:C1175
// /// let corners = Corners {

// geometry.rs:L2471:C1176
// ///     top_left: AbsoluteLength::Pixels(Pixels::from(15.0)),

// geometry.rs:L2472:C1177
// ///     top_right: AbsoluteLength::Rems(Rems(1.0)),

// geometry.rs:L2473:C1178
// ///     bottom_right: AbsoluteLength::Pixels(Pixels::from(30.0)),

// geometry.rs:L2474:C1179
// ///     bottom_left: AbsoluteLength::Rems(Rems(2.0)),

// geometry.rs:L2475:C1180
// /// };

// geometry.rs:L2476:C1181
// /// let rem_size = Pixels::from(16.0);

// geometry.rs:L2477:C1182
// /// let corners_in_pixels = corners.to_pixels(rem_size);

// geometry.rs:L2478:C1183
// ///

// geometry.rs:L2479:C1184
// /// assert_eq!(corners_in_pixels.top_left, Pixels::from(15.0));

// geometry.rs:L2480:C1185
// /// assert_eq!(corners_in_pixels.top_right, Pixels::from(16.0)); // 1 rem converted to pixels

// geometry.rs:L2481:C1186
// /// assert_eq!(corners_in_pixels.bottom_right, Pixels::from(30.0));

// geometry.rs:L2482:C1187
// /// assert_eq!(corners_in_pixels.bottom_left, Pixels::from(32.0)); // 2 rems converted to pixels

// geometry.rs:L2483:C1188
// /// ```

// geometry.rs:L2495:C1189
// /// Scales the `Corners<Pixels>` by a given factor, returning `Corners<ScaledPixels>`.

// geometry.rs:L2496:C1190
// ///

// geometry.rs:L2497:C1191
// /// This method is typically used for adjusting the corner sizes for different display densities or scaling factors.

// geometry.rs:L2498:C1192
// ///

// geometry.rs:L2499:C1193
// /// # Arguments

// geometry.rs:L2500:C1194
// ///

// geometry.rs:L2501:C1195
// /// * `factor` - The scaling factor to apply to each corner.

// geometry.rs:L2502:C1196
// ///

// geometry.rs:L2503:C1197
// /// # Returns

// geometry.rs:L2504:C1198
// ///

// geometry.rs:L2505:C1199
// /// Returns a new `Corners<ScaledPixels>` where each corner is the result of scaling the original corner by the given factor.

// geometry.rs:L2506:C1200
// ///

// geometry.rs:L2507:C1201
// /// # Examples

// geometry.rs:L2508:C1202
// ///

// geometry.rs:L2509:C1203
// /// ```

// geometry.rs:L2510:C1204
// /// # use gpui::{Corners, Pixels, ScaledPixels};

// geometry.rs:L2511:C1205
// /// let corners = Corners {

// geometry.rs:L2512:C1206
// ///     top_left: Pixels::from(10.0),

// geometry.rs:L2513:C1207
// ///     top_right: Pixels::from(20.0),

// geometry.rs:L2514:C1208
// ///     bottom_right: Pixels::from(30.0),

// geometry.rs:L2515:C1209
// ///     bottom_left: Pixels::from(40.0),

// geometry.rs:L2516:C1210
// /// };

// geometry.rs:L2517:C1211
// /// let scaled_corners = corners.scale(2.0);

// geometry.rs:L2518:C1212
// /// assert_eq!(scaled_corners.top_left, ScaledPixels::from(20.0));

// geometry.rs:L2519:C1213
// /// assert_eq!(scaled_corners.top_right, ScaledPixels::from(40.0));

// geometry.rs:L2520:C1214
// /// assert_eq!(scaled_corners.bottom_right, ScaledPixels::from(60.0));

// geometry.rs:L2521:C1215
// /// assert_eq!(scaled_corners.bottom_left, ScaledPixels::from(80.0));

// geometry.rs:L2522:C1216
// /// ```

// geometry.rs:L2533:C1217
// /// Returns the maximum value of any corner.

// geometry.rs:L2534:C1218
// ///

// geometry.rs:L2535:C1219
// /// # Returns

// geometry.rs:L2536:C1220
// ///

// geometry.rs:L2537:C1221
// /// The maximum `Pixels` value among all four corners.

// geometry.rs:L2548:C1222
// /// Clamps corner radii to be less than or equal to half the shortest side of a quad.

// geometry.rs:L2549:C1223
// ///

// geometry.rs:L2550:C1224
// /// # Arguments

// geometry.rs:L2551:C1225
// ///

// geometry.rs:L2552:C1226
// /// * `size` - The size of the quad which limits the size of the corner radii.

// geometry.rs:L2553:C1227
// ///

// geometry.rs:L2554:C1228
// /// # Returns

// geometry.rs:L2555:C1229
// ///

// geometry.rs:L2556:C1230
// /// Anchor radii values clamped to fit.

// geometry.rs:L2570:C1231
// /// Applies a function to each field of the `Corners`, producing a new `Corners<U>`.

// geometry.rs:L2571:C1232
// ///

// geometry.rs:L2572:C1233
// /// This method allows for converting a `Corners<T>` to a `Corners<U>` by specifying a closure

// geometry.rs:L2573:C1234
// /// that defines how to convert between the two types. The closure is applied to each field

// geometry.rs:L2574:C1235
// /// (`top_left`, `top_right`, `bottom_right`, `bottom_left`), resulting in new corners of the desired type.

// geometry.rs:L2575:C1236
// ///

// geometry.rs:L2576:C1237
// /// # Arguments

// geometry.rs:L2577:C1238
// ///

// geometry.rs:L2578:C1239
// /// * `f` - A closure that takes a reference to a value of type `T` and returns a value of type `U`.

// geometry.rs:L2579:C1240
// ///

// geometry.rs:L2580:C1241
// /// # Returns

// geometry.rs:L2581:C1242
// ///

// geometry.rs:L2582:C1243
// /// Returns a new `Corners<U>` with each field mapped by the provided function.

// geometry.rs:L2583:C1244
// ///

// geometry.rs:L2584:C1245
// /// # Examples

// geometry.rs:L2585:C1246
// ///

// geometry.rs:L2586:C1247
// /// ```

// geometry.rs:L2587:C1248
// /// # use gpui::{Corners, Pixels, Rems};

// geometry.rs:L2588:C1249
// /// let corners = Corners {

// geometry.rs:L2589:C1250
// ///     top_left: Pixels::from(10.0),

// geometry.rs:L2590:C1251
// ///     top_right: Pixels::from(20.0),

// geometry.rs:L2591:C1252
// ///     bottom_right: Pixels::from(30.0),

// geometry.rs:L2592:C1253
// ///     bottom_left: Pixels::from(40.0),

// geometry.rs:L2593:C1254
// /// };

// geometry.rs:L2594:C1255
// /// let corners_in_rems = corners.map(|&px| Rems(f32::from(px) / 16.0));

// geometry.rs:L2595:C1256
// /// assert_eq!(corners_in_rems, Corners {

// geometry.rs:L2596:C1257
// ///     top_left: Rems(0.625),

// geometry.rs:L2597:C1258
// ///     top_right: Rems(1.25),

// geometry.rs:L2598:C1259
// ///     bottom_right: Rems(1.875),

// geometry.rs:L2599:C1260
// ///     bottom_left: Rems(2.5),

// geometry.rs:L2600:C1261
// /// });

// geometry.rs:L2601:C1262
// /// ```

// geometry.rs:L2669:C1263
// /// Represents an angle in Radians

// geometry.rs:L2689:C1264
// /// Create a `Radian` from a raw value

// geometry.rs:L2694:C1265
// /// A type representing a percentage value.

// geometry.rs:L2714:C1266
// /// Generate a `Radian` from a percentage of a full circle.

// geometry.rs:L2729:C1267
// /// Represents a length in pixels, the base unit of measurement in the UI framework.

// geometry.rs:L2730:C1268
// ///

// geometry.rs:L2731:C1269
// /// `Pixels` is a value type that represents an absolute length in pixels, which is used

// geometry.rs:L2732:C1270
// /// for specifying sizes, positions, and distances in the UI. It is the fundamental unit

// geometry.rs:L2733:C1271
// /// of measurement for all visual elements and layout calculations.

// geometry.rs:L2734:C1272
// ///

// geometry.rs:L2735:C1273
// /// The inner value is an `f32`, allowing for sub-pixel precision which can be useful for

// geometry.rs:L2736:C1274
// /// anti-aliasing and animations. However, when applied to actual pixel grids, the value

// geometry.rs:L2737:C1275
// /// is typically rounded to the nearest integer.

// geometry.rs:L2738:C1276
// ///

// geometry.rs:L2739:C1277
// /// # Examples

// geometry.rs:L2740:C1278
// ///

// geometry.rs:L2741:C1279
// /// ```

// geometry.rs:L2742:C1280
// /// use gpui::{Pixels, ScaledPixels};

// geometry.rs:L2743:C1281
// ///

// geometry.rs:L2744:C1282
// /// // Define a length of 10 pixels

// geometry.rs:L2745:C1283
// /// let length = Pixels::from(10.0);

// geometry.rs:L2746:C1284
// ///

// geometry.rs:L2747:C1285
// /// // Define a length and scale it by a factor of 2

// geometry.rs:L2748:C1286
// /// let scaled_length = length.scale(2.0);

// geometry.rs:L2749:C1287
// /// assert_eq!(scaled_length, ScaledPixels::from(20.0));

// geometry.rs:L2750:C1288
// /// ```

// geometry.rs:L2873:C1289
// /// Represents zero pixels.

// geometry.rs:L2875:C1290
// /// The maximum value that can be represented by `Pixels`.

// geometry.rs:L2877:C1291
// /// The minimum value that can be represented by `Pixels`.

// geometry.rs:L2880:C1292
// /// Returns the raw `f32` value of this `Pixels`.

// geometry.rs:L2885:C1293
// /// Converts to `i32`, truncating toward zero.

// geometry.rs:L2886:C1294
// /// Out-of-range values saturate, and NaN becomes zero.

// geometry.rs:L2891:C1295
// /// Floors the `Pixels` value to the nearest whole number.

// geometry.rs:L2892:C1296
// ///

// geometry.rs:L2893:C1297
// /// # Returns

// geometry.rs:L2894:C1298
// ///

// geometry.rs:L2895:C1299
// /// Returns a new `Pixels` instance with the floored value.

// geometry.rs:L2900:C1300
// /// Rounds the `Pixels` value to the nearest whole number.

// geometry.rs:L2901:C1301
// ///

// geometry.rs:L2902:C1302
// /// # Returns

// geometry.rs:L2903:C1303
// ///

// geometry.rs:L2904:C1304
// /// Returns a new `Pixels` instance with the rounded value.

// geometry.rs:L2909:C1305
// /// Returns the ceiling of the `Pixels` value to the nearest whole number.

// geometry.rs:L2910:C1306
// ///

// geometry.rs:L2911:C1307
// /// # Returns

// geometry.rs:L2912:C1308
// ///

// geometry.rs:L2913:C1309
// /// Returns a new `Pixels` instance with the ceiling value.

// geometry.rs:L2918:C1310
// /// Scales the `Pixels` value by a given factor, producing `ScaledPixels`.

// geometry.rs:L2919:C1311
// ///

// geometry.rs:L2920:C1312
// /// This method is used when adjusting pixel values for display scaling factors,

// geometry.rs:L2921:C1313
// /// such as high DPI (dots per inch) or Retina displays, where the pixel density is higher and

// geometry.rs:L2922:C1314
// /// thus requires scaling to maintain visual consistency and readability.

// geometry.rs:L2923:C1315
// ///

// geometry.rs:L2924:C1316
// /// The resulting `ScaledPixels` represent the scaled value which can be used for rendering

// geometry.rs:L2925:C1317
// /// calculations where display scaling is considered.

// geometry.rs:L2931:C1318
// /// Raises the `Pixels` value to a given power.

// geometry.rs:L2932:C1319
// ///

// geometry.rs:L2933:C1320
// /// # Arguments

// geometry.rs:L2934:C1321
// ///

// geometry.rs:L2935:C1322
// /// * `exponent` - The exponent to raise the `Pixels` value by.

// geometry.rs:L2936:C1323
// ///

// geometry.rs:L2937:C1324
// /// # Returns

// geometry.rs:L2938:C1325
// ///

// geometry.rs:L2939:C1326
// /// Returns a new `Pixels` instance with the value raised to the given exponent.

// geometry.rs:L2944:C1327
// /// Returns the absolute value of the `Pixels`.

// geometry.rs:L2945:C1328
// ///

// geometry.rs:L2946:C1329
// /// # Returns

// geometry.rs:L2947:C1330
// ///

// geometry.rs:L2948:C1331
// /// A new `Pixels` instance with the absolute value of the original `Pixels`.

// geometry.rs:L2953:C1332
// /// Returns the sign of the `Pixels` value.

// geometry.rs:L2954:C1333
// ///

// geometry.rs:L2955:C1334
// /// # Returns

// geometry.rs:L2956:C1335
// ///

// geometry.rs:L2957:C1336
// /// Returns:

// geometry.rs:L2958:C1337
// /// * `1.0` if the value is positive

// geometry.rs:L2959:C1338
// /// * `-1.0` if the value is negative

// geometry.rs:L2964:C1339
// /// Returns the f64 value of `Pixels`.

// geometry.rs:L2965:C1340
// ///

// geometry.rs:L2966:C1341
// /// # Returns

// geometry.rs:L2967:C1342
// ///

// geometry.rs:L2968:C1343
// /// A f64 value of the `Pixels`.

// geometry.rs:L3056:C1344
// /// Represents physical pixels on the display.

// geometry.rs:L3057:C1345
// ///

// geometry.rs:L3058:C1346
// /// `DevicePixels` is a unit of measurement that refers to the actual pixels on a device's screen.

// geometry.rs:L3059:C1347
// /// This type is used when precise pixel manipulation is required, such as rendering graphics or

// geometry.rs:L3060:C1348
// /// interfacing with hardware that operates on the pixel level. Unlike logical pixels that may be

// geometry.rs:L3061:C1349
// /// affected by the device's scale factor, `DevicePixels` always correspond to real pixels on the

// geometry.rs:L3062:C1350
// /// display.

// geometry.rs:L3084:C1351
// /// Converts the `DevicePixels` value to the number of bytes needed to represent it in memory.

// geometry.rs:L3085:C1352
// ///

// geometry.rs:L3086:C1353
// /// This function is useful when working with graphical data that needs to be stored in a buffer,

// geometry.rs:L3087:C1354
// /// such as images or framebuffers, where each pixel may be represented by a specific number of bytes.

// geometry.rs:L3088:C1355
// ///

// geometry.rs:L3089:C1356
// /// # Arguments

// geometry.rs:L3090:C1357
// ///

// geometry.rs:L3091:C1358
// /// * `bytes_per_pixel` - The number of bytes used to represent a single pixel.

// geometry.rs:L3092:C1359
// ///

// geometry.rs:L3093:C1360
// /// # Returns

// geometry.rs:L3094:C1361
// ///

// geometry.rs:L3095:C1362
// /// The number of bytes required to represent the `DevicePixels` value in memory.

// geometry.rs:L3096:C1363
// ///

// geometry.rs:L3097:C1364
// /// # Examples

// geometry.rs:L3098:C1365
// ///

// geometry.rs:L3099:C1366
// /// ```

// geometry.rs:L3100:C1367
// /// # use gpui::DevicePixels;

// geometry.rs:L3101:C1368
// /// let pixels = DevicePixels(10); // 10 device pixels

// geometry.rs:L3102:C1369
// /// let bytes_per_pixel = 4; // Assume each pixel is represented by 4 bytes (e.g., RGBA)

// geometry.rs:L3103:C1370
// /// let total_bytes = pixels.to_bytes(bytes_per_pixel);

// geometry.rs:L3104:C1371
// /// assert_eq!(total_bytes, 40); // 10 pixels * 4 bytes/pixel = 40 bytes

// geometry.rs:L3105:C1372
// /// ```

// geometry.rs:L3165:C1373
// /// Represents scaled pixels that take into account the device's scale factor.

// geometry.rs:L3166:C1374
// ///

// geometry.rs:L3167:C1375
// /// `ScaledPixels` are used to ensure that UI elements appear at the correct size on devices

// geometry.rs:L3168:C1376
// /// with different pixel densities. When a device has a higher scale factor (such as Retina displays),

// geometry.rs:L3169:C1377
// /// a single logical pixel may correspond to multiple physical pixels. By using `ScaledPixels`,

// geometry.rs:L3170:C1378
// /// dimensions and positions can be specified in a way that scales appropriately across different

// geometry.rs:L3171:C1379
// /// display resolutions.

// geometry.rs:L3177:C1380
// /// Returns the raw `f32` value of this `ScaledPixels`.

// geometry.rs:L3182:C1381
// /// Floors the `ScaledPixels` value to the nearest whole number.

// geometry.rs:L3183:C1382
// ///

// geometry.rs:L3184:C1383
// /// # Returns

// geometry.rs:L3185:C1384
// ///

// geometry.rs:L3186:C1385
// /// Returns a new `ScaledPixels` instance with the floored value.

// geometry.rs:L3191:C1386
// /// Rounds the `ScaledPixels` value to the nearest whole number.

// geometry.rs:L3192:C1387
// ///

// geometry.rs:L3193:C1388
// /// # Returns

// geometry.rs:L3194:C1389
// ///

// geometry.rs:L3195:C1390
// /// Returns a new `ScaledPixels` instance with the rounded value.

// geometry.rs:L3200:C1391
// /// Ceils the `ScaledPixels` value to the nearest whole number.

// geometry.rs:L3201:C1392
// ///

// geometry.rs:L3202:C1393
// /// # Returns

// geometry.rs:L3203:C1394
// ///

// geometry.rs:L3204:C1395
// /// Returns a new `ScaledPixels` instance with the ceiled value.

// geometry.rs:L3338:C1396
// /// Represents a length in rems, a unit based on the font-size of the window, which can be assigned with [`Window::set_rem_size`][set_rem_size].

// geometry.rs:L3339:C1397
// ///

// geometry.rs:L3340:C1398
// /// Rems are used for defining lengths that are scalable and consistent across different UI elements.

// geometry.rs:L3341:C1399
// /// The value of `1rem` is typically equal to the font-size of the root element (often the `<html>` element in browsers),

// geometry.rs:L3342:C1400
// /// making it a flexible unit that adapts to the user's text size preferences. In this framework, `rems` serve a similar

// geometry.rs:L3343:C1401
// /// purpose, allowing for scalable and accessible design that can adjust to different display settings or user preferences.

// geometry.rs:L3344:C1402
// ///

// geometry.rs:L3345:C1403
// /// For example, if the root element's font-size is `16px`, then `1rem` equals `16px`. A length of `2rems` would then be `32px`.

// geometry.rs:L3346:C1404
// ///

// geometry.rs:L3347:C1405
// /// [set_rem_size]: crate::Window::set_rem_size

// geometry.rs:L3352:C1406
// /// A length of zero.

// geometry.rs:L3354:C1407
// /// Convert this Rem value to pixels.

// geometry.rs:L3358:C1408
// /// Convert from pixels to Rem

// geometry.rs:L3402:C1409
// /// Represents an absolute length in pixels or rems.

// geometry.rs:L3403:C1410
// ///

// geometry.rs:L3404:C1411
// /// `AbsoluteLength` can be either a fixed number of pixels, which is an absolute measurement not

// geometry.rs:L3405:C1412
// /// affected by the current font size, or a number of rems, which is relative to the font size of

// geometry.rs:L3406:C1413
// /// the root element. It is used for specifying dimensions that are either independent of or

// geometry.rs:L3407:C1414
// /// related to the typographic scale.

// geometry.rs:L3410:C1415
// /// A length in pixels.

// geometry.rs:L3412:C1416
// /// A length in rems.

// geometry.rs:L3417:C1417
// /// Checks if the absolute length is zero.

// geometry.rs:L3439:C1418
// /// Converts an `AbsoluteLength` to `Pixels` based on a given `rem_size`.

// geometry.rs:L3440:C1419
// ///

// geometry.rs:L3441:C1420
// /// # Arguments

// geometry.rs:L3442:C1421
// ///

// geometry.rs:L3443:C1422
// /// * `rem_size` - The size of one rem in pixels.

// geometry.rs:L3444:C1423
// ///

// geometry.rs:L3445:C1424
// /// # Returns

// geometry.rs:L3446:C1425
// ///

// geometry.rs:L3447:C1426
// /// Returns the `AbsoluteLength` as `Pixels`.

// geometry.rs:L3448:C1427
// ///

// geometry.rs:L3449:C1428
// /// # Examples

// geometry.rs:L3450:C1429
// ///

// geometry.rs:L3451:C1430
// /// ```

// geometry.rs:L3452:C1431
// /// # use gpui::{AbsoluteLength, Pixels, Rems};

// geometry.rs:L3453:C1432
// /// let length_in_pixels = AbsoluteLength::Pixels(Pixels::from(42.0));

// geometry.rs:L3454:C1433
// /// let length_in_rems = AbsoluteLength::Rems(Rems(2.0));

// geometry.rs:L3455:C1434
// /// let rem_size = Pixels::from(16.0);

// geometry.rs:L3456:C1435
// ///

// geometry.rs:L3457:C1436
// /// assert_eq!(length_in_pixels.to_pixels(rem_size), Pixels::from(42.0));

// geometry.rs:L3458:C1437
// /// assert_eq!(length_in_rems.to_pixels(rem_size), Pixels::from(32.0));

// geometry.rs:L3459:C1438
// /// ```

// geometry.rs:L3467:C1439
// /// Converts an `AbsoluteLength` to `Rems` based on a given `rem_size`.

// geometry.rs:L3468:C1440
// ///

// geometry.rs:L3469:C1441
// /// # Arguments

// geometry.rs:L3470:C1442
// ///

// geometry.rs:L3471:C1443
// /// * `rem_size` - The size of one rem in pixels.

// geometry.rs:L3472:C1444
// ///

// geometry.rs:L3473:C1445
// /// # Returns

// geometry.rs:L3474:C1446
// ///

// geometry.rs:L3475:C1447
// /// Returns the `AbsoluteLength` as `Pixels`.

// geometry.rs:L3565:C1448
// /// A non-auto length that can be defined in pixels, rems, or percent of parent.

// geometry.rs:L3566:C1449
// ///

// geometry.rs:L3567:C1450
// /// This enum represents lengths that have a specific value, as opposed to lengths that are automatically

// geometry.rs:L3568:C1451
// /// determined by the context. It includes absolute lengths in pixels or rems, and relative lengths as a

// geometry.rs:L3569:C1452
// /// fraction of the parent's size.

// geometry.rs:L3572:C1453
// /// An absolute length specified in pixels or rems.

// geometry.rs:L3574:C1454
// /// A relative length specified as a fraction of the parent's size, between 0 and 1.

// geometry.rs:L3579:C1455
// /// Converts the `DefiniteLength` to `Pixels` based on a given `base_size` and `rem_size`.

// geometry.rs:L3580:C1456
// ///

// geometry.rs:L3581:C1457
// /// If the `DefiniteLength` is an absolute length, it will be directly converted to `Pixels`.

// geometry.rs:L3582:C1458
// /// If it is a fraction, the fraction will be multiplied by the `base_size` to get the length in pixels.

// geometry.rs:L3583:C1459
// ///

// geometry.rs:L3584:C1460
// /// # Arguments

// geometry.rs:L3585:C1461
// ///

// geometry.rs:L3586:C1462
// /// * `base_size` - The base size in `AbsoluteLength` to which the fraction will be applied.

// geometry.rs:L3587:C1463
// /// * `rem_size` - The size of one rem in pixels, used to convert rems to pixels.

// geometry.rs:L3588:C1464
// ///

// geometry.rs:L3589:C1465
// /// # Returns

// geometry.rs:L3590:C1466
// ///

// geometry.rs:L3591:C1467
// /// Returns the `DefiniteLength` as `Pixels`.

// geometry.rs:L3592:C1468
// ///

// geometry.rs:L3593:C1469
// /// # Examples

// geometry.rs:L3594:C1470
// ///

// geometry.rs:L3595:C1471
// /// ```

// geometry.rs:L3596:C1472
// /// # use gpui::{DefiniteLength, AbsoluteLength, Pixels, px, rems};

// geometry.rs:L3597:C1473
// /// let length_in_pixels = DefiniteLength::Absolute(AbsoluteLength::Pixels(px(42.0)));

// geometry.rs:L3598:C1474
// /// let length_in_rems = DefiniteLength::Absolute(AbsoluteLength::Rems(rems(2.0)));

// geometry.rs:L3599:C1475
// /// let length_as_fraction = DefiniteLength::Fraction(0.5);

// geometry.rs:L3600:C1476
// /// let base_size = AbsoluteLength::Pixels(px(100.0));

// geometry.rs:L3601:C1477
// /// let rem_size = px(16.0);

// geometry.rs:L3602:C1478
// ///

// geometry.rs:L3603:C1479
// /// assert_eq!(length_in_pixels.to_pixels(base_size, rem_size), Pixels::from(42.0));

// geometry.rs:L3604:C1480
// /// assert_eq!(length_in_rems.to_pixels(base_size, rem_size), Pixels::from(32.0));

// geometry.rs:L3605:C1481
// /// assert_eq!(length_as_fraction.to_pixels(base_size, rem_size), Pixels::from(50.0));

// geometry.rs:L3606:C1482
// /// ```

// geometry.rs:L3720:C1483
// /// A length that can be defined in pixels, rems, percent of parent, or auto.

// geometry.rs:L3723:C1484
// /// A definite length specified either in pixels, rems, or as a fraction of the parent's size.

// geometry.rs:L3725:C1485
// /// An automatic length that is determined by the context in which it is used.

// geometry.rs:L3804:C1486
// /// Constructs a `DefiniteLength` representing a relative fraction of a parent size.

// geometry.rs:L3805:C1487
// ///

// geometry.rs:L3806:C1488
// /// This function creates a `DefiniteLength` that is a specified fraction of a parent's dimension.

// geometry.rs:L3807:C1489
// /// The fraction should be a floating-point number between 0.0 and 1.0, where 1.0 represents 100% of the parent's size.

// geometry.rs:L3808:C1490
// ///

// geometry.rs:L3809:C1491
// /// # Arguments

// geometry.rs:L3810:C1492
// ///

// geometry.rs:L3811:C1493
// /// * `fraction` - The fraction of the parent's size, between 0.0 and 1.0.

// geometry.rs:L3812:C1494
// ///

// geometry.rs:L3813:C1495
// /// # Returns

// geometry.rs:L3814:C1496
// ///

// geometry.rs:L3815:C1497
// /// A `DefiniteLength` representing the relative length as a fraction of the parent's size.

// geometry.rs:L3820:C1498
// /// Returns the Golden Ratio, i.e. `~(1.0 + sqrt(5.0)) / 2.0`.

// geometry.rs:L3825:C1499
// /// Constructs a `Rems` value representing a length in rems.

// geometry.rs:L3826:C1500
// ///

// geometry.rs:L3827:C1501
// /// # Arguments

// geometry.rs:L3828:C1502
// ///

// geometry.rs:L3829:C1503
// /// * `rems` - The number of rems for the length.

// geometry.rs:L3830:C1504
// ///

// geometry.rs:L3831:C1505
// /// # Returns

// geometry.rs:L3832:C1506
// ///

// geometry.rs:L3833:C1507
// /// A `Rems` representing the specified number of rems.

// geometry.rs:L3838:C1508
// /// Constructs a `Pixels` value representing a length in pixels.

// geometry.rs:L3839:C1509
// ///

// geometry.rs:L3840:C1510
// /// # Arguments

// geometry.rs:L3841:C1511
// ///

// geometry.rs:L3842:C1512
// /// * `pixels` - The number of pixels for the length.

// geometry.rs:L3843:C1513
// ///

// geometry.rs:L3844:C1514
// /// # Returns

// geometry.rs:L3845:C1515
// ///

// geometry.rs:L3846:C1516
// /// A `Pixels` representing the specified number of pixels.

// geometry.rs:L3851:C1517
// /// Returns a `Length` representing an automatic length.

// geometry.rs:L3852:C1518
// ///

// geometry.rs:L3853:C1519
// /// The `auto` length is often used in layout calculations where the length should be determined

// geometry.rs:L3854:C1520
// /// by the layout context itself rather than being explicitly set. This is commonly used in CSS

// geometry.rs:L3855:C1521
// /// for properties like `width`, `height`, `margin`, `padding`, etc., where `auto` can be used

// geometry.rs:L3856:C1522
// /// to instruct the layout engine to calculate the size based on other factors like the size of the

// geometry.rs:L3857:C1523
// /// container or the intrinsic size of the content.

// geometry.rs:L3858:C1524
// ///

// geometry.rs:L3859:C1525
// /// # Returns

// geometry.rs:L3860:C1526
// ///

// geometry.rs:L3861:C1527
// /// A `Length` variant set to `Auto`.

// geometry.rs:L3902:C1528
// /// A location in a grid layout.

// geometry.rs:L3905:C1529
// /// The rows this item uses within the grid.

// geometry.rs:L3907:C1530
// /// The columns this item uses within the grid.

// geometry.rs:L3911:C1531
// /// The placement of an item within a grid layout's column or row.

// geometry.rs:L3914:C1532
// /// The grid line index to place this item.

// geometry.rs:L3916:C1533
// /// The number of grid lines to span.

// geometry.rs:L3918:C1534
// /// Automatically determine the placement, equivalent to Span(1)

// geometry.rs:L3933:C1535
// /// Provides a trait for types that can calculate half of their value.

// geometry.rs:L3934:C1536
// ///

// geometry.rs:L3935:C1537
// /// The `Half` trait is used for types that can be evenly divided, returning a new instance of the same type

// geometry.rs:L3936:C1538
// /// representing half of the original value. This is commonly used for types that represent measurements or sizes,

// geometry.rs:L3937:C1539
// /// such as lengths or pixels, where halving is a frequent operation during layout calculations or animations.

// geometry.rs:L3939:C1540
// /// Returns half of the current value.

// geometry.rs:L3940:C1541
// ///

// geometry.rs:L3941:C1542
// /// # Returns

// geometry.rs:L3942:C1543
// ///

// geometry.rs:L3943:C1544
// /// A new instance of the implementing type, representing half of the original value.

// geometry.rs:L3983:C1545
// /// A trait for checking if a value is zero.

// geometry.rs:L3984:C1546
// ///

// geometry.rs:L3985:C1547
// /// This trait provides a method to determine if a value is considered to be zero.

// geometry.rs:L3986:C1548
// /// It is implemented for various numeric and length-related types where the concept

// geometry.rs:L3987:C1549
// /// of zero is applicable. This can be useful for comparisons, optimizations, or

// geometry.rs:L3988:C1550
// /// determining if an operation has a neutral effect.

// geometry.rs:L3990:C1551
// /// Determines if the value is zero.

// geometry.rs:L3991:C1552
// ///

// geometry.rs:L3992:C1553
// /// # Returns

// geometry.rs:L3993:C1554
// ///

// geometry.rs:L3994:C1555
// /// Returns `true` if the value is zero, `false` otherwise.
