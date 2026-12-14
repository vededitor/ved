// SPDX-License-Identifier: Apache-2.0
module gpuihotreload

// // Resolve the executable anchor on the foreground thread before any patch can load.
// // Patches are executable code from the developer's trusted dx server. Applying
// // them between foreground updates avoids replacing code during a render.
