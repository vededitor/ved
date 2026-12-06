// SPDX-License-Identifier: Apache-2.0
module metalatlas

/// Returns the GPU texture backing `id`, or `None` once every tile in it
/// has been removed. A scene can still reference such a texture when a
/// cached view replays a paint from before the image was dropped, so
/// callers must skip those sprites rather than assume the texture exists.
// Max texture size on all modern Apple GPUs. Anything bigger than that crashes in validateWithDevice.
// SAFETY: Both dimensions are clamped to the existing 1024..=16384 atlas size limits.
// Shared memory mode can be used only on Apple GPU families
// https://developer.apple.com/documentation/metal/mtlresourceoptions/storagemodeshared
// SAFETY: Validated bytes cover every row of the checked region in this CPU-accessible texture.
// The borrowed bytes remain live for the copy; GPU ordering is a separate caller requirement.
