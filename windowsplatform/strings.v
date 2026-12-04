module windowsplatform

pub fn native_string(text &string) NativeString {
	mut units := []u16{}
	for scalar in text.runes() {
		value := u32(scalar)
		if value <= 0xffff {
			units << u16(value)
		} else {
			adjusted := value - 0x10000
			units << u16(0xd800 + (adjusted >> 10))
			units << u16(0xdc00 + (adjusted & 0x3ff))
		}
	}
	return NativeString{ units: units }
}

fn nul_terminated(text &string) []u16 {
	native := native_string(text)
	defer { drop_owned(native) }
	mut units := native.units.clone()
	units << u16(0)
	return units
}

pub fn (text &NativeString) text() !string { return decode_utf16(&text.units, false, false) }

pub fn (text &NativeString) lossy() string {
	return decode_utf16(&text.units, true, false) or { panic(err) }
}

fn decode_utf16(units &[]u16, lossy bool, terminated bool) !string {
	mut runes := []rune{}
	mut index := 0
	for index < units.len {
		unit := units[index]
		if terminated && unit == 0 { break }
		if unit >= 0xd800 && unit <= 0xdbff {
			if index + 1 < units.len && units[index + 1] >= 0xdc00 && units[index + 1] <= 0xdfff {
				runes << rune(0x10000 + ((u32(unit) - 0xd800) << 10) + u32(units[index + 1]) - 0xdc00)
				index += 2
				continue
			}
			if !lossy { return error('invalid UTF-16 high surrogate at ${index}') }
			runes << rune(0xfffd)
		} else if unit >= 0xdc00 && unit <= 0xdfff {
			if !lossy { return error('invalid UTF-16 low surrogate at ${index}') }
			runes << rune(0xfffd)
		} else {
			runes << rune(unit)
		}
		index++
	}
	return runes.string()
}

pub fn encode_restart_arguments(arguments &[]NativeString) NativeString {
	mut result := []u16{}
	for index in 0 .. arguments.len {
		if index > 0 { result << u16(` `) }
		result << u16(`"`)
		mut backslashes := 0
		for unit in arguments[index].units {
			if unit == u16(`\\`) {
				backslashes++
				continue
			}
			count := if unit == u16(`"`) { backslashes * 2 + 1 } else { backslashes }
			for _ in 0 .. count { result << u16(`\\`) }
			result << unit
			backslashes = 0
		}
		for _ in 0 .. backslashes * 2 { result << u16(`\\`) }
		result << u16(`"`)
	}
	return NativeString{ units: result }
}

pub fn username_and_password(credential &CredentialBuffer) !Credentials {
	username := if credential.username_present {
		decode_utf16(&credential.username, false, true)!
	} else {
		''
	}
	if credential.password_present && u64(credential.password_size) > u64(credential.password.len) {
		return error('native credential contract violation: CredentialBlobSize exceeds readable bytes')
	}
	password := if credential.password_present {
		credential.password[..int(credential.password_size)].clone()
	} else {
		[]u8{}
	}
	return Credentials{ username: username, password: password }
}
