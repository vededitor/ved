// SPDX-License-Identifier: GPL-3.0-or-later
module vscodeimport

import sync.arc

fn arc_path(path string) arc.Arc[string] { return arc.new(path) }
