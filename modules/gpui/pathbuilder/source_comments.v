module pathbuilder

// Original source comments are retained verbatim below, alongside the V port.

/// Style of the PathBuilder

/// Stroke style

/// Fill style

/// How to stroke a path.

/// Width of the stroke.

/// Shape of the ends of open subpaths and dashes.

/// Shape of corners.

/// How long a miter join may get, as a multiple of the line width,

/// before it is beveled instead.

/// How to fill a path.

/// How overlapping contours combine into the filled region.

/// A [`Path`] builder.

/// PathStyle of the PathBuilder

/// Creates a new [`PathBuilder`] to build a Stroke path.

/// Creates a new [`PathBuilder`] to build a Fill path.

/// Sets the style of the [`PathBuilder`].

/// Sets the dash array of the [`PathBuilder`]. Fills ignore it.

///

/// [MDN](https://developer.mozilla.org/en-US/docs/Web/SVG/Reference/Attribute/stroke-dasharray)

// If an odd number of values is provided, then the list of values is repeated to yield an even number of values.

// Thus, 5,3,2 is equivalent to 5,3,2,5,3,2.

/// Move the current point to the given point.

/// Draw a straight line from the current point to the given point.

/// Draw a curve from the current point to the given point, using the given control point.

/// Adds a cubic Bézier to the [`Path`] given its two control points

/// and its end point.

/// Adds an elliptical arc.

/// Equivalent to `arc_to` in relative coordinates.

/// Adds a polygon.

/// Close the current sub-path.

/// Applies a transform to the path.

/// Applies a translation to the path.

/// Applies a scale to the path.

/// Applies a rotation to the path.

///

/// The `angle` is in degrees value in the range 0.0 to 360.0.

/// Builds into a [`Path`].

/// The closed contours to fill, and the rule to fill them by.

// An invalid dash array strokes undashed, as in SVG.

/// Convert a lyon path into a fill, closing every subpath.

/// A filled path, ready to paint. Build one with [`PathBuilder`].

/// Closed contours of monotone curves, in logical pixels.

/// Bin the curves into tiles in device pixels, for painting at the given

/// display scale.

/// A path's contours as monotone curves, collected by [`PathBuilder`].

/// Whether segments through these points can be added.

/// Close the current contour and start a new one at the given point.

/// Maximum error, in logical pixels.

/// Close the current contour with a straight line back to its start.

/// The curves, with every contour closed.

/// A line, with exactly zero quadratic terms.

/// Split a quadratic segment at its extrema into xy-monotone curves.

// Unlike `split_range`, this also clamps each piece's control point

// back into its endpoint box when rounding pushes it out.

// Horizontal curves are kept: upward rays cross them.

/// Strokes are expanded in logical pixels. tiny-skia keeps offset curves

/// within `0.25 / STROKE_RESOLUTION_SCALE` of exact, a quarter device pixel at

/// 2x, and flattens curves to within `0.5 / STROKE_RESOLUTION_SCALE` to measure

/// dashes. Round joins and caps ignore it: their arcs are approximated to 0.25

/// logical pixels.

/// Returns [`None`] for empty geometry.
