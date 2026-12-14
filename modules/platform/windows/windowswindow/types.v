// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

pub const wm_nccreate = u32(0x0081)
pub const wm_ncdestroy = u32(0x0082)
pub const ws_sysmenu = u32(0x00080000)
pub const ws_thickframe = u32(0x00040000)
pub const ws_maximizebox = u32(0x00010000)
pub const ws_minimizebox = u32(0x00020000)
pub const ws_caption = u32(0x00c00000)
pub const ws_popup = u32(0x80000000)
pub const ws_ex_toolwindow = u32(0x00000080)
pub const ws_ex_topmost = u32(0x00000008)
pub const ws_ex_dlgmodalframe = u32(0x00000001)
pub const ws_ex_appwindow = u32(0x00040000)
pub const ws_ex_noredirectionbitmap = u32(0x00200000)
pub const swp_nomove = u32(0x0002)
pub const swp_nozorder = u32(0x0004)
pub const swp_noactivate = u32(0x0010)
pub const swp_framechanged = u32(0x0020)
pub const window_class_name = 'Zed::Window'

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub struct DevicePoint implements Copy {
pub:
	x int
	y int
}

pub struct DeviceSize implements Copy {
pub:
	width  int
	height int
}

pub struct DropEffect implements Copy {
pub mut:
	value u32
}

pub struct DeviceBounds implements Copy {
pub:
	origin DevicePoint
	size   DeviceSize
}

pub struct Rect implements Copy {
pub:
	left   int
	top    int
	right  int
	bottom int
}

pub struct Rgba implements Copy {
pub:
	r u8
	g u8
	b u8
	a u8
}

pub struct Modifiers implements Copy {
pub:
	control  bool
	shift    bool
	alt      bool
	platform bool
	function bool
}

pub enum Appearance {
	light
	dark
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
	mica_backdrop
	mica_alt_backdrop
}

pub enum Visibility {
	hidden
	visible
}

pub enum WindowKind {
	normal
	dialog
	popup
	anchored_popup
}

pub enum MouseButton {
	left
	right
	middle
	back
	forward
}

pub enum OpenState {
	maximized
	fullscreen
	windowed
}

pub enum ShowCommand {
	hide             = 0
	show_normal      = 1
	show_minimized   = 2
	show_maximized   = 3
	show_no_activate = 4
	minimize         = 6
	restore          = 9
}

pub struct Placement implements Copy {
pub mut:
	normal_position Rect
	show_command    ShowCommand
}

pub struct WindowOpenStatus implements Copy {
pub mut:
	placement Placement
	state     OpenState
}

pub struct WindowBounds implements Copy {
pub:
	kind   OpenState
	bounds Bounds
}

pub struct WindowBorderOffset implements Copy {
pub mut:
	width  int
	height int
}

pub struct StyleAndBounds implements Copy {
pub:
	style u32
	x     int
	y     int
	cx    int
	cy    int
}

pub struct CreateStruct implements Copy {
pub:
	x  int
	y  int
	cx int
	cy int
}

pub struct AccentPolicy implements Copy {
pub:
	accent_state   u32
	accent_flags   u32
	gradient_color u32
	animation_id   u32
}

pub struct Display implements Copy {
pub:
	id              u64
	scale           f32 = 1
	physical_bounds Rect
	default_bounds  Bounds
	logical_bounds  Bounds
}

pub fn (value Display) contains(bounds Bounds) bool {
	return bounds.origin.x >= value.logical_bounds.origin.x && bounds.origin.y >= value.logical_bounds.origin.y
		&& bounds.origin.x + bounds.size.width <= value.logical_bounds.origin.x + value.logical_bounds.size.width
		&& bounds.origin.y + bounds.size.height <= value.logical_bounds.origin.y + value.logical_bounds.size.height
}

pub struct Titlebar implements Owned {
pub:
	transparent bool
	title       []string
}

pub struct WindowParams implements Owned {
pub:
	handle      u64
	kind        WindowKind
	titlebar    []Titlebar
	movable     bool = true
	resizable   bool = true
	minimizable bool = true
	min_size    ?Size
	display_id  ?u64
	bounds      Bounds
	show        bool = true
	focus       bool = true
}

pub struct CreationInfo implements Owned {
pub:
	api                        Api
	icon                       u64
	current_cursor             ?u64
	cursor_visible             Resource
	drop_target_helper         Resource
	executor                   Resource
	main_receiver              Resource
	directx_devices            Resource
	invalidate_devices         Resource
	draw_coordinator           Resource
	validation_number          u64
	platform_window_handle     u64
	disable_direct_composition bool
}

pub struct CreateRequest implements Owned {
pub:
	extended_style       u32
	style                u32
	title                string
	parent               ?u64
	module_handle        u64
	use_default_position bool = true
	use_default_size     bool = true
}

pub struct CreateContext implements Owned {
pub:
	info           CreationInfo
	display        Display
	appearance     Appearance
	handle         u64
	hide_title_bar bool
	movable        bool
	resizable      bool
	minimizable    bool
	min_size       ?Size
	parent         ?u64
pub mut:
	inner  []WindowLease
	errors []IError
}

pub struct GpuSpecs implements Owned {
pub:
	name      string
	device_id u64
}

pub struct Image implements Owned {
pub:
	width  int
	height int
	rgba   []u8
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub enum ButtonKind {
	ok
	cancel
	other
}

pub struct PromptButton implements Owned {
pub:
	kind  ButtonKind
	label string
}

pub struct NativeButton implements Owned {
pub:
	id    int
	label string
}

pub struct PromptConfig implements Owned {
pub:
	title              string
	icon               PromptLevel
	message            string
	detail             []string
	buttons            []NativeButton
	allow_cancellation bool = true
	has_cancel_button  bool
}

pub struct PromptChannel implements Owned {
pub mut:
	sender   Resource
	receiver Resource
}

pub struct PromptResult implements Copy {
pub:
	cancelled  bool
	stopped    bool
	clicked_id ?int
}

pub struct CallbackEvent implements Owned {
pub:
	kind       CallbackKind
	file_drop  FileDropKind
	position   Point
	paths      []string
	bool_value bool
	visibility Visibility
	size       Size
	scale      f32
	resource   []Resource
}

pub enum CallbackKind {
	request_frame
	input
	active
	visibility
	hovered
	resize
	moved
	display_changed
	should_close
	close
	hit_test
	appearance
	activation
	action
}

pub enum FileDropKind {
	entered
	pending
	exited
	submit
}

pub struct CallbackResult implements Owned {
pub mut:
	accepted     bool
	control_area ?int
	trees        []Resource
}

pub struct Callbacks implements Owned {
pub mut:
	request_frame   []Callback
	input           []Callback
	active          []Callback
	visibility      []Callback
	hovered         []Callback
	resize          []Callback
	moved           []Callback
	display_changed []Callback
	should_close    []Callback
	close           []Callback
	hit_test        []Callback
	appearance      []Callback
}

pub struct A11yState implements Owned {
pub:
	adapter Resource
pub mut:
	activation A11yActivationHandler
}

pub struct A11yActivationHandler implements Owned {
pub mut:
	callback Callback
}

pub struct A11yActionHandler implements Owned {
pub mut:
	callback Callback
}

pub struct ClickState implements Owned, IClone {
pub mut:
	button           MouseButton
	last_click_ms    i64
	last_position    DevicePoint
	tolerance_width  int
	tolerance_height int
	interval_ms      i64
	current_count    u64
}

pub fn (value &ClickState) clone() ClickState {
	return ClickState{ button: value.button, last_click_ms: value.last_click_ms, last_position: value.last_position, tolerance_width: value.tolerance_width, tolerance_height: value.tolerance_height, interval_ms: value.interval_ms, current_count: value.current_count }
}
