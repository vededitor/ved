// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn example_summary() string {
	seat := wl_seat_version(12) or { panic(err.msg()) }
	output := wl_output_version(8) or { panic(err.msg()) }
	return 'Wayland client: seat v${seat}, output v${output}, frame retry ${frame_retry_interval_us} us; native services use typed owned adapters'
}
