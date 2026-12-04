// vtest vflags: -ownership
module agentskills

fn test_share_url_input_cleanup_matches_rust_url() {
	for link in [' zed://skill?data=YQ ', '\u0000\u001fzed://skill?data=YQ\u0001\u0020',
		'\tZED://skill?data=YQ\r\n', 'z\ted://sk\ri\nll?da\tta=Y\rQ', 'zed:\n/\t/skill?data=YQ',
		'zed://skill/path\npart?d\rata=YQ#ignored\tfragment'] {
		assert decode_skill_share_link(&link) or { panic('${link}: ${err}') } == 'a'
	}
	for link in ['zed://skill?data=Y Q', 'zed://skill?data=Y\u0001Q', '\u00a0zed://skill?data=YQ',
		'\u007fzed://skill?data=YQ'] {
		decode_skill_share_link(&link) or { continue }
		assert false, 'accepted ${link}'
	}
}

fn test_share_url_ports_match_unsigned_sixteen_bit_parser() {
	for link in ['zed://skill:?data=YQ', 'zed://skill:0?data=YQ', 'zed://skill:65535?data=YQ',
		'zed://skill:00000000000000065535?data=YQ', 'zed://skill:0000000000000000000000/path?data=YQ',
		'zed://skill:12\\ignored?data=YQ', 'zed://skill:\\ignored?data=YQ'] {
		assert decode_skill_share_link(&link) or { panic('${link}: ${err}') } == 'a'
	}
	for link in ['zed://skill:65536?data=YQ', 'zed://skill:99999999999?data=YQ',
		'zed://skill:-1?data=YQ', 'zed://skill:+1?data=YQ', 'zed://skill:1.0?data=YQ',
		'zed://skill:1%32?data=YQ', 'zed://skill:12x/path?data=YQ'] {
		decode_skill_share_link(&link) or {
			assert err.msg().starts_with('skill share link is not a valid URL:')
			continue
		}
		assert false, 'accepted invalid port ${link}'
	}
}

fn test_share_url_ignored_components_allow_nonfatal_percent_errors() {
	for link in ['zed://skill/%?data=YQ', 'zed://skill/%xy?data=YQ', 'zed://skill?data=YQ#%',
		'zed://skill/%\u0000?data=YQ#%zz', 'zed://us%er:p%ass@skill/%?data=YQ',
		'zed://a@b@skill?data=YQ', 'zed://@skill?data=YQ', 'zed://user name@skill?data=YQ',
		'zed://skill/path\\part?irrelevant=%%&data=YQ#%'] {
		assert decode_skill_share_link(&link) or { panic('${link}: ${err}') } == 'a'
	}
}

fn test_share_url_opaque_host_and_scheme_checks() {
	for link in ['zed://SKILL?data=YQ', 'zed://%73kill?data=YQ', 'zed://skill.?data=YQ',
		'zed:skill?data=YQ', 'zed:/skill?data=YQ', 'zed:///skill?data=YQ', 'https://skill?data=YQ',
		'zed://[::1]?data=YQ', 'zed://[::ffff:192.0.2.1]?data=YQ'] {
		decode_skill_share_link(&link) or {
			assert err.msg() == 'not a skill share link'
			continue
		}
		assert false, 'accepted nonmatching scheme/host ${link}'
	}
	for link in ['1zed://skill?data=YQ', 'z_ed://skill?data=YQ', 'zed://skill\\ignored?data=YQ',
		'zed://skill host?data=YQ', 'zed://skill\u0000?data=YQ', 'zed://skill|?data=YQ',
		'zed://[skill]?data=YQ', 'zed://[::1?data=YQ', 'zed://[::ffff:192.00.2.1]?data=YQ',
		'zed://:12?data=YQ'] {
		decode_skill_share_link(&link) or {
			assert err.msg().starts_with('skill share link is not a valid URL:')
			continue
		}
		assert false, 'accepted invalid authority ${link}'
	}
}

fn test_share_url_first_form_decoded_data_parameter_is_authoritative() {
	for link in ['zed://skill?d%61ta=%59%51&data=Yg', 'zed://skill?%64ata=YQ&data=%%',
		'zed://skill?irrelevant=%%&data=YQ', 'zed://skill?data=YQ#?data=Yg'] {
		assert decode_skill_share_link(&link) or { panic('${link}: ${err}') } == 'a'
	}
	for link in ['zed://skill?data&data=YQ', 'zed://skill?data=&data=YQ'] {
		assert decode_skill_share_link(&link) or { panic(err) } == ''
	}
	for link in ['zed://skill?data=%%&data=YQ', 'zed://skill?data=Y+Q&data=YQ'] {
		decode_skill_share_link(&link) or {
			assert err.msg() == 'skill share link `data` is not valid base64'
			continue
		}
		assert false, 'ignored invalid first data parameter ${link}'
	}
	for link in ['zed://skill#?data=YQ', 'zed://skill/path%3Fdata=YQ', 'zed://skill?Data=YQ'] {
		decode_skill_share_link(&link) or {
			assert err.msg() == 'skill share link is missing the `data` parameter'
			continue
		}
		assert false, 'accepted missing data parameter ${link}'
	}
}
