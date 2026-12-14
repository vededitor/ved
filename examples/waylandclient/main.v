// SPDX-License-Identifier: Apache-2.0
module main

import modules.platform.linux.wayland.waylandclient

fn main() {
	println(waylandclient.example_summary())
}
