// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub fn example_summary() string {
	registrations := class_registrations()
	mut selectors := 0
	for registration in registrations { selectors += registration.methods.len }
	position := convert_mouse_position(Point{ x: 12, y: 25 }, 100)
	pressed := synthetic_drag_button_is_pressed(MouseButton.left, 1)
	return 'macoswindow: ${registrations.len} classes, ${selectors} selectors, mouse=(${position.x}, ${position.y}), left drag pressed=${pressed}'
}
