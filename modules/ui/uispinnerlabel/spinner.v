// Zed crates/ui/src/components/label/spinner_label.rs.
module uispinnerlabel

import ui
import math

// Different types of spinner animations
pub enum SpinnerVariant {
	dots
	dots_variant
	sand
}
// A spinner indication, based on the label component, that loops through
// frames of the specified animation. It implements LabelCommon as well.
//
// Default example: new()
// Variant example: dots_variant()
pub struct SpinnerLabel {
	variant SpinnerVariant
	frames []string
	duration int
pub mut:
	size f64 = 15
	weight int = 400
	line_height_style int
	color u32 = 0x999999
	strikethrough bool
	italic bool
	alpha f32 = 1
	underline bool
	truncate bool
	single_line bool
	font_family string
	inline_code bool
}
pub fn (v SpinnerVariant) frames() []string {
	return match v {
		.dots { ['⠋','⠙','⠹','⠸','⠼','⠴','⠦','⠧','⠇','⠏'] }
		.dots_variant { ['⣼','⣹','⢻','⠿','⡟','⣏','⣧','⣶'] }
		.sand { ['⠁','⠂','⠄','⡀','⡈','⡐','⡠','⣀','⣁','⣂','⣄','⣌','⣔','⣤','⣥','⣦','⣮','⣶','⣷','⣿','⡿','⠿','⢟','⠟','⡛','⠛','⠫','⢋','⠋','⠍','⡉','⠉','⠑','⠡','⢁'] }
	}
}
pub fn (v SpinnerVariant) duration() int { return if v == .sand {2000} else {1000} }
pub fn (v SpinnerVariant) animation_id() string {
	return match v { .dots {'spinner_label_dots'} .dots_variant {'spinner_label_dots_variant'} .sand {'spinner_label_dots_variant_2'} }
}
pub fn with_variant(v SpinnerVariant) SpinnerLabel {return SpinnerLabel{variant:v,frames:v.frames(),duration:v.duration()}}
pub fn new() SpinnerLabel {return with_variant(.dots)}
pub fn dots() SpinnerLabel {return with_variant(.dots)}
pub fn dots_variant() SpinnerLabel {return with_variant(.dots_variant)}
pub fn sand() SpinnerLabel {return with_variant(.sand)}
pub fn (s &SpinnerLabel) glyph(delta f64) string {
	i := int(math.round(delta*f64(s.frames.len)))%s.frames.len
	return s.frames[if i<0 {0} else {i}].clone()
}
// Each render also re-renders the views containing the spinner, so render only when
// the glyph changes. A shared clock lets spinners change, and render, together.
// Host schedules redraws on frame-step changes using duration and animation ID.
pub fn (s &SpinnerLabel) render(frame ui.Rect,elapsed_ms i64) ui.Element {
	delta:=f64(elapsed_ms%i64(s.duration))/f64(s.duration)
	return ui.label(s.variant.animation_id(),s.glyph(delta),frame,ui.TextStyle{size:s.size,color:s.color,bold:s.weight>=600,strikethrough:s.strikethrough,italic:s.italic,underline:s.underline,font_family:s.font_family.clone(),lines:1})
}
pub fn scope() string {return 'Loading'}
pub fn name() string {return 'Spinner Label'}
pub fn sort_name() string {return name()}
pub fn description() string {return 'A text-based loading indicator that animates through a sequence of unicode glyphs to show ongoing or indeterminate work.'}
pub fn preview(frame ui.Rect,elapsed_ms i64) ui.Element {
	mut children:=[]ui.Element{}
	for i,title in ['Default','Dots Variant','Sand Variant'] {
		s:=with_variant(SpinnerVariant(i))
		y:=f64(i)*44
		children << ui.label('',title,ui.rect(0,y,frame.width,20),ui.TextStyle{})
		children << s.render(ui.rect(0,y+20,40,24),elapsed_ms)
	}
	return ui.view('spinner-preview',frame,ui.BoxStyle{transparent:true},children)
}
