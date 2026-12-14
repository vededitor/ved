// SPDX-License-Identifier: Apache-2.0
module directxatlas

/// Returns the view backing `id`, or `None` once every tile in it has been
/// removed. A scene can still reference such a texture when a cached view
/// replays a paint from before the image was dropped, so callers must skip
/// those sprites rather than assume the texture exists.
// Max texture size for DirectX. See:
// https://learn.microsoft.com/en-us/windows/win32/direct3d11/overviews-direct3d-11-resources-limits
// This only returns None if the device is lost, which we will recreate later.
// So it's ok to return None here.
// `UpdateSubresource` reads `row_pitch * height` bytes from `bytes` based on the
// `D3D11_BOX` below. If the caller hands us a slice shorter than that, the driver would
// over-read past the end of the source buffer (potentially by multiple megabytes), so bail
// out instead. This is a first-insert path rather than a per-frame one, so the check is
// effectively free.
