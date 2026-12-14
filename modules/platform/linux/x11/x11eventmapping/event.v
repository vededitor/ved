// Zed crates/gpui_linux/src/linux/x11/event.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module x11eventmapping

pub enum MouseButton {
	left
	middle
	right
	navigate_back
	navigate_forward
}
pub enum ScrollDirection {
	up
	down
	left
	right
}
pub type ButtonOrScroll = MouseButton | ScrollDirection
pub fn button_or_scroll_from_event_detail(detail u32) ?ButtonOrScroll {
	return match detail {
		1 { ButtonOrScroll(MouseButton.left) }
		2 { ButtonOrScroll(MouseButton.middle) }
		3 { ButtonOrScroll(MouseButton.right) }
		4 { ButtonOrScroll(ScrollDirection.up) }
		5 { ButtonOrScroll(ScrollDirection.down) }
		6 { ButtonOrScroll(ScrollDirection.left) }
		7 { ButtonOrScroll(ScrollDirection.right) }
		8 { ButtonOrScroll(MouseButton.navigate_back) }
		9 { ButtonOrScroll(MouseButton.navigate_forward) }
		else { none }
	}
}
// V UI host maps this X11 modifier snapshot to its event representation.
pub struct Modifiers {
pub:
	control bool
	alt bool
	shift bool
	platform bool
	function bool
}
pub fn modifiers_from_state(state u16) Modifiers {
	return Modifiers{control:state&4!=0,alt:state&8!=0,shift:state&1!=0,platform:state&64!=0}
}
pub fn modifiers_from_xinput_info(effective u32) Modifiers { return modifiers_from_state(u16(effective)) }
pub fn pressed_button_from_mask(mask u32) ?MouseButton {
	if mask&2==2 { return .left }
	if mask&4==4 { return .middle }
	if mask&8==8 { return .right }
	return none
}
pub fn get_valuator_axis_index(mask &[]u32,number u16) ?usize {
	// XInput valuator masks have a 1 at the bit indexes corresponding to each
	// valuator present in this event's axisvalues. Axisvalues is ordered from
	// lowest valuator number to highest, so counting bits before the 1 bit for
	// this valuator yields the index in axisvalues.
	if bit_is_set_in_vec(mask,number) { return usize(popcount_upto_bit_index(mask,number)) }
	return none
}
fn popcount(bits u32) u32 {
	mut value := bits
	mut count := u32(0)
	for value != 0 { value &= value-1; count++ }
	return count
}
// Returns the number of 1 bits in bit_vec for all bits where i < bit_index.
fn popcount_upto_bit_index(bit_vec &[]u32,bit_index u16) u32 {
	index := int(bit_index)/32
	mut count := u32(0)
	if index<bit_vec.len { count=popcount(keep_bits_upto((*bit_vec)[index],bit_index%32)) }
	// Valuator numbers over 32 probably never occur for scroll position, but may as well
	// support it.
	for i in 0 .. index { if i>=bit_vec.len { break }; count+=popcount((*bit_vec)[i]) }
	return count
}
fn bit_is_set_in_vec(bit_vec &[]u32,bit_index u16) bool {
	index := int(bit_index)/32
	return index<bit_vec.len && bit_is_set((*bit_vec)[index],bit_index%32)
}
fn bit_is_set(bits u32,index u16) bool { return bits & (u32(1)<<index)!=0 }
// Sets every bit with i >= bit_index to 0.
fn keep_bits_upto(bits u32,index u16) u32 {
	if index==0 { return 0 }
	if index>=32 { return bits }
	return bits&((u32(1)<<index)-1)
}
