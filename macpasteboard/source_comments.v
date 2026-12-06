// SPDX-License-Identifier: Apache-2.0
module macpasteboard

// These constructors return autoreleased objects, but a Pasteboard can
// outlive the autorelease pool in which it was created.
// Check for file paths first
// Also include the string representation so text editors can
// paste the path as text.
// Next, check for a plain string.
// Finally, try the various supported image types.
// Writing an empty list of entries just clears the clipboard.
// Agus NB: We're currently only writing string entries to the clipboard when we have more than one.
//
// This was the existing behavior before I refactored the outer clipboard code:
// https://github.com/zed-industries/zed/blob/65f7412a0265552b06ce122655369d6cc7381dd6/crates/gpui/src/platform/mac/platform.rs#L1060-L1110
//
// Note how `any_images` is always `false`. We should fix that, but that's orthogonal to the refactor.
// See https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/png
// This is a rare case where there's a built-in NSPasteboardType
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/jpeg
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/gif
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/webp
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/bmp
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/svg
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/ico
// https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/tiff
// This is a rare case where there's a built-in NSPasteboardType
/*
//https://en.wikipedia.org/w/index.php?title=Netpbm&oldid=1336679433 under Uniform Type Identifier
*/
