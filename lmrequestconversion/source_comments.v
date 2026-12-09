module lmrequestconversion

// Original source comments preserved for audit; inline implementation comments
// explain the equivalent ownership and UI2 contracts.
/// Anthropic wants uploaded images to be smaller than this in both dimensions.
/// Default per-image hard limit (in bytes) for the encoded image payload we send upstream.
///
/// NOTE: `LanguageModelImage.source` is base64-encoded PNG bytes (without the `data:` prefix).
/// This limit is enforced on the encoded PNG bytes *before* base64 encoding.
/// Conservative cap on how many times we'll attempt to shrink/re-encode an image to fit
/// `DEFAULT_IMAGE_MAX_BYTES`.
/// Extension trait for `LanguageModelImage` that provides GPUI-dependent functionality.
// First apply any provider-specific dimension constraints we know about (Anthropic).
// Then enforce a default per-image size cap on the encoded PNG bytes.
//
// We always send PNG bytes (either original PNG bytes, or re-encoded PNG) base64'd.
// The upstream provider limit we want to respect is effectively on the binary image
// payload size, so we enforce against the encoded PNG bytes before base64 encoding.
// Scale down geometrically to converge quickly. We don't know the final PNG size
// as a function of pixels, so we iteratively shrink.
// Shrink by ~15% each pass (0.85). This is a compromise between speed and
// preserving image detail.
// Still too large after multiple passes; treat as non-convertible for now.
// (Provider-specific handling can be introduced later.)
// Now base64 encode the PNG bytes.
// SAFETY: The base64 encoder should not produce non-UTF8.
/// Convert a core `ImageSize` to a gpui `Size<DevicePixels>`.
/// Convert a gpui `Size<DevicePixels>` to a core `ImageSize`.
