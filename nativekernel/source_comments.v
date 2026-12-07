// SPDX-License-Identifier: GPL-3.0-or-later
module nativekernel

// Complete original production comment inventory.

// Source line 79
// Find a set of open ports. This creates a listener with port set to 0. The listener will be closed at the end when it goes out of scope.

// Source line 80
// There's a race condition between closing the ports and usage by a kernel, but it's inherent to the Jupyter protocol.

// Source line 118
// todo: convert to weak view

// Source line 312
// Path should be a directory to a jupyter kernelspec, as in

// Source line 313
// /usr/local/share/jupyter/kernels/python3

// Source line 339
/// Read a directory of kernelspec directories

// Source line 363
// Pick up any kernels from conda or conda environment

// Source line 370
// Search for kernels inside the base python environment
