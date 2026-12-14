module svganimationexample

import math

fn test_animation_periods_and_easing() {
 rotation := transformation(.rotation,500)
 assert rotation.rotation_turns == 0.25
 assert transformation(.rotation,2500).rotation_turns == 0.25
 pulse := transformation(.pulse,875)
 assert math.abs(pulse.scale-1.484375) < 0.000001
 assert math.abs(pulse.alpha-0.3) < 0.000001
}

fn test_animation_arguments() {
 args := ['--rerender','--max-fps','30']
 mut state := from_args(&args)
 assert state.mode == .rerender
 assert state.max_fps == f64(30)
 state.toggle_mode()
 assert state.mode == .retained_scene
}
