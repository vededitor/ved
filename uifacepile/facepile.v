// Zed crates/ui/src/components/facepile.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uifacepile

import ui

// An element that displays a collection of (usually) faces stacked
// horizontally, with the left-most face on top, visually descending
// from left to right.
//
// Facepiles are used to display a group of people or things,
// such as a list of participants in a collaboration session.
//
// Examples — Default:
// A default, horizontal facepile. Build three Avatar elements through the
// V UI avatar host and pass the owned array to new():
// mut faces := []ui.Element{}
// for i in 0 .. 3 {
//     faces << host.avatar(&example_faces[i], none)
// }
// facepile := new(faces)
pub struct Facepile {
mut:
	faces []ui.Element
	padding Padding
}

pub struct Padding implements Copy {
pub:
	top f64
	right f64
	bottom f64
	left f64
}

// Creates a new empty facepile.
pub fn empty() Facepile { return new([]ui.Element{}) }

// Creates a new facepile with the given faces.
pub fn new(faces []ui.Element) Facepile { return Facepile{faces: faces} }

pub fn (mut pile Facepile) extend(elements []ui.Element) {
	mut remaining := elements
	remaining.reverse_in_place()
	for remaining.len > 0 { pile.faces << remaining.pop() }
}

// Style methods. V UI uses explicit padding geometry.
pub fn (mut pile Facepile) style(padding Padding) { pile.padding = padding }
pub fn (mut pile Facepile) pad(value f64) {
	pile.padding = Padding{top: value, right: value, bottom: value, left: value}
}
pub fn (mut pile Facepile) pad_x(value f64) {
	pile.padding = Padding{top: pile.padding.top, bottom: pile.padding.bottom, left: value, right: value}
}
pub fn (mut pile Facepile) pad_y(value f64) {
	pile.padding = Padding{top: value, bottom: value, left: pile.padding.left, right: pile.padding.right}
}

pub fn (pile Facepile) render(x f64, y f64, rem f64) ui.Element {
	overlap := rem / 4.0
	mut offsets := []f64{cap: pile.faces.len}
	mut width := 0.0
	mut height := 0.0
	for i in 0 .. pile.faces.len {
		if i > 0 { width -= overlap }
		offsets << width
		width += pile.faces[i].frame.width
		if pile.faces[i].frame.height > height { height = pile.faces[i].frame.height }
	}
	mut remaining := pile.faces
	mut children := []ui.Element{}
	// Lay the faces out in reverse so they overlap in the desired order
	// (left to right, front to back).
	for remaining.len > 0 {
		i := remaining.len - 1
		face := remaining.pop()
		children << ui.view('', ui.rect(pile.padding.left + offsets[i],
			pile.padding.top + (height - face.frame.height) / 2.0,
			face.frame.width, face.frame.height), ui.BoxStyle{transparent: true}, [face])
	}
	return ui.view('', ui.rect(x, y, width + pile.padding.left + pile.padding.right,
		height + pile.padding.top + pile.padding.bottom), ui.BoxStyle{transparent: true}, children)
}

pub const example_faces = [
	'https://avatars.githubusercontent.com/u/326587?s=60&v=4',
	'https://avatars.githubusercontent.com/u/2280405?s=60&v=4',
	'https://avatars.githubusercontent.com/u/1789?s=60&v=4',
	'https://avatars.githubusercontent.com/u/67129314?s=60&v=4',
	'https://avatars.githubusercontent.com/u/482957?s=60&v=4',
	'https://avatars.githubusercontent.com/u/1714999?s=60&v=4',
]

// Missing Avatar image/tint/clip bridge supplies native V UI elements.
pub interface AvatarHost {
	avatar(url &string, size ?f64) ui.Element
}

pub fn scope() string { return 'Collaboration' }
pub fn description() string {
	return 'Displays a collection of avatars or initials in a compact format. Often used to represent active collaborators or a subset of contributors.'
}

fn example(host &AvatarHost, size ?f64) Facepile {
	mut faces := []ui.Element{}
	for i in 0 .. example_faces.len {
		faces << host.avatar(&example_faces[i], size)
	}
	return new(faces)
}

pub fn preview(frame ui.Rect, rem f64, host &AvatarHost) ui.Element {
	return ui.view('', frame, ui.BoxStyle{transparent: true}, [
		ui.label('', 'Facepile Examples', ui.rect(0, 0, frame.width, 24), ui.TextStyle{}),
		ui.label('', 'Default', ui.rect(0, 24, frame.width, 24), ui.TextStyle{}),
		example(host, none).render(0, 48, rem),
		ui.label('', 'Custom Size', ui.rect(0, 48 + rem * 4, frame.width, 24), ui.TextStyle{}),
		example(host, 24.0).render(0, 72 + rem * 4, rem),
	])
}
