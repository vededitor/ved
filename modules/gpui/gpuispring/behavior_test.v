// vtest vflags: -ownership
module gpuispring

import math

fn near(a f32, b f32) bool { return math.abs(a - b) < 0.0002 }

fn test_analytic_steps_compose_in_all_damping_regimes() {
	for damping in [f32(3), 20, 40] {
		config := new_config(100, damping, 1)
		initial := SpringState{-1.2, 3.4}
		whole := config.step(initial, 2, 0.13)
		half := config.step(config.step(initial, 2, 0.065), 2, 0.065)
		assert near(whole.position, half.position)
		assert near(whole.velocity, half.velocity)
		zero := config.step(initial, 2, 0)
		assert near(zero.position, initial.position)
		assert near(zero.velocity, initial.velocity)
	}
}

fn test_ramp_steps_compose_without_stationary_target_lag() {
	for damping in [f32(3), 20, 40] {
		config := new_config(100, damping, 1)
		initial := SpringState{-0.2, 1.1}
		whole := config.step_ramp(initial, 1, 3, 0.2)
		first := config.step_ramp(initial, 1, 3, 0.1)
		second := config.step_ramp(first, 1.3, 3, 0.1)
		assert near(whole.position, second.position)
		assert near(whole.velocity, second.velocity)
	}
}

fn test_settling_envelopes_remain_below_threshold() {
	for damping in [f32(3), 20, 40] {
		config := new_config(100, damping, 1)
		initial := SpringState{-2, 5}
		duration := config.settle_time(initial, 1, 0.001)
		assert duration != max_duration()
		for index in 0 .. 50 {
			state := config.step(initial, 1, duration.as_secs_f32() + f32(index) / 100)
			assert config.is_settled(state, 1, 0.00101)
		}
	}
}

fn test_degenerate_settling_and_duration_limits() {
	undamped := new_config(100, 0, 1)
	assert undamped.settle_time(SpringState{}, 0, 0) == Duration{}
	assert undamped.settle_time(SpringState{}, 1, 0.001) == max_duration()
	assert new_config(100, 20, 1).settle_time(SpringState{}, 1, -1) == max_duration()
	assert duration_from_secs(-1) == Duration{}
	assert duration_from_secs(f32(math.inf(1))) == max_duration()
	assert duration_from_secs(1.5) == Duration{1, 500000000}
	assert !new_config(100, 20, 1).is_settled(SpringState{}, 0, -1)
}

fn test_phase_ranges_reversal_degeneracy_and_clamping() {
	phase := AnimationPhase{1.5}
	assert near(phase.interpolate_between(PhaseRange{1, 2}, f32(10), f32(20)), 15)
	assert near(phase.interpolate_between(PhaseRange{2, 1}, f32(10), f32(20)), 15)
	assert near(phase.interpolate(f32(0), f32(10)), 15)
	assert near(phase.interpolate_clamped(f32(0), f32(10)), 10)
	assert phase.clamp(PhaseRange{1, 0}) == AnimationPhase{1}
	assert near(AnimationPhase{1}.interpolate_between(PhaseRange{1, 1}, f32(3), f32(7)), 7)
	assert near(AnimationPhase{0}.interpolate_between(PhaseRange{1, 1}, f32(3), f32(7)), 3)
}

fn test_typed_interpolation_shortest_hue_route() {
	assert interpolate(Pixels{2}, Pixels{4}, 0.5) == Pixels{3}
	assert interpolate(Rems{2}, Rems{4}, 0.5) == Rems{3}
	rgba := interpolate(Rgba{0, 0.2, 0.4, 0.6}, Rgba{1, 0.8, 0.6, 1}, 0.5)
	assert near(rgba.r, 0.5) && near(rgba.g, 0.5) && near(rgba.b, 0.5) && near(rgba.a, 0.8)
	hsl := interpolate(Hsla{0.9, 0, 0, 1}, Hsla{0.1, 1, 1, 1}, 0.5)
	assert hsl.h < 0.0001 || hsl.h > 0.9999
	assert near(hsl.s, 0.5)
	truth := true
	assert resolve_bool(&truth, 1.25) == AnimationPhase{1.25}
	assert target_value(&Pixels{12}) == 12
}

fn test_animation_builder_transfers_target_and_options() {
	config := new_config(100, 20, 1)
	animation := new_animation(config).to(Pixels{10}).with_epsilon(0.2).playback(.paused).from(Pixels{3})
	assert animation.target == Pixels{10}
	assert animation.initial? == 3
	assert animation.epsilon == 0.2
	assert animation.playback_state == .paused
}

fn test_sampled_easing_preserves_endpoints_and_oscillation() {
	config := new_config(100, 3, 1)
	duration, easing := sampled_easing(config, 0.001)
	assert duration.as_secs_f32() > 0
	assert easing(-1) == 0 && easing(0) == 0
	assert easing(1) == 1 && easing(2) == 1
	assert near(easing(0.5), config.step(SpringState{}, 1, duration.as_secs_f32() * 0.5).position)
}

fn test_unconfigured_builder_options_and_explicit_cloning() {
	builder := new_animation(new_config(100, 20, 1)).with_epsilon(0.25).playback(.stopped)
	cloned_builder := builder.clone()
	first := builder.to(f32(2))
	second := cloned_builder.to(f32(4))
	cloned_animation := first.clone()
	assert first.epsilon == 0.25 && first.playback_state == .stopped
	assert second.epsilon == 0.25 && second.playback_state == .stopped
	assert cloned_animation.target == 2 && first.target == 2
}
