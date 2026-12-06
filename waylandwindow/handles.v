// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub struct Surface implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Surface) clone() Surface { return Surface{ proxy: value.proxy.clone() } }

pub fn (value &Surface) id() u64 { return value.proxy.id() }

pub fn (value &Surface) version() u32 { return value.proxy.version() }

pub fn (value &Surface) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Surface) drop() { value.proxy.drop() }

pub struct XdgSurface implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &XdgSurface) clone() XdgSurface { return XdgSurface{ proxy: value.proxy.clone() } }

pub fn (value &XdgSurface) id() u64 { return value.proxy.id() }

pub fn (value &XdgSurface) version() u32 { return value.proxy.version() }

pub fn (value &XdgSurface) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value XdgSurface) drop() { value.proxy.drop() }

pub struct Toplevel implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Toplevel) clone() Toplevel { return Toplevel{ proxy: value.proxy.clone() } }

pub fn (value &Toplevel) id() u64 { return value.proxy.id() }

pub fn (value &Toplevel) version() u32 { return value.proxy.version() }

pub fn (value &Toplevel) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Toplevel) drop() { value.proxy.drop() }

pub struct Decoration implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Decoration) clone() Decoration { return Decoration{ proxy: value.proxy.clone() } }

pub fn (value &Decoration) id() u64 { return value.proxy.id() }

pub fn (value &Decoration) version() u32 { return value.proxy.version() }

pub fn (value &Decoration) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Decoration) drop() { value.proxy.drop() }

pub struct Dialog implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Dialog) clone() Dialog { return Dialog{ proxy: value.proxy.clone() } }

pub fn (value &Dialog) id() u64 { return value.proxy.id() }

pub fn (value &Dialog) version() u32 { return value.proxy.version() }

pub fn (value &Dialog) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Dialog) drop() { value.proxy.drop() }

pub struct LayerSurface implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &LayerSurface) clone() LayerSurface {
	return LayerSurface{ proxy: value.proxy.clone() }
}

pub fn (value &LayerSurface) id() u64 { return value.proxy.id() }

pub fn (value &LayerSurface) version() u32 { return value.proxy.version() }

pub fn (value &LayerSurface) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value LayerSurface) drop() { value.proxy.drop() }

pub struct Popup implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Popup) clone() Popup { return Popup{ proxy: value.proxy.clone() } }

pub fn (value &Popup) id() u64 { return value.proxy.id() }

pub fn (value &Popup) version() u32 { return value.proxy.version() }

pub fn (value &Popup) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Popup) drop() { value.proxy.drop() }

pub struct Positioner implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Positioner) clone() Positioner { return Positioner{ proxy: value.proxy.clone() } }

pub fn (value &Positioner) id() u64 { return value.proxy.id() }

pub fn (value &Positioner) version() u32 { return value.proxy.version() }

pub fn (value &Positioner) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Positioner) drop() { value.proxy.drop() }

pub struct Viewport implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Viewport) clone() Viewport { return Viewport{ proxy: value.proxy.clone() } }

pub fn (value &Viewport) id() u64 { return value.proxy.id() }

pub fn (value &Viewport) version() u32 { return value.proxy.version() }

pub fn (value &Viewport) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Viewport) drop() { value.proxy.drop() }

pub struct Blur implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Blur) clone() Blur { return Blur{ proxy: value.proxy.clone() } }

pub fn (value &Blur) id() u64 { return value.proxy.id() }

pub fn (value &Blur) version() u32 { return value.proxy.version() }

pub fn (value &Blur) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Blur) drop() { value.proxy.drop() }

pub struct BackgroundEffect implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &BackgroundEffect) clone() BackgroundEffect {
	return BackgroundEffect{ proxy: value.proxy.clone() }
}

pub fn (value &BackgroundEffect) id() u64 { return value.proxy.id() }

pub fn (value &BackgroundEffect) version() u32 { return value.proxy.version() }

pub fn (value &BackgroundEffect) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value BackgroundEffect) drop() { value.proxy.drop() }

pub struct FrameCallbackHandle implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &FrameCallbackHandle) clone() FrameCallbackHandle {
	return FrameCallbackHandle{ proxy: value.proxy.clone() }
}

pub fn (value &FrameCallbackHandle) id() u64 { return value.proxy.id() }

pub fn (value &FrameCallbackHandle) version() u32 { return value.proxy.version() }

pub fn (value &FrameCallbackHandle) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value FrameCallbackHandle) drop() { value.proxy.drop() }

pub struct Region implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Region) clone() Region { return Region{ proxy: value.proxy.clone() } }

pub fn (value &Region) id() u64 { return value.proxy.id() }

pub fn (value &Region) version() u32 { return value.proxy.version() }

pub fn (value &Region) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Region) drop() { value.proxy.drop() }

pub struct ActivationToken implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &ActivationToken) clone() ActivationToken {
	return ActivationToken{ proxy: value.proxy.clone() }
}

pub fn (value &ActivationToken) id() u64 { return value.proxy.id() }

pub fn (value &ActivationToken) version() u32 { return value.proxy.version() }

pub fn (value &ActivationToken) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value ActivationToken) drop() { value.proxy.drop() }

pub struct Seat implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &Seat) clone() Seat { return Seat{ proxy: value.proxy.clone() } }

pub fn (value &Seat) id() u64 { return value.proxy.id() }

pub fn (value &Seat) version() u32 { return value.proxy.version() }

pub fn (value &Seat) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value Seat) drop() { value.proxy.drop() }

pub struct OutputHandle implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &OutputHandle) clone() OutputHandle {
	return OutputHandle{ proxy: value.proxy.clone() }
}

pub fn (value &OutputHandle) id() u64 { return value.proxy.id() }

pub fn (value &OutputHandle) version() u32 { return value.proxy.version() }

pub fn (value &OutputHandle) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value OutputHandle) drop() { value.proxy.drop() }

pub struct FractionalScale implements Owned, IClone, Drop {
pub:
	proxy Proxy
}

pub fn (value &FractionalScale) clone() FractionalScale {
	return FractionalScale{ proxy: value.proxy.clone() }
}

pub fn (value &FractionalScale) id() u64 { return value.proxy.id() }

pub fn (value &FractionalScale) version() u32 { return value.proxy.version() }

pub fn (value &FractionalScale) address() voidptr { return value.proxy.address() }

@[markused]
pub fn (mut value FractionalScale) drop() { value.proxy.drop() }
