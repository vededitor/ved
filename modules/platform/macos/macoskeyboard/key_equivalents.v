// SPDX-License-Identifier: Apache-2.0
module macoskeyboard

// All 59 source layouts and 1,282 pairs, in the source mapping direction.
pub fn key_equivalents(layout_id &string) ?KeyEquivalents {
	match *layout_id {
		'com.apple.keylayout.ABC-AZERTY' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(37)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(46):  rune(59)
					rune(47):  rune(58)
					rune(48):  rune(224)
					rune(49):  rune(38)
					rune(50):  rune(233)
					rune(51):  rune(34)
					rune(52):  rune(39)
					rune(53):  rune(40)
					rune(54):  rune(167)
					rune(55):  rune(232)
					rune(56):  rune(33)
					rune(57):  rune(231)
					rune(58):  rune(176)
					rune(59):  rune(41)
					rune(60):  rune(46)
					rune(62):  rune(47)
					rune(64):  rune(50)
					rune(91):  rune(94)
					rune(39):  rune(249)
					rune(92):  rune(96)
					rune(93):  rune(36)
					rune(94):  rune(54)
					rune(96):  rune(60)
					rune(123): rune(168)
					rune(124): rune(163)
					rune(125): rune(42)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.ABC-QWERTZ' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(96)
					rune(35):  rune(167)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(223)
					rune(58):  rune(220)
					rune(59):  rune(252)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(180)
					rune(92):  rune(35)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(39)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Albanian' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(39)
					rune(58):  rune(199)
					rune(59):  rune(231)
					rune(60):  rune(59)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(39):  rune(64)
					rune(92):  rune(235)
					rune(96):  rune(60)
					rune(124): rune(203)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Austrian' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(96)
					rune(35):  rune(167)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(223)
					rune(58):  rune(220)
					rune(59):  rune(252)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(180)
					rune(92):  rune(35)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(39)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Azeri' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(399)
					rune(44):  rune(231)
					rune(46):  rune(351)
					rune(47):  rune(46)
					rune(58):  rune(73)
					rune(59):  rune(305)
					rune(60):  rune(199)
					rune(62):  rune(350)
					rune(63):  rune(44)
					rune(87):  rune(220)
					rune(91):  rune(246)
					rune(39):  rune(601)
					rune(93):  rune(287)
					rune(119): rune(252)
					rune(123): rune(214)
					rune(124): rune(47)
					rune(125): rune(286)
				}
			}
		}
		'com.apple.keylayout.Belgian' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(37)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(46):  rune(59)
					rune(47):  rune(58)
					rune(48):  rune(224)
					rune(49):  rune(38)
					rune(50):  rune(233)
					rune(51):  rune(34)
					rune(52):  rune(39)
					rune(53):  rune(40)
					rune(54):  rune(167)
					rune(55):  rune(232)
					rune(56):  rune(33)
					rune(57):  rune(231)
					rune(58):  rune(176)
					rune(59):  rune(41)
					rune(60):  rune(46)
					rune(62):  rune(47)
					rune(64):  rune(50)
					rune(91):  rune(94)
					rune(39):  rune(249)
					rune(92):  rune(96)
					rune(93):  rune(36)
					rune(94):  rune(54)
					rune(96):  rune(60)
					rune(123): rune(168)
					rune(124): rune(163)
					rune(125): rune(42)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Brazilian-ABNT2' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(96)
					rune(47):  rune(231)
					rune(63):  rune(199)
					rune(39):  rune(180)
					rune(92):  rune(126)
					rune(94):  rune(168)
					rune(96):  rune(39)
					rune(124): rune(94)
					rune(126): rune(34)
				}
			}
		}
		'com.apple.keylayout.Brazilian-Pro' {
			return KeyEquivalents{
				values: {
					rune(94):  rune(710)
					rune(126): rune(732)
				}
			}
		}
		'com.apple.keylayout.British' {
			return KeyEquivalents{
				values: {
					rune(35): rune(163)
				}
			}
		}
		'com.apple.keylayout.Canadian-CSA' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(200)
					rune(47):  rune(233)
					rune(60):  rune(39)
					rune(62):  rune(34)
					rune(63):  rune(201)
					rune(91):  rune(94)
					rune(39):  rune(232)
					rune(92):  rune(224)
					rune(93):  rune(231)
					rune(96):  rune(249)
					rune(123): rune(168)
					rune(124): rune(192)
					rune(125): rune(199)
					rune(126): rune(217)
				}
			}
		}
		'com.apple.keylayout.Croatian' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(262)
					rune(38):  rune(39)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(58):  rune(268)
					rune(59):  rune(269)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(353)
					rune(39):  rune(263)
					rune(92):  rune(382)
					rune(93):  rune(273)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(352)
					rune(124): rune(381)
					rune(125): rune(272)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Croatian-PC' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(262)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(39)
					rune(58):  rune(268)
					rune(59):  rune(269)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(353)
					rune(39):  rune(263)
					rune(92):  rune(382)
					rune(93):  rune(273)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(352)
					rune(124): rune(381)
					rune(125): rune(272)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Czech' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(33)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(43):  rune(37)
					rune(47):  rune(39)
					rune(48):  rune(233)
					rune(49):  rune(43)
					rune(50):  rune(283)
					rune(51):  rune(353)
					rune(52):  rune(269)
					rune(53):  rune(345)
					rune(54):  rune(382)
					rune(55):  rune(253)
					rune(56):  rune(225)
					rune(57):  rune(237)
					rune(58):  rune(34)
					rune(59):  rune(367)
					rune(60):  rune(63)
					rune(62):  rune(58)
					rune(63):  rune(711)
					rune(64):  rune(50)
					rune(91):  rune(250)
					rune(39):  rune(167)
					rune(93):  rune(41)
					rune(94):  rune(54)
					rune(96):  rune(168)
					rune(123): rune(218)
					rune(125): rune(40)
					rune(126): rune(96)
				}
			}
		}
		'com.apple.keylayout.Czech-QWERTY' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(33)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(43):  rune(37)
					rune(47):  rune(39)
					rune(48):  rune(233)
					rune(49):  rune(43)
					rune(50):  rune(283)
					rune(51):  rune(353)
					rune(52):  rune(269)
					rune(53):  rune(345)
					rune(54):  rune(382)
					rune(55):  rune(253)
					rune(56):  rune(225)
					rune(57):  rune(237)
					rune(58):  rune(34)
					rune(59):  rune(367)
					rune(60):  rune(63)
					rune(62):  rune(58)
					rune(63):  rune(711)
					rune(64):  rune(50)
					rune(91):  rune(250)
					rune(39):  rune(167)
					rune(93):  rune(41)
					rune(94):  rune(54)
					rune(96):  rune(168)
					rune(123): rune(218)
					rune(125): rune(40)
					rune(126): rune(96)
				}
			}
		}
		'com.apple.keylayout.Danish' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(36):  rune(8364)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(230)
					rune(39):  rune(168)
					rune(92):  rune(39)
					rune(93):  rune(248)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(198)
					rune(124): rune(42)
					rune(125): rune(216)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Faroese' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(216)
					rune(36):  rune(8364)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(198)
					rune(59):  rune(230)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(229)
					rune(39):  rune(248)
					rune(92):  rune(39)
					rune(93):  rune(240)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(197)
					rune(124): rune(42)
					rune(125): rune(208)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Finnish' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(36):  rune(8364)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(168)
					rune(92):  rune(39)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(42)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.FinnishExtended' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(710)
					rune(36):  rune(8364)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(168)
					rune(92):  rune(39)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(42)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.FinnishSami-PC' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(710)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(168)
					rune(92):  rune(64)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(42)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.French' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(37)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(46):  rune(59)
					rune(47):  rune(58)
					rune(48):  rune(224)
					rune(49):  rune(38)
					rune(50):  rune(233)
					rune(51):  rune(34)
					rune(52):  rune(39)
					rune(53):  rune(40)
					rune(54):  rune(167)
					rune(55):  rune(232)
					rune(56):  rune(33)
					rune(57):  rune(231)
					rune(58):  rune(176)
					rune(59):  rune(41)
					rune(60):  rune(46)
					rune(62):  rune(47)
					rune(64):  rune(50)
					rune(91):  rune(94)
					rune(39):  rune(249)
					rune(92):  rune(96)
					rune(93):  rune(36)
					rune(94):  rune(54)
					rune(96):  rune(60)
					rune(123): rune(168)
					rune(124): rune(163)
					rune(125): rune(42)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.French-PC' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(37)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(45):  rune(41)
					rune(46):  rune(59)
					rune(47):  rune(58)
					rune(48):  rune(224)
					rune(49):  rune(38)
					rune(50):  rune(233)
					rune(51):  rune(34)
					rune(52):  rune(39)
					rune(53):  rune(40)
					rune(54):  rune(45)
					rune(55):  rune(232)
					rune(56):  rune(95)
					rune(57):  rune(231)
					rune(58):  rune(167)
					rune(59):  rune(33)
					rune(60):  rune(46)
					rune(62):  rune(47)
					rune(64):  rune(50)
					rune(91):  rune(94)
					rune(39):  rune(249)
					rune(92):  rune(42)
					rune(93):  rune(36)
					rune(94):  rune(54)
					rune(95):  rune(176)
					rune(96):  rune(60)
					rune(123): rune(168)
					rune(124): rune(956)
					rune(125): rune(163)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.French-numerical' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(37)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(46):  rune(59)
					rune(47):  rune(58)
					rune(48):  rune(224)
					rune(49):  rune(38)
					rune(50):  rune(233)
					rune(51):  rune(34)
					rune(52):  rune(39)
					rune(53):  rune(40)
					rune(54):  rune(167)
					rune(55):  rune(232)
					rune(56):  rune(33)
					rune(57):  rune(231)
					rune(58):  rune(176)
					rune(59):  rune(41)
					rune(60):  rune(46)
					rune(62):  rune(47)
					rune(64):  rune(50)
					rune(91):  rune(94)
					rune(39):  rune(249)
					rune(92):  rune(96)
					rune(93):  rune(36)
					rune(94):  rune(54)
					rune(96):  rune(60)
					rune(123): rune(168)
					rune(124): rune(163)
					rune(125): rune(42)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.German' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(96)
					rune(35):  rune(167)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(223)
					rune(58):  rune(220)
					rune(59):  rune(252)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(180)
					rune(92):  rune(35)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(39)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.German-DIN-2137' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(96)
					rune(35):  rune(167)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(223)
					rune(58):  rune(220)
					rune(59):  rune(252)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(180)
					rune(92):  rune(35)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(39)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Hawaiian' {
			return KeyEquivalents{
				values: {
					rune(39): rune(699)
				}
			}
		}
		'com.apple.keylayout.Hungarian' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(39)
					rune(34):  rune(193)
					rune(35):  rune(43)
					rune(36):  rune(33)
					rune(38):  rune(61)
					rune(40):  rune(41)
					rune(41):  rune(214)
					rune(42):  rune(40)
					rune(43):  rune(211)
					rune(47):  rune(252)
					rune(48):  rune(246)
					rune(58):  rune(201)
					rune(59):  rune(233)
					rune(60):  rune(220)
					rune(61):  rune(243)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(337)
					rune(39):  rune(225)
					rune(92):  rune(369)
					rune(93):  rune(250)
					rune(94):  rune(47)
					rune(96):  rune(237)
					rune(123): rune(336)
					rune(124): rune(368)
					rune(125): rune(218)
					rune(126): rune(205)
				}
			}
		}
		'com.apple.keylayout.Hungarian-QWERTY' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(39)
					rune(34):  rune(193)
					rune(35):  rune(43)
					rune(36):  rune(33)
					rune(38):  rune(61)
					rune(40):  rune(41)
					rune(41):  rune(214)
					rune(42):  rune(40)
					rune(43):  rune(211)
					rune(47):  rune(252)
					rune(48):  rune(246)
					rune(58):  rune(201)
					rune(59):  rune(233)
					rune(60):  rune(220)
					rune(61):  rune(243)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(337)
					rune(39):  rune(225)
					rune(92):  rune(369)
					rune(93):  rune(250)
					rune(94):  rune(47)
					rune(96):  rune(237)
					rune(123): rune(336)
					rune(124): rune(368)
					rune(125): rune(218)
					rune(126): rune(205)
				}
			}
		}
		'com.apple.keylayout.Icelandic' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(214)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(39)
					rune(58):  rune(208)
					rune(59):  rune(240)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(230)
					rune(39):  rune(246)
					rune(92):  rune(254)
					rune(93):  rune(180)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(198)
					rune(124): rune(222)
					rune(125): rune(180)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Irish' {
			return KeyEquivalents{
				values: {
					rune(35): rune(163)
				}
			}
		}
		'com.apple.keylayout.IrishExtended' {
			return KeyEquivalents{
				values: {
					rune(35): rune(163)
				}
			}
		}
		'com.apple.keylayout.Italian' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(37)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(44):  rune(59)
					rune(46):  rune(58)
					rune(47):  rune(44)
					rune(48):  rune(233)
					rune(49):  rune(38)
					rune(50):  rune(34)
					rune(51):  rune(39)
					rune(52):  rune(40)
					rune(53):  rune(231)
					rune(54):  rune(232)
					rune(55):  rune(41)
					rune(56):  rune(163)
					rune(57):  rune(224)
					rune(58):  rune(33)
					rune(59):  rune(242)
					rune(60):  rune(46)
					rune(62):  rune(47)
					rune(64):  rune(50)
					rune(91):  rune(236)
					rune(39):  rune(249)
					rune(92):  rune(167)
					rune(93):  rune(36)
					rune(94):  rune(54)
					rune(96):  rune(60)
					rune(123): rune(94)
					rune(124): rune(176)
					rune(125): rune(42)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Italian-Pro' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(35):  rune(163)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(39)
					rune(58):  rune(233)
					rune(59):  rune(232)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(242)
					rune(39):  rune(236)
					rune(92):  rune(249)
					rune(93):  rune(224)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(231)
					rune(124): rune(167)
					rune(125): rune(176)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.LatinAmerican' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(168)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(39)
					rune(58):  rune(209)
					rune(59):  rune(241)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(123)
					rune(39):  rune(180)
					rune(92):  rune(191)
					rune(93):  rune(125)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(91)
					rune(124): rune(161)
					rune(125): rune(93)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Lithuanian' {
			return KeyEquivalents{
				values: {
					rune(33): rune(260)
					rune(35): rune(280)
					rune(36): rune(278)
					rune(37): rune(302)
					rune(38): rune(370)
					rune(42): rune(362)
					rune(43): rune(381)
					rune(49): rune(261)
					rune(50): rune(269)
					rune(51): rune(281)
					rune(52): rune(279)
					rune(53): rune(303)
					rune(54): rune(353)
					rune(55): rune(371)
					rune(56): rune(363)
					rune(61): rune(382)
					rune(64): rune(268)
					rune(94): rune(352)
				}
			}
		}
		'com.apple.keylayout.Maltese' {
			return KeyEquivalents{
				values: {
					rune(35):  rune(163)
					rune(91):  rune(289)
					rune(93):  rune(295)
					rune(96):  rune(380)
					rune(123): rune(288)
					rune(125): rune(294)
					rune(126): rune(379)
				}
			}
		}
		'com.apple.keylayout.NorthernSami' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(330)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(81):  rune(193)
					rune(87):  rune(352)
					rune(88):  rune(268)
					rune(91):  rune(248)
					rune(39):  rune(331)
					rune(92):  rune(273)
					rune(93):  rune(230)
					rune(94):  rune(38)
					rune(96):  rune(382)
					rune(113): rune(225)
					rune(119): rune(353)
					rune(120): rune(269)
					rune(123): rune(216)
					rune(124): rune(272)
					rune(125): rune(198)
					rune(126): rune(381)
				}
			}
		}
		'com.apple.keylayout.Norwegian' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(248)
					rune(39):  rune(168)
					rune(92):  rune(64)
					rune(93):  rune(230)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(216)
					rune(124): rune(42)
					rune(125): rune(198)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.NorwegianExtended' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(710)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(248)
					rune(92):  rune(64)
					rune(93):  rune(230)
					rune(96):  rune(60)
					rune(125): rune(198)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.NorwegianSami-PC' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(710)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(248)
					rune(39):  rune(168)
					rune(92):  rune(64)
					rune(93):  rune(230)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(216)
					rune(124): rune(42)
					rune(125): rune(198)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Polish' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(167)
					rune(34):  rune(281)
					rune(35):  rune(33)
					rune(36):  rune(63)
					rune(37):  rune(43)
					rune(38):  rune(58)
					rune(40):  rune(47)
					rune(41):  rune(34)
					rune(42):  rune(95)
					rune(43):  rune(93)
					rune(44):  rune(46)
					rune(46):  rune(44)
					rune(47):  rune(380)
					rune(58):  rune(321)
					rune(59):  rune(322)
					rune(60):  rune(347)
					rune(61):  rune(91)
					rune(62):  rune(324)
					rune(63):  rune(379)
					rune(64):  rune(37)
					rune(91):  rune(243)
					rune(39):  rune(261)
					rune(92):  rune(59)
					rune(93):  rune(40)
					rune(94):  rune(61)
					rune(95):  rune(263)
					rune(96):  rune(60)
					rune(123): rune(378)
					rune(124): rune(36)
					rune(125): rune(41)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Portuguese' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(96)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(39)
					rune(58):  rune(170)
					rune(59):  rune(186)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(231)
					rune(39):  rune(180)
					rune(93):  rune(126)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(199)
					rune(125): rune(94)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Sami-PC' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(330)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(81):  rune(193)
					rune(87):  rune(352)
					rune(88):  rune(268)
					rune(91):  rune(248)
					rune(39):  rune(331)
					rune(92):  rune(273)
					rune(93):  rune(230)
					rune(94):  rune(38)
					rune(96):  rune(382)
					rune(113): rune(225)
					rune(119): rune(353)
					rune(120): rune(269)
					rune(123): rune(216)
					rune(124): rune(272)
					rune(125): rune(198)
					rune(126): rune(381)
				}
			}
		}
		'com.apple.keylayout.Serbian-Latin' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(262)
					rune(38):  rune(39)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(58):  rune(268)
					rune(59):  rune(269)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(353)
					rune(39):  rune(263)
					rune(92):  rune(382)
					rune(93):  rune(273)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(352)
					rune(124): rune(381)
					rune(125): rune(272)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Slovak' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(33)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(43):  rune(37)
					rune(47):  rune(39)
					rune(48):  rune(233)
					rune(49):  rune(43)
					rune(50):  rune(318)
					rune(51):  rune(353)
					rune(52):  rune(269)
					rune(53):  rune(357)
					rune(54):  rune(382)
					rune(55):  rune(253)
					rune(56):  rune(225)
					rune(57):  rune(237)
					rune(58):  rune(34)
					rune(59):  rune(244)
					rune(60):  rune(63)
					rune(62):  rune(58)
					rune(63):  rune(711)
					rune(64):  rune(50)
					rune(91):  rune(250)
					rune(39):  rune(167)
					rune(93):  rune(228)
					rune(94):  rune(54)
					rune(96):  rune(328)
					rune(123): rune(218)
					rune(125): rune(196)
					rune(126): rune(327)
				}
			}
		}
		'com.apple.keylayout.Slovak-QWERTY' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(49)
					rune(34):  rune(33)
					rune(35):  rune(51)
					rune(36):  rune(52)
					rune(37):  rune(53)
					rune(38):  rune(55)
					rune(40):  rune(57)
					rune(41):  rune(48)
					rune(42):  rune(56)
					rune(43):  rune(37)
					rune(47):  rune(39)
					rune(48):  rune(233)
					rune(49):  rune(43)
					rune(50):  rune(318)
					rune(51):  rune(353)
					rune(52):  rune(269)
					rune(53):  rune(357)
					rune(54):  rune(382)
					rune(55):  rune(253)
					rune(56):  rune(225)
					rune(57):  rune(237)
					rune(58):  rune(34)
					rune(59):  rune(244)
					rune(60):  rune(63)
					rune(62):  rune(58)
					rune(63):  rune(711)
					rune(64):  rune(50)
					rune(91):  rune(250)
					rune(39):  rune(167)
					rune(93):  rune(228)
					rune(94):  rune(54)
					rune(96):  rune(328)
					rune(123): rune(218)
					rune(125): rune(196)
					rune(126): rune(327)
				}
			}
		}
		'com.apple.keylayout.Slovenian' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(262)
					rune(38):  rune(39)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(58):  rune(268)
					rune(59):  rune(269)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(353)
					rune(39):  rune(263)
					rune(92):  rune(382)
					rune(93):  rune(273)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(352)
					rune(124): rune(381)
					rune(125): rune(272)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Spanish' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(161)
					rune(34):  rune(168)
					rune(46):  rune(231)
					rune(47):  rune(46)
					rune(58):  rune(186)
					rune(59):  rune(180)
					rune(60):  rune(191)
					rune(62):  rune(199)
					rune(64):  rune(33)
					rune(91):  rune(241)
					rune(39):  rune(96)
					rune(92):  rune(39)
					rune(93):  rune(59)
					rune(94):  rune(47)
					rune(96):  rune(60)
					rune(123): rune(209)
					rune(124): rune(34)
					rune(125): rune(58)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Spanish-ISO' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(35):  rune(183)
					rune(38):  rune(47)
					rune(39):  rune(96)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(39)
					rune(58):  rune(191)
					rune(59):  rune(161)
					rune(60):  rune(59)
					rune(61):  rune(42)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(241)
					rune(92):  rune(231)
					rune(93):  rune(180)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(209)
					rune(124): rune(199)
					rune(125): rune(168)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Swedish' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(36):  rune(8364)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(168)
					rune(92):  rune(39)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(42)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Swedish-Pro' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(94)
					rune(36):  rune(8364)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(168)
					rune(92):  rune(39)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(42)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.SwedishSami-PC' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(710)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(47):  rune(180)
					rune(58):  rune(197)
					rune(59):  rune(229)
					rune(60):  rune(59)
					rune(61):  rune(96)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(168)
					rune(92):  rune(64)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(214)
					rune(124): rune(42)
					rune(125): rune(196)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.SwissFrench' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(43)
					rune(34):  rune(96)
					rune(35):  rune(42)
					rune(36):  rune(231)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(43):  rune(33)
					rune(47):  rune(39)
					rune(58):  rune(252)
					rune(59):  rune(232)
					rune(60):  rune(59)
					rune(61):  rune(168)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(233)
					rune(39):  rune(94)
					rune(92):  rune(36)
					rune(93):  rune(224)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(246)
					rune(124): rune(163)
					rune(125): rune(228)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.SwissGerman' {
			return KeyEquivalents{
				values: {
					rune(33):  rune(43)
					rune(34):  rune(96)
					rune(35):  rune(42)
					rune(36):  rune(231)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(43):  rune(33)
					rune(47):  rune(39)
					rune(58):  rune(232)
					rune(59):  rune(252)
					rune(60):  rune(59)
					rune(61):  rune(168)
					rune(62):  rune(58)
					rune(64):  rune(34)
					rune(91):  rune(246)
					rune(39):  rune(94)
					rune(92):  rune(36)
					rune(93):  rune(228)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(233)
					rune(124): rune(163)
					rune(125): rune(224)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Turkish' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(45)
					rune(35):  rune(34)
					rune(36):  rune(39)
					rune(37):  rune(40)
					rune(38):  rune(41)
					rune(40):  rune(37)
					rune(41):  rune(58)
					rune(42):  rune(95)
					rune(44):  rune(246)
					rune(45):  rune(351)
					rune(46):  rune(231)
					rune(47):  rune(46)
					rune(58):  rune(36)
					rune(60):  rune(214)
					rune(62):  rune(199)
					rune(64):  rune(42)
					rune(91):  rune(287)
					rune(39):  rune(44)
					rune(92):  rune(252)
					rune(93):  rune(305)
					rune(94):  rune(47)
					rune(95):  rune(350)
					rune(96):  rune(60)
					rune(123): rune(286)
					rune(124): rune(220)
					rune(125): rune(73)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Turkish-QWERTY-PC' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(73)
					rune(35):  rune(94)
					rune(36):  rune(43)
					rune(38):  rune(47)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(43):  rune(58)
					rune(44):  rune(246)
					rune(46):  rune(231)
					rune(47):  rune(42)
					rune(58):  rune(350)
					rune(59):  rune(351)
					rune(60):  rune(214)
					rune(61):  rune(46)
					rune(62):  rune(199)
					rune(64):  rune(39)
					rune(91):  rune(287)
					rune(39):  rune(305)
					rune(92):  rune(44)
					rune(93):  rune(252)
					rune(94):  rune(38)
					rune(96):  rune(60)
					rune(123): rune(286)
					rune(124): rune(59)
					rune(125): rune(220)
					rune(126): rune(62)
				}
			}
		}
		'com.apple.keylayout.Turkish-Standard' {
			return KeyEquivalents{
				values: {
					rune(34):  rune(350)
					rune(35):  rune(94)
					rune(38):  rune(39)
					rune(40):  rune(41)
					rune(41):  rune(61)
					rune(42):  rune(40)
					rune(44):  rune(46)
					rune(46):  rune(44)
					rune(58):  rune(199)
					rune(59):  rune(231)
					rune(60):  rune(58)
					rune(61):  rune(42)
					rune(62):  rune(59)
					rune(64):  rune(34)
					rune(91):  rune(287)
					rune(39):  rune(351)
					rune(92):  rune(252)
					rune(93):  rune(305)
					rune(94):  rune(38)
					rune(96):  rune(246)
					rune(123): rune(286)
					rune(124): rune(220)
					rune(125): rune(73)
					rune(126): rune(214)
				}
			}
		}
		'com.apple.keylayout.Turkmen' {
			return KeyEquivalents{
				values: {
					rune(67):  rune(199)
					rune(81):  rune(196)
					rune(86):  rune(221)
					rune(88):  rune(220)
					rune(91):  rune(328)
					rune(92):  rune(351)
					rune(93):  rune(246)
					rune(94):  rune(8470)
					rune(96):  rune(382)
					rune(99):  rune(231)
					rune(113): rune(228)
					rune(118): rune(253)
					rune(120): rune(252)
					rune(123): rune(327)
					rune(124): rune(350)
					rune(125): rune(214)
					rune(126): rune(381)
				}
			}
		}
		'com.apple.keylayout.USInternational-PC' {
			return KeyEquivalents{
				values: {
					rune(94):  rune(710)
					rune(126): rune(732)
				}
			}
		}
		'com.apple.keylayout.Welsh' {
			return KeyEquivalents{
				values: {
					rune(35): rune(163)
				}
			}
		}
		else { return none }
	}
}
