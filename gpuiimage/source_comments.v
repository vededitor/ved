// SPDX-License-Identifier: Apache-2.0
module gpuiimage

// Source line 27
/// The delay before showing the loading state.

// Source line 30
/// A type alias to the resource loader that the `img()` element uses.

// Source line 31
///

// Source line 32
/// Note: that this is only for Resources, like URLs or file paths.

// Source line 33
/// Custom loaders, or external images will not use this asset loader

// Source line 36
/// A source of image content.

// Source line 39
/// The image content will be loaded from some resource location

// Source line 41
/// Cached image data

// Source line 43
/// Cached image data

// Source line 45
/// A custom loading function to use

// Source line 124
/// The style of an image element.

// Source line 143
/// Style an image element.

// Source line 145
/// Get a mutable [ImageStyle] from the element.

// Source line 148
/// Set the image to be displayed in grayscale.

// Source line 154
/// Set the object fit for the image.

// Source line 160
/// Set a fallback function that will be invoked to render an error view should

// Source line 161
/// the image fail to load.

// Source line 167
/// Set a fallback function that will be invoked to render a view while the image

// Source line 168
/// is still being loaded.

// Source line 187
/// An image element.

// Source line 195
/// Create a new image element.

// Source line 207
/// A list of all format extensions currently supported by this img element

// Source line 209
// This is the list in [image::ImageFormat::from_extension] + `svg`

// Source line 216
/// Sets the image cache for the current node.

// Source line 217
///

// Source line 218
/// If the `image_cache` is not explicitly provided, the function will determine the image cache by:

// Source line 219
///

// Source line 220
/// 1. Checking if any ancestor node of the current node contains an `ImageCacheElement`, If such a node exists, the image cache specified by that ancestor will be used.

// Source line 221
/// 2. If no ancestor node contains an `ImageCacheElement`, the global image cache will be used as a fallback.

// Source line 222
///

// Source line 223
/// This mechanism provides a flexible way to manage image caching, allowing precise control when needed,

// Source line 224
/// while ensuring a default behavior when no cache is explicitly specified.

// Source line 248
/// The image state between frames

// Source line 255
/// The image layout state between frames

// Source line 564
/// Remove this image source from the asset system

// Source line 575
/// Check whether this image source is present in the asset system (loading

// Source line 576
/// or loaded), without fetching it.

// Source line 603
/// An image loader for the GPUI asset system

// Source line 616
// TODO: Can we make SVGs always rescale?

// Source line 617
// let scale_factor = cx.scale_factor();

// Source line 674
/// An error that can occur when interacting with the image cache.

// Source line 677
/// Some other kind of error occurred

// Source line 680
/// An error that occurred while reading the image from disk.

// Source line 683
/// An error that occurred while processing an image.

// Source line 686
/// The URI of the image.

// Source line 688
/// The HTTP status code.

// Source line 690
/// The HTTP response body.

// Source line 693
/// An error that occurred while processing an asset.

// Source line 696
/// An error that occurred while processing an image.

// Source line 699
/// An error that occurred while processing an SVG.
