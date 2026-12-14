// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

import json2

pub struct FormatApi {
pub:
	default_format fn () ZetaFormat         = missing_default_format
	parse          fn (&string) !ZetaFormat = missing_parse_format
	display        fn (ZetaFormat) string   = missing_display_format
	debug          fn (ZetaFormat) string   = missing_display_format
	options        fn () string             = missing_format_options
	all            fn () []ZetaFormat       = missing_all_formats
}

fn missing_default_format() ZetaFormat {
	panic('predictioncli: ZetaFormat.default adapter is not installed')
}

fn missing_parse_format(_ &string) !ZetaFormat {
	return error('predictioncli: ZetaFormat.parse adapter is not installed')
}

fn missing_display_format(_ ZetaFormat) string {
	panic('predictioncli: ZetaFormat formatting adapter is not installed')
}

fn missing_format_options() string {
	panic('predictioncli: ZetaFormat.options adapter is not installed')
}

fn missing_all_formats() []ZetaFormat {
	panic('predictioncli: ZetaFormat.iter adapter is not installed')
}

pub fn (backend TeacherBackend) display() string {
	return match backend {
		.sonnet46 { 'sonnet46' }
		.sonnet45 { 'sonnet45' }
		.gpt52 { 'gpt52' }
		.gpt54 { 'gpt54' }
		.gpt55 { 'gpt55' }
	}
}

pub fn parse_teacher_backend(text &string) !TeacherBackend {
	value := text.to_lower()
	return match value {
		'sonnet45', 'sonnet', 'claude', 'v0114180editableregion' { TeacherBackend.sonnet45 }
		'sonnet46' { TeacherBackend.sonnet46 }
		'gpt52' { TeacherBackend.gpt52 }
		'gpt54', 'gpt', 'openai' { TeacherBackend.gpt54 }
		'gpt55' { TeacherBackend.gpt55 }
		else {
			return error('unknown teacher backend `${*text}`. Valid options: sonnet45, sonnet46, gpt52, gpt54, gpt55')
		}
	}
}

pub fn (backend TeacherBackend) model_name() string {
	return match backend {
		.sonnet45 { 'claude-sonnet-4-5' }
		.sonnet46 { 'claude-sonnet-4-6' }
		.gpt52 { 'gpt-5.2' }
		.gpt54 { 'gpt-5.4' }
		.gpt55 { 'gpt-5.5' }
	}
}

pub fn default_provider(formats &FormatApi) PredictionProvider {
	return PredictionProvider{ kind: .zeta2, format: formats.default_format() }
}

pub fn (provider PredictionProvider) display(formats &FormatApi) string {
	return match provider.kind {
		.mercury { 'mercury' }
		.zeta1 { 'zeta1' }
		.zeta2 { 'zeta2:${formats.display(provider.format)}' }
		.baseten { 'baseten:${formats.display(provider.format)}' }
		.teacher { 'teacher:${provider.backend.display()}:${formats.debug(provider.format)}' }
		.teacher_jumps { 'teacher-jumps:${provider.backend.display()}' }
		.teacher_non_batching {
			'teacher-non-batching:${provider.backend.display()}:${formats.debug(provider.format)}'
		}
		.teacher_jumps_non_batching { 'teacher-jumps-non-batching:${provider.backend.display()}' }
		.repair { 'repair' }
	}
}

pub fn parse_teacher_args(argument &[]string, formats &FormatApi) !TeacherArgs {
	mut backend := TeacherBackend.sonnet45
	mut format := formats.default_format()
	value := if argument.len > 0 { argument[0].clone() } else { '' }
	parts := value.split(':')
	for i in 0 .. parts.len {
		part := &parts[i]
		if part.len == 0 { continue }
		if parsed := parse_teacher_backend(part) {
			backend = parsed
		} else if parsed := formats.parse(part) {
			format = parsed
		} else {
			return error('unknown teacher backend or zeta format `${*part}`')
		}
	}
	return TeacherArgs{ backend: backend, format: format }
}

pub fn parse_provider(text &string, formats &FormatApi) !PredictionProvider {
	mut provider := text.clone()
	mut argument := []string{}
	if index := text.index(':') {
		provider = text[..index]
		argument << text[index + 1..].clone()
	}
	kind := provider.to_lower()
	match kind {
		'mercury' { return PredictionProvider{ kind: .mercury } }
		'zeta1' { return PredictionProvider{ kind: .zeta1 } }
		'repair' { return PredictionProvider{ kind: .repair } }
		'zeta2', 'baseten' {
			format := if argument.len == 0 {
				formats.default_format()
			} else {
				arg := argument[0].clone()
				formats.parse(&arg)!
			}
			return PredictionProvider{ kind: if kind == 'zeta2' { .zeta2 } else { .baseten }, format: format }
		}
		'teacher', 'teacher-non-batching', 'teacher_non_batching' {
			parsed := parse_teacher_args(&argument, formats)!
			return PredictionProvider{
				kind:    if kind == 'teacher' {
					.teacher
				} else {
					.teacher_non_batching
				}
				backend: parsed.backend
				format:  parsed.format
			}
		}
		'teacher-jumps', 'teacher_jumps', 'teacher-jumps-non-batching', 'teacher_jumps_non_batching' {
			backend := if argument.len == 0 {
				TeacherBackend.sonnet45
			} else {
				arg := argument[0].clone()
				parse_teacher_backend(&arg)!
			}
			return PredictionProvider{
				kind:    if kind in ['teacher-jumps', 'teacher_jumps'] {
					.teacher_jumps
				} else {
					.teacher_jumps_non_batching
				}
				backend: backend
			}
		}
		else {
			return error('unknown provider `${provider}`. Valid options: mercury, zeta1, zeta2, zeta2:<version>, teacher, teacher:<backend>, teacher-jumps, teacher-jumps:<backend>, teacher-non-batching, teacher-jumps-non-batching, repair\nFor zeta2, you can optionally specify a version like `zeta2:ordered` or `zeta2:V0113_Ordered`.\nFor teacher providers, you can specify a backend like `teacher:sonnet46`, `teacher-jumps:sonnet46`, `teacher-jumps-non-batching:sonnet46`, or `teacher:gpt52`.\nAvailable zeta versions:\n${formats.options()}')
		}
	}
}

pub fn serialize_provider(provider PredictionProvider, formats &FormatApi) string {
	return json2.encode(provider.display(formats))
}

pub fn deserialize_provider(text &string, formats &FormatApi) !PredictionProvider {
	value := json2.decode[string](*text, strict: true)!
	return parse_provider(&value, formats)
}
