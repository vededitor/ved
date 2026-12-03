// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import math
import os

pub const baseline_dir = 'crates/zed/test_fixtures/visual_tests'
pub const match_threshold = f64(0.99)
pub const tooltip_show_delay_ms = 500

// Owned RGBA8 pixels, indexed in row-major order. Borrowed comparison never
// consumes either screenshot. Generated diff storage belongs to the caller.
pub struct Image implements IClone {
pub:
	width  u32
	height u32
	pixels [][4]u8
}

pub struct ImageComparison implements IClone {
pub:
	match_percentage f64
	diff_image       Image
	diff_pixel_count u32
	total_pixels     u32
}

pub enum ResultKind {
	passed
	baseline_updated
}

pub struct TestResult implements IClone {
pub:
	kind ResultKind
	path string
}

pub fn pixels_are_similar(a &[4]u8, b &[4]u8) bool {
	// A tolerance of two per channel includes alpha, exactly as the source.
	for i in 0 .. 4 {
		if math.abs(i16(a[i]) - i16(b[i])) > 2 { return false }
	}
	return true
}

// BEGIN ADAPTED SOURCE COMMENTS compare_images
// Source L808: Semi-transparent green for matching pixels
// Source L811: Bright red for differing pixels
// END ADAPTED SOURCE COMMENTS
pub fn compare_images(actual &Image, expected &Image) ImageComparison {
	width := if actual.width > expected.width { actual.width } else { expected.width }
	height := if actual.height > expected.height { actual.height } else { expected.height }
	total_pixels := width * height
	mut pixels := [][4]u8{len: int(total_pixels)}
	mut matching := u32(0)
	for y in u32(0) .. height {
		for x in u32(0) .. width {
			a := if x < actual.width && y < actual.height {
				actual.pixels[int(y * actual.width + x)]
			} else {
				[u8(0), 0, 0, 0]!
			}
			b := if x < expected.width && y < expected.height {
				expected.pixels[int(y * expected.width + x)]
			} else {
				[u8(0), 0, 0, 0]!
			}
			if pixels_are_similar(&a, &b) {
				matching++
				// Semi-transparent green marks matching pixels.
				pixels[int(y * width + x)] = [u8(0), 255, 0, 64]!
			} else {
				// Bright red marks differing pixels.
				pixels[int(y * width + x)] = [u8(255), 0, 0, 255]!
			}
		}
	}
	return ImageComparison{
		match_percentage: f64(matching) / f64(total_pixels)
		diff_image:       Image{ width: width, height: height, pixels: pixels }
		diff_pixel_count: total_pixels - matching
		total_pixels:     total_pixels
	}
}

// Rust Path::parent treats '.' and a single relative component differently
// from os.dir. Preserve two lexical parent operations, without canonicalizing.
fn lexical_tail(path &string, length int) int {
	mut end := length
	for {
		for end > 1 && (*path)[end - 1] == `/` { end-- }
		if end >= 2 && (*path)[end - 2] == `/` && (*path)[end - 1] == `.` {
			end -= 2
			if end == 0 && path.len > 0 && (*path)[0] == `/` { return 1 }
			continue
		}
		return end
	}
	return end
}

fn rust_parent(path &string) ?string {
	if path.len == 0 { return none }
	end := lexical_tail(path, path.len)
	if (*path)[..end] == '/' { return none }
	for i := end - 1; i >= 0; i-- {
		if (*path)[i] == `/` {
			if i == 0 { return '/'.to_owned() }
			return (*path)[..lexical_tail(path, i)].clone()
		}
	}
	return ''.to_owned()
}

// BEGIN ADAPTED SOURCE COMMENTS get_baseline_path
// Source L761: Get the workspace root (where Cargo.toml is)
// END ADAPTED SOURCE COMMENTS
pub fn get_baseline_path(test_name &string, manifest_dir &string) string {
	mut root := '.'.to_owned()
	if first := rust_parent(manifest_dir) {
		if second := rust_parent(&first) { root = second.clone() }
	}
	return os.join_path(root, baseline_dir, '${*test_name}.png')
}

// BEGIN ADAPTED SOURCE COMMENTS run_visual_test
// Source L690: Ensure all pending work is done
// Source L693: Refresh the window to ensure it's fully rendered
// Source L700: Capture the screenshot using direct texture capture
// Source L703: Get paths
// Source L709: Ensure output directory exists
// Source L712: Always save the current screenshot
// Source L717: Update the baseline
// Source L726: Compare with baseline
// Source L746: Save diff image
// END ADAPTED SOURCE COMMENTS
pub fn run_visual_test(test_name &string, window &Handle, cx &Context, update_baseline bool) !TestResult {
	// Finish pending tasks, refresh, finish rendering, then capture directly
	// from the GPU texture. Screen-recording permissions are not involved.
	cx.park()!
	cx.call(Request{ op: .refresh_window, target: window.id() })!
	cx.park()!
	capture := cx.perform(Request{ op: .capture_screenshot, target: window.id() })!
	baseline_path := get_baseline_path(test_name, &cx.manifest_dir)
	output_path := os.join_path(cx.output_dir, '${*test_name}.png')
	os.mkdir_all(cx.output_dir)!
	// Always save the current screenshot, even when the baseline is missing.
	cx.call(Request{ op: .save_image, path: output_path.clone(), image: capture.image.clone() })!
	cx.print_line('  Screenshot saved to: ${output_path}')
	if update_baseline {
		if parent := rust_parent(&baseline_path) { os.mkdir_all(parent)! }
		cx.call(Request{ op: .save_image, path: baseline_path.clone(), image: capture.image.clone() })!
		cx.print_line('  Baseline updated: ${baseline_path}')
		return TestResult{ kind: .baseline_updated, path: baseline_path.clone() }
	}
	if !os.exists(baseline_path) {
		return error('Baseline not found: ${baseline_path}. Run with UPDATE_BASELINE=1 to create it.')
	}
	baseline := cx.perform(Request{ op: .load_image, path: baseline_path.clone() })!
	comparison := compare_images(&capture.image, &baseline.image)
	cx.print_line('  Match: ${comparison.match_percentage * 100:.2f}% (${comparison.diff_pixel_count} different pixels)')
	if comparison.match_percentage >= match_threshold { return TestResult{} }
	// A failing comparison writes a visual diff before returning the failure.
	diff_path := os.join_path(cx.output_dir, '${*test_name}_diff.png')
	cx.call(Request{ op: .save_image, path: diff_path.clone(), image: comparison.diff_image.clone() })!
	cx.print_line('  Diff image saved to: ${diff_path}')
	return error('Image mismatch: ${comparison.match_percentage * 100:.2f}% match (threshold: ${match_threshold * 100:.2f}%)')
}

// Pair/triple matches choose the first update; the diff-review fold chooses
// the last one. Keep those subtly different source return values explicit.
fn combine_first(results &[]TestResult) TestResult {
	for result in results { if result.kind == .baseline_updated { return result.clone() } }
	return TestResult{}
}

fn combine_last(results &[]TestResult) TestResult {
	mut result := TestResult{}
	for item in results { if item.kind == .baseline_updated { result = item.clone() } }
	return result
}
