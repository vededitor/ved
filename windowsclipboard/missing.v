// SPDX-License-Identifier: Apache-2.0
module windowsclipboard
fn missing() { panic('windowsclipboard: native ui2 Windows clipboard adapter is not connected') }
fn missing_register(_ string) u32 { missing(); return 0 }
fn missing_void() ! { return error('windowsclipboard: native operation is not connected') }
fn missing_count() int { missing(); return 0 }
fn missing_enum(_ u32) u32 { missing(); return 0 }
fn missing_format_name(_ u32) []u16 { missing(); return []u16{} }
fn missing_get(_ u32) !u64 { return error('windowsclipboard: native data adapter is not connected') }
fn missing_size(_ u64) int { missing(); return 0 }
fn missing_read(_ u64, _ int) !ReadLock { return error('windowsclipboard: global lock adapter is not connected') }
fn missing_handle(_ u64) ! { return error('windowsclipboard: native handle adapter is not connected') }
fn missing_allocate(_ int) !u64 { return error('windowsclipboard: allocation adapter is not connected') }
fn missing_free(_ u64) { missing() }
fn missing_write(_ u64, _ &[]u8) ! { return error('windowsclipboard: memory copy adapter is not connected') }
fn missing_set(_ u32, _ u64) ! { return error('windowsclipboard: clipboard ownership transfer adapter is not connected') }
fn missing_length(_ u64, _ int) int { missing(); return 0 }
fn missing_name(_ u64, _ int, _ int) ![]u16 { return error('windowsclipboard: dragged file adapter is not connected') }
fn missing_decode(_ &[]u8, _ ImageFormat) !DecodedImage { return error('windowsclipboard: image decode adapter is not connected') }
fn missing_encode(_ &DecodedImage) ![]u8 { return error('windowsclipboard: image encode adapter is not connected') }
fn missing_text_hash(_ &string) u64 { missing(); return 0 }
fn missing_image_hash(_ &[]u8) u64 { missing(); return 0 }
fn log_stderr(level string, message string) { eprintln('${level}: ${message}') }
