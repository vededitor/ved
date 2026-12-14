// SPDX-License-Identifier: GPL-3.0-or-later
module golocator

// // HACK: tasks assume that they are run in a shell context,
// // so the -run regex has escaped specials. Delve correctly
// // handles escaping, so we undo that here.
