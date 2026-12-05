// SPDX-License-Identifier: GPL-3.0-or-later
module proxyconnection

import encoding.utf8

fn valid_utf8(bytes &[]u8) !string {
	if !utf8.validate(bytes.data, bytes.len) { return error('invalid UTF-8') }
	return bytes.clone().bytestr()
}

fn trim_whitespace(text &string) string {
	return text.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}
