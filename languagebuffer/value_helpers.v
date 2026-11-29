// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

// Borrow the optional owner while cloning its payload. This leaves the stored
// option intact when the caller is mutating a different part of its aggregate.
fn clone_optional_file(value ?&FileHandle) ?FileHandle {if item:=value{return item.clone()};return none}
fn clone_optional_language(value ?&Language) ?Language {if item:=value{return item.clone()};return none}
fn clone_optional_settings(value ?&arc.Arc[LanguageSettings]) ?arc.Arc[LanguageSettings] {if item:=value{return item.clone()};return none}
fn clone_optional_modeline(value ?&ModelineSettings) ?ModelineSettings {if item:=value{return item.clone()};return none}
fn clone_optional_registry(value ?&LanguageRegistry) ?LanguageRegistry {if item:=value{return item.clone()};return none}
fn clone_optional_transaction(value ?&Transaction) ?Transaction {if item:=value{return item.clone()};return none}
fn clone_optional_text(value ?&string) ?string {if item:=value{return item.clone()};return none}

fn option_is_u32(value ?u32, expected u32) bool {
	if found := value { return found == expected }
	return false
}

fn min[T](a T, b T) T { return if a < b { a } else { b } }
fn max[T](a T, b T) T { return if a > b { a } else { b } }

fn copy_range(value &OffsetRange) OffsetRange { return OffsetRange{start:value.start,end:value.end} }
