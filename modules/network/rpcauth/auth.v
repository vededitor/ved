// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/rpc/src/auth.rs.
module rpcauth

import crypto.rand
import encoding.base64
import encoding.binary
import encoding.utf8

#pkgconfig libcrypto
#include "@VMODROOT/modules/network/rpcauth/der.h"

fn C.EVP_RSA_gen(int) voidptr
fn C.EVP_PKEY_free(voidptr)
fn C.EVP_PKEY_get_size(voidptr) int
fn C.EVP_PKEY_CTX_new(voidptr, voidptr) voidptr
fn C.EVP_PKEY_CTX_free(voidptr)
fn C.EVP_PKEY_encrypt_init(voidptr) int
fn C.EVP_PKEY_decrypt_init(voidptr) int
fn C.EVP_PKEY_CTX_set_rsa_padding(voidptr, int) int
fn C.EVP_PKEY_CTX_set_rsa_oaep_md(voidptr, voidptr) int
fn C.EVP_PKEY_CTX_set_rsa_mgf1_md(voidptr, voidptr) int
fn C.EVP_sha256() voidptr
fn C.EVP_PKEY_encrypt(voidptr, &u8, &uint, &u8, uint) int
fn C.EVP_PKEY_decrypt(voidptr, &u8, &uint, &u8, uint) int
fn C.ERR_clear_error()
fn C.zed_rpc_write_der(voidptr, voidptr) int
fn C.zed_rpc_read_der(voidptr, int) voidptr

pub enum EncryptionFormat {
	/// The original encryption format.
	///
	/// This is using [`Pkcs1v15Encrypt`], which is vulnerable to side-channel attacks.
	/// As such, we're in the process of phasing it out.
	///
	/// See [here](https://people.redhat.com/~hkario/marvin/) for more details.
	v0
	/// The new encryption key format using Optimal Asymmetric Encryption Padding (OAEP) with a SHA-256 digest.
	v1
}

pub struct PublicKey implements Owned, Drop {
	handle voidptr @[required]
}

pub struct PrivateKey implements Owned, Drop {
	handle voidptr @[required]
}

@[markused]
fn (mut key PublicKey) drop() { C.EVP_PKEY_free(key.handle) }

@[markused]
fn (mut key PrivateKey) drop() { C.EVP_PKEY_free(key.handle) }

fn encode(bytes []u8) string {
	return base64.encode(bytes).replace_each(['+', '-', '/', '_'])
}

fn decode(text &string) ![]u8 {
	if text.len % 4 != 0 || text.contains('+') || text.contains('/') {
		return error('expected padded URL-safe base64')
	}
	return base64.decode_strict(text.replace_each(['-', '+', '_', '/']))!
}

fn public_der(handle voidptr) ![]u8 {
	size := C.zed_rpc_write_der(handle, unsafe { nil })
	if size <= 0 { return error('failed to serialize public key') }
	mut der := []u8{len: size}
	if C.zed_rpc_write_der(handle, der.data) != size { return error('failed to serialize public key') }
	return der
}

fn from_der(der &[]u8) !PublicKey {
	if der.len == 0 { return error('failed to parse public key') }
	handle := C.zed_rpc_read_der(der.data, der.len)
	if handle == unsafe { nil } { return error('failed to parse public key') }
	key := PublicKey{handle: handle}
	if public_der(handle)! != *der { return error('failed to parse public key') }
	return key
}

/// Generate a public and private key for asymmetric encryption.
pub fn keypair() !(PublicKey, PrivateKey) {
	handle := C.EVP_RSA_gen(2048)
	if handle == unsafe { nil } { return error('failed to generate RSA key') }
	private_key := PrivateKey{handle: handle}
	der := public_der(handle)!
	return from_der(&der)!, private_key
}

pub fn (key PublicKey) into_string() !string {
	return encode(public_der(key.handle)!)
}

pub fn parse_public_key(value &string) !PublicKey {
	der := decode(value) or { return error('failed to base64-decode public key string') }
	return from_der(&der)!
}

fn oaep_sha256_padding(ctx voidptr) bool {
	return C.EVP_PKEY_CTX_set_rsa_padding(ctx, C.RSA_PKCS1_OAEP_PADDING) > 0
		&& C.EVP_PKEY_CTX_set_rsa_oaep_md(ctx, C.EVP_sha256()) > 0
		&& C.EVP_PKEY_CTX_set_rsa_mgf1_md(ctx, C.EVP_sha256()) > 0
}

fn set_padding(ctx voidptr, format EncryptionFormat) bool {
	return match format {
		.v0 { C.EVP_PKEY_CTX_set_rsa_padding(ctx, C.RSA_PKCS1_PADDING) > 0 }
		.v1 { oaep_sha256_padding(ctx) }
	}
}

/// Convert a string to a base64-encoded string that can only be decoded with the corresponding
/// private key.
pub fn (key &PublicKey) encrypt_string(text &string, format EncryptionFormat) !string {
	ctx := C.EVP_PKEY_CTX_new(key.handle, unsafe { nil })
	defer { C.EVP_PKEY_CTX_free(ctx) }
	if ctx == unsafe { nil } || C.EVP_PKEY_encrypt_init(ctx) <= 0 || !set_padding(ctx, format) {
		return error('failed to encrypt string with public key')
	}
	mut size := uint(C.EVP_PKEY_get_size(key.handle))
	mut output := []u8{len: int(size)}
	if C.EVP_PKEY_encrypt(ctx, output.data, &size, text.str, text.len) <= 0 {
		return error('failed to encrypt string with public key')
	}
	output.trim(int(size))
	return encode(output)
}

// A setup failure stops the operation. Only a rejected ciphertext triggers
// the compatibility retry.
fn (key &PrivateKey) decrypt(input &[]u8, format EncryptionFormat, mut output []u8) !bool {
	ctx := C.EVP_PKEY_CTX_new(key.handle, unsafe { nil })
	defer { C.EVP_PKEY_CTX_free(ctx) }
	if ctx == unsafe { nil } || C.EVP_PKEY_decrypt_init(ctx) <= 0 || !set_padding(ctx, format) {
		return error('failed to initialize RSA decryption')
	}
	mut size := uint(output.len)
	if C.EVP_PKEY_decrypt(ctx, output.data, &size, input.data, input.len) <= 0 {
		C.ERR_clear_error()
		return false
	}
	output.trim(int(size))
	return true
}

/// Decrypt a base64-encoded string that was encrypted by the corresponding public key.
pub fn (key &PrivateKey) decrypt_string(ciphertext &string) !string {
	input := decode(ciphertext) or { return error('failed to base64-decode encrypted string') }
	if input.len != C.EVP_PKEY_get_size(key.handle) {
		return error('failed to decrypt string with private key')
	}
	mut bytes := []u8{len: input.len}
	if !key.decrypt(&input, .v1, mut bytes)! {
		// If we failed to decrypt using the new format, try decrypting with the old
		// one to handle mismatches between the client and server.
		if !key.decrypt(&input, .v0, mut bytes)! {
			return error('failed to decrypt string with private key')
		}
	}
	if !utf8.validate(bytes.data, bytes.len) { return error('decrypted content was not valid utf8') }
	return bytes.bytestr()
}

// TODO: remove once we rsa v0.10 is released.
// EVP manages RSA randomness internally. Token generation uses the OS RNG.
struct RsaRngCompat {}

fn new_rng() RsaRngCompat { return RsaRngCompat{} }

fn (_ RsaRngCompat) try_fill_bytes(mut dest []u8) ! {
	rand.read(mut dest)!
}

fn (rng RsaRngCompat) fill_bytes(mut dest []u8) {
	rng.try_fill_bytes(mut dest) or { panic(err) }
}

fn (rng RsaRngCompat) next_u32() u32 {
	mut bytes := []u8{len: 4}
	rng.fill_bytes(mut bytes)
	return binary.little_endian_u32(bytes)
}

fn (rng RsaRngCompat) next_u64() u64 {
	mut bytes := []u8{len: 8}
	rng.fill_bytes(mut bytes)
	return binary.little_endian_u64(bytes)
}

/// Generate a random 64-character base64 string.
pub fn random_token() string {
	mut bytes := []u8{len: 48}
	new_rng().fill_bytes(mut bytes)
	return encode(bytes)
}
