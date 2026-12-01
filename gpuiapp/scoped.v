// SPDX-License-Identifier: Apache-2.0
module gpuiapp

// The pinned compiler does not preserve all lifetime provenance through generic
// callback results. Returning only closed, borrow-free types makes this boundary
// enforceable. Custom sibling state is returned as an owning ResourceValue.
fn validate_scoped_result[R]() {
	$if R !is int && R !is i64 && R !is u64 && R !is bool && R !is string && R !is f32 && R !is f64 && R !is Resource && R !is AsyncApp && R !is Task && R !is CallbackOutput && R !is WindowHandle && R !is []WindowHandle && R !is []u64 && R !is []string {
		$compile_error('scoped callback result must be a supported owned value; borrowed references and unchecked aggregates cannot escape')
	}
}
