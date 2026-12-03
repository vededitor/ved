// SPDX-License-Identifier: Apache-2.0
// Native standard-library primitive for Rust f32::from_str semantics.
module geometry

#flag -D_GNU_SOURCE
#include <stdlib.h>
#include <locale.h>
#include <fenv.h>

$if macos || freebsd {
	#include <xlocale.h>
}

fn C.newlocale(mask int, name &char, base voidptr) voidptr
fn C.freelocale(locale voidptr)
fn C.strtof_l(text &char, endptr voidptr, locale voidptr) f32
fn C._create_locale(category int, name &char) voidptr
fn C._free_locale(locale voidptr)
fn C._strtof_l(text &char, endptr voidptr, locale voidptr) f32
fn C.fegetround() int
fn C.fesetround(mode int) int

// The unique locale owns its native allocation; no pointer escapes this module.
struct FloatLocale implements Drop {
	handle voidptr
}

fn (mut locale FloatLocale) drop() {
	$if windows {
		C._free_locale(locale.handle)
	} $else {
		C.freelocale(locale.handle)
	}
}

fn new_float_locale() !FloatLocale {
	$if windows {
		handle := C._create_locale(C.LC_NUMERIC, c'C')
		if handle == voidptr(0) { return error('cannot create C numeric locale') }
		return FloatLocale{handle}
	} $else {
		handle := C.newlocale(C.LC_NUMERIC_MASK, c'C', voidptr(0))
		if handle == voidptr(0) { return error('cannot create C numeric locale') }
		return FloatLocale{handle}
	}
}

fn parse_float_native(value &string) !f32 {
	locale := new_float_locale()!
	previous := C.fegetround()
	if previous < 0 { return error('cannot read floating-point rounding mode') }
	if previous != C.FE_TONEAREST && C.fesetround(C.FE_TONEAREST) != 0 {
		return error('cannot select round-to-nearest for f32 parsing')
	}
	defer {
		if previous != C.FE_TONEAREST { C.fesetround(previous) }
	}
	// The V grammar check has rejected embedded NUL and any partial parse. The
	// borrowed string remains alive through this synchronous C call. strtof_l
	// rounds directly to f32, avoiding the f64 intermediate's double rounding.
	$if windows {
		return C._strtof_l((*value).str, voidptr(0), locale.handle)
	} $else {
		return C.strtof_l((*value).str, voidptr(0), locale.handle)
	}
}
