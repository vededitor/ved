// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Exact source comment ledger; adapted comments live beside V logic.
module gpuigestures

// gestures.rs:L1:C001
// //! Touch gesture recognition vocabulary.

// gestures.rs:L2:C002
// //!

// gestures.rs:L3:C003
// //! GPUI recognizes gestures from raw [`TouchEvent`](crate::TouchEvent)s using

// gestures.rs:L4:C004
// //! a portable recognizer. Taps synthesize mouse presses and releases so

// gestures.rs:L5:C005
// //! existing click listeners and text selection work on mobile. Pans produce

// gestures.rs:L6:C006
// //! [`ScrollEvent`](crate::ScrollEvent)s, including post-release

// gestures.rs:L7:C007
// //! momentum. Long presses and touch drags can be claimed by element listeners.

// gestures.rs:L43:C008
// /// Tracks the dominant axis across the events in a scroll gesture.

// gestures.rs:L51:C009
// /// Filters the given delta to the dominant axis of the current scroll gesture.

// gestures.rs:L52:C010
// ///

// gestures.rs:L53:C011
// /// Gestures are delimited by their touch phase when available, with a timeout

// gestures.rs:L54:C012
// /// fallback for platforms that only emit [`TouchPhase::Moved`].

// gestures.rs:L106:C013
// /// Feel constants consumed by gesture recognizers. Provided on a best-effort

// gestures.rs:L107:C014
// /// basis, depending on each platform's support, defaulting to GPUI's own

// gestures.rs:L108:C015
// /// (iOS flavored) values

// gestures.rs:L111:C016
// /// Distance a touch may travel before it stops being a potential tap and

// gestures.rs:L112:C017
// /// becomes a pan/drag.

// gestures.rs:L114:C018
// /// Maximum interval between taps for them to accumulate a tap count.

// gestures.rs:L116:C019
// /// Maximum distance between taps for them to accumulate a tap count.

// gestures.rs:L118:C020
// /// How long a touch must remain within [`Self::touch_slop`] to be

// gestures.rs:L119:C021
// /// recognized as a long press.

// gestures.rs:L121:C022
// /// How scroll momentum decelerates after a fling.

// gestures.rs:L123:C023
// /// Minimum release velocity, in pixels per second, required to start

// gestures.rs:L124:C024
// /// scroll momentum.

// gestures.rs:L141:C025
// /// How free scrolling decelerates after a fling.

// gestures.rs:L142:C026
// ///

// gestures.rs:L143:C027
// /// This models deceleration only. Boundary behavior — bouncing, edge glow,

// gestures.rs:L144:C028
// /// clamping — is the scroll container's policy: the container is the one that

// gestures.rs:L145:C029
// /// knows its extents.

// gestures.rs:L148:C030
// /// Exponential velocity decay, the `UIScrollView` model:

// gestures.rs:L149:C031
// /// `velocity(t) = v₀ · decay_per_msᵐˢ`.

// gestures.rs:L151:C032
// /// Per-millisecond velocity decay factor. `UIScrollView`'s normal

// gestures.rs:L152:C033
// /// deceleration rate is `0.998`.

// gestures.rs:L155:C034
// /// The friction spline of Android's `OverScroller`: fling duration and

// gestures.rs:L156:C035
// /// distance follow a logarithmic deceleration law, and progress along

// gestures.rs:L157:C036
// /// the fling follows a cubic-Bezier ease-out curve. Transcribed from

// gestures.rs:L158:C037
// /// AOSP's `SplineOverScroller` (Apache-2.0).

// gestures.rs:L160:C038
// /// The scroll friction coefficient;

// gestures.rs:L161:C039
// /// `ViewConfiguration.getScrollFriction()` is `0.015` on Android.

// gestures.rs:L163:C040
// /// Pixels per physical inch of the display, in the coordinate space

// gestures.rs:L164:C041
// /// the fling runs in. Android folds display density into its

// gestures.rs:L165:C042
// /// deceleration coefficient, so the same finger speed flings

// gestures.rs:L166:C043
// /// further in pixels on a denser screen.

// gestures.rs:L172:C044
// /// iOS scroll feel: `UIScrollView`'s normal deceleration rate.

// gestures.rs:L179:C045
// /// Android scroll feel: `OverScroller` with stock friction, at Android's

// gestures.rs:L180:C046
// /// nominal density of 160 density-independent pixels per inch — the

// gestures.rs:L181:C047
// /// right pairing when fling distances are in logical pixels. Platforms

// gestures.rs:L182:C048
// /// that fling in physical pixels, or know the display's true density in

// gestures.rs:L183:C049
// /// their logical space, should construct

// gestures.rs:L184:C050
// /// [`ScrollPhysics::FrictionSpline`] directly.

// gestures.rs:L192:C051
// /// How long a fling released at `speed` pixels per second coasts before

// gestures.rs:L193:C052
// /// it stops.

// gestures.rs:L217:C053
// /// Distance traveled `elapsed` into a fling released at `speed` pixels

// gestures.rs:L218:C054
// /// per second, in pixels along the fling direction. Evaluated in closed

// gestures.rs:L219:C055
// /// form so the trajectory is independent of tick timing.

// gestures.rs:L228:C056
// // ∫₀ᵗ v₀·kᵐˢ dms, with speed converted to pixels per

// gestures.rs:L229:C057
// // millisecond.

// gestures.rs:L249:C058
// /// The fling model of Android's `OverScroller.SplineOverScroller`,

// gestures.rs:L250:C059
// /// transcribed from AOSP (Apache-2.0). `SPLINE_TIME`, which AOSP uses for

// gestures.rs:L251:C060
// /// programmatic scroll animations rather than flings, is intentionally not

// gestures.rs:L252:C061
// /// transcribed.

// gestures.rs:L263:C062
// /// Android's `DECELERATION_RATE`: `ln(0.78) / ln(0.9)`.

// gestures.rs:L268:C063
// /// `SPLINE_POSITION` from AOSP's static initializer: fractional fling

// gestures.rs:L269:C064
// /// distance sampled at 100 evenly spaced fractions of the fling

// gestures.rs:L270:C065
// /// duration, from a cubic Bezier with control points shaped by

// gestures.rs:L271:C066
// /// `INFLEXION` and the start/end tensions.

// gestures.rs:L297:C067
// /// `SensorManager.GRAVITY_EARTH · 39.37 in/m · ppi · 0.84`, AOSP's

// gestures.rs:L298:C068
// /// `mPhysicalCoeff`: gravity expressed in pixels, times an empirical

// gestures.rs:L299:C069
// /// "look and feel" tuning factor.

// gestures.rs:L304:C070
// /// AOSP's `getSplineDeceleration`.

// gestures.rs:L311:C071
// /// Fraction of the total fling distance covered at fraction `time` of

// gestures.rs:L312:C072
// /// the fling duration: table lookup plus linear interpolation, as in

// gestures.rs:L313:C073
// /// `SplineOverScroller.update`.

// gestures.rs:L343:C074
// /// The set of gesture kinds that participate in recognition.

// gestures.rs:L344:C075
// ///

// gestures.rs:L345:C076
// /// Used by [`PlatformGestures::native_recognizers`] to declare which gestures

// gestures.rs:L346:C077
// /// the platform recognizes natively rather than leaving to gpui core's

// gestures.rs:L347:C078
// /// portable recognizers.

// gestures.rs:L350:C079
// /// Tap (and multi-tap), synthesized as mouse presses by the portable recognizer.

// gestures.rs:L352:C080
// /// Long press, surfaced as [`LongPressEvent`].

// gestures.rs:L354:C081
// /// Pan/scroll (including fling momentum), surfaced as

// gestures.rs:L355:C082
// /// [`ScrollEvent`](crate::ScrollEvent)s.

// gestures.rs:L357:C083
// /// Pinch to zoom, surfaced as [`PinchEvent`](crate::PinchEvent)s.

// gestures.rs:L362:C084
// /// No gestures; gpui core's portable recognizers handle everything.

// gestures.rs:L370:C085
// /// All gesture kinds.

// gestures.rs:L379:C086
// /// A direct touch drag claimed by an element before touch input becomes a tap,

// gestures.rs:L380:C087
// /// long press, or scrolling gesture.

// gestures.rs:L383:C088
// /// The phase of the touch drag.

// gestures.rs:L385:C089
// /// The position where the touch started.

// gestures.rs:L387:C090
// /// The touch's current position.

// gestures.rs:L400:C091
// /// A back-navigation gesture, such as the iOS swipe from the leading screen

// gestures.rs:L401:C092
// /// edge.

// gestures.rs:L402:C093
// ///

// gestures.rs:L403:C094
// /// Elements receive it through

// gestures.rs:L404:C095
// /// [`InteractiveElement::on_back_gesture`](crate::InteractiveElement::on_back_gesture).

// gestures.rs:L405:C096
// /// The innermost element under [`Self::start_position`] claims the whole

// gestures.rs:L406:C097
// /// gesture when it starts; the platform cancels the gesture if no element does.

// gestures.rs:L407:C098
// /// Every phase is delivered at the start position, so the claiming element

// gestures.rs:L408:C099
// /// should stay in place while it animates its contents.

// gestures.rs:L411:C100
// /// The phase of the gesture.

// gestures.rs:L413:C101
// /// Where the gesture started.

// gestures.rs:L415:C102
// /// How far the gesture has travelled toward going back, from 0 to 1.

// gestures.rs:L419:C103
// /// The phase of a [`BackGestureEvent`].

// gestures.rs:L422:C104
// /// The gesture began. Claiming it here routes the remaining phases to the

// gestures.rs:L423:C105
// /// same element.

// gestures.rs:L426:C106
// /// The gesture moved; [`BackGestureEvent::progress`] changed.

// gestures.rs:L428:C107
// /// The gesture ended and the platform decided to go back.

// gestures.rs:L430:C108
// /// The gesture ended without going back.

// gestures.rs:L443:C109
// /// A phased long-press gesture recognized from a touch.

// gestures.rs:L446:C110
// /// The phase of the long press.

// gestures.rs:L448:C111
// /// The position where the touch started.

// gestures.rs:L450:C112
// /// The touch's current position.

// gestures.rs:L473:C113
// /// Platform gesture recognition services.

// gestures.rs:L474:C114
// ///

// gestures.rs:L475:C115
// /// If your mobile platform supports native gesture recognition, use this

// gestures.rs:L476:C116
// /// to share it with GPUI.

// gestures.rs:L478:C117
// /// Feel constants for the portable recognizers on this platform.

// gestures.rs:L483:C118
// /// The gesture kinds this platform recognizes natively.

// gestures.rs:L489:C119
// /// A no-op [`PlatformGestures`] implementation: no native recognizers and

// gestures.rs:L490:C120
// /// default tuning. Suitable for desktop platforms and tests.

// gestures.rs:L495:C121
// /// Ceiling on recognized fling velocity, in pixels per second (matches

// gestures.rs:L496:C122
// /// Flutter's `kMaxFlingVelocity`).

// gestures.rs:L499:C123
// /// Momentum below this speed, in pixels per second, is imperceptible. The

// gestures.rs:L500:C124
// /// exponential model, which never mathematically stops, treats reaching this

// gestures.rs:L501:C125
// /// speed as the end of the fling. (The friction spline has a finite duration

// gestures.rs:L502:C126
// /// of its own.)

// gestures.rs:L505:C127
// /// How far back the release-velocity estimate looks. Samples older than this

// gestures.rs:L506:C128
// /// reflect an earlier part of the gesture, not the speed at release.

// gestures.rs:L509:C129
// /// A pause between samples longer than this means the finger stopped:

// gestures.rs:L510:C130
// /// anything before the pause describes an earlier motion, not the release

// gestures.rs:L511:C131
// /// (Flutter's `kAssumePointerMoveStoppedMilliseconds`). Touch hardware

// gestures.rs:L512:C132
// /// reports movement every 8–16ms while the finger is in motion.

// gestures.rs:L517:C133
// /// The portable recognizer behind raw touch input: it watches the

// gestures.rs:L518:C134
// /// [`TouchEvent`] stream for one touch at a time and resolves it into either

// gestures.rs:L519:C135
// /// a tap or a pan, following the competition model described in the module

// gestures.rs:L520:C136
// /// docs. Pans continue into post-release momentum when the touch lifts at

// gestures.rs:L521:C137
// /// speed; the window drives that phase through [`Self::tick_momentum`].

// gestures.rs:L522:C138
// ///

// gestures.rs:L523:C139
// /// Taps are currently surfaced as synthesized mouse presses rather than

// gestures.rs:L524:C140
// /// [`ClickEvent::Touch`](crate::ClickEvent), which keeps every existing

// gestures.rs:L525:C141
// /// mouse-driven behavior (click listeners, caret placement, double-tap

// gestures.rs:L526:C142
// /// selection) working before elements grow a direct tap-delivery path.

// gestures.rs:L527:C143
// /// Pinch recognition is not implemented yet, and additional touches are ignored

// gestures.rs:L528:C144
// /// while one is being recognized.

// gestures.rs:L536:C145
// /// A semantic event recognized from raw touches, ready to dispatch through

// gestures.rs:L537:C146
// /// the window's existing input paths.

// gestures.rs:L540:C147
// /// One step of a pan (or of its post-release momentum), delivered to

// gestures.rs:L541:C148
// /// scroll listeners at the pan's starting position.

// gestures.rs:L543:C149
// /// A recognized tap, delivered as a synthesized mouse press and release.

// gestures.rs:L554:C150
// /// The touch is still within `touch_slop` of where it started: it can

// gestures.rs:L555:C151
// /// still resolve into either a tap or a pan.

// gestures.rs:L562:C152
// /// The touch exceeded `touch_slop`: it is a pan until it ends, and its

// gestures.rs:L563:C153
// /// movement flows out as scroll events.

// gestures.rs:L568:C154
// /// The touch caught a fling: it is a pan from its first pixel, and can

// gestures.rs:L569:C155
// /// never be a tap, but its axis is its own — decided by its first

// gestures.rs:L570:C156
// /// movement, not inherited from the fling it stopped.

// gestures.rs:L579:C157
// /// The latest raw position reported for this touch.

// gestures.rs:L581:C158
// /// The position pan output has scrolled to so far. While panning this

// gestures.rs:L582:C159
// /// may run ahead of the raw touch by the event's predicted position;

// gestures.rs:L583:C160
// /// the release event targets the raw position again, so the total

// gestures.rs:L584:C161
// /// scrolled distance always converges to the finger's actual travel.

// gestures.rs:L586:C162
// /// Retained across stationary samples so prediction corrections cannot

// gestures.rs:L587:C163
// /// reverse a pan when integer browser coordinates repeat.

// gestures.rs:L598:C164
// /// One fling in progress. The trajectory is a closed-form curve of elapsed

// gestures.rs:L599:C165
// /// time — each tick evaluates it and emits the increment — so the fling is

// gestures.rs:L600:C166
// /// exactly frame-rate independent: a stalled frame simply resumes further

// gestures.rs:L601:C167
// /// along the same curve.

// gestures.rs:L603:C168
// /// Where the pan started; synthesized scroll events keep hit-testing

// gestures.rs:L604:C169
// /// there so momentum stays with the container the gesture began on.

// gestures.rs:L606:C170
// /// Unit vector of the release velocity.

// gestures.rs:L608:C171
// /// Release speed in pixels per second.

// gestures.rs:L612:C172
// /// Distance already emitted along `direction`, in pixels.

// gestures.rs:L663:C173
// // A touch that catches a fling is a drag from the

// gestures.rs:L664:C174
// // first pixel: waiting out the slop would freeze the

// gestures.rs:L665:C175
// // content mid-scroll and then jump. It can also never

// gestures.rs:L666:C176
// // be a tap; releasing it just leaves the content

// gestures.rs:L667:C177
// // stopped, as on Android and iOS. Which way it pans

// gestures.rs:L668:C178
// // is its own to decide: a finger that stops a

// gestures.rs:L669:C179
// // sideways fling and moves up scrolls up.

// gestures.rs:L697:C180
// // Carry the full movement so far into the first scroll

// gestures.rs:L698:C181
// // step: the content catches up to the finger instead

// gestures.rs:L699:C182
// // of losing the slop distance.

// gestures.rs:L732:C183
// // The first movement picks the axis; from here on this

// gestures.rs:L733:C184
// // is an ordinary pan, so let the pan arm emit it.

// gestures.rs:L750:C185
// // Prediction error must not reverse content while the raw

// gestures.rs:L751:C186
// // touch still advances. Fall back to the raw position so a

// gestures.rs:L752:C187
// // real finger reversal remains responsive.

// gestures.rs:L824:C188
// // Never moved: the content it stopped stays where it is.

// gestures.rs:L832:C189
// // The release deliberately contributes no velocity

// gestures.rs:L833:C190
// // sample: it usually repeats the last movement's position

// gestures.rs:L834:C191
// // with a later timestamp, which would dilute the

// gestures.rs:L835:C192
// // estimate. But a release long after the last movement

// gestures.rs:L836:C193
// // means the finger had already stopped, so nothing

// gestures.rs:L837:C194
// // flings.

// gestures.rs:L864:C195
// // Prediction may have left the content ahead of

// gestures.rs:L865:C196
// // the raw release position. Emitting that

// gestures.rs:L866:C197
// // correction here would visibly snap the content

// gestures.rs:L867:C198
// // backwards just as the fling launches, so fold

// gestures.rs:L868:C199
// // it into the fling instead: start the curve

// gestures.rs:L869:C200
// // already advanced by the overshoot, keeping the

// gestures.rs:L870:C201
// // total travel exact while staying monotonic.

// gestures.rs:L1030:C202
// /// Advances post-fling momentum by one frame, returning the scroll step

// gestures.rs:L1031:C203
// /// to dispatch, or `None` when no momentum is in progress. The final step

// gestures.rs:L1032:C204
// /// carries [`TouchPhase::Ended`] to close the synthetic scroll stream.

// gestures.rs:L1044:C205
// // Prediction overshoot can start momentum ahead of its curve. Hold

// gestures.rs:L1045:C206
// // that position until the curve catches up instead of stepping back.

// gestures.rs:L1084:C207
// /// Estimates the velocity a touch had at its newest sample.

// gestures.rs:L1102:C208
// /// The velocity at the newest sample, in pixels per second.

// gestures.rs:L1103:C209
// ///

// gestures.rs:L1104:C210
// /// Fits a second-degree polynomial by least squares over the trailing

// gestures.rs:L1105:C211
// /// [`VELOCITY_WINDOW`] and takes its derivative at the newest sample,

// gestures.rs:L1106:C212
// /// like Flutter's `VelocityTracker` and Android's `lsq2` strategy. An

// gestures.rs:L1107:C213
// /// endpoint difference over the same window would report the window's

// gestures.rs:L1108:C214
// /// *average* speed, which for a flick — still accelerating at lift-off —

// gestures.rs:L1109:C215
// /// is roughly half the speed the finger actually had at release.

// gestures.rs:L1153:C216
// /// Least-squares fit of `value = a0 + a1·t + a2·t²` returning `a1`: the

// gestures.rs:L1154:C217
// /// fitted curve's velocity at `t = 0`, which callers place at the newest

// gestures.rs:L1155:C218
// /// sample. `None` when the samples are too degenerate to fit (all

// gestures.rs:L1156:C219
// /// simultaneous, for example).

// gestures.rs:L1171:C220
// // Cramer's rule on the 3×3 normal equations, solved for the linear

// gestures.rs:L1172:C221
// // coefficient only.
