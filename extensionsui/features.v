// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import encoding.utf8

pub enum Feature {
	agent_claude
	agent_codex
	agent_gemini
	extension_basedpyright
	extension_ruff
	extension_tailwind
	extension_ty
	git
	language_bash
	language_c
	language_cpp
	language_go
	language_python
	language_react
	language_rust
	language_typescript
	open_in
	vim
}

pub struct FeatureKeywords implements IClone {
pub:
	feature  Feature
	keywords []string
}

const all_feature_keywords = [
	FeatureKeywords{ feature: .agent_claude, keywords: ['claude', 'claude code', 'claude agent'] },
	FeatureKeywords{ feature: .agent_codex, keywords: ['codex', 'codex cli'] },
	FeatureKeywords{ feature: .agent_gemini, keywords: ['gemini', 'gemini cli'] },
	FeatureKeywords{ feature: .extension_basedpyright, keywords: ['basedpyright', 'pyright'] },
	FeatureKeywords{ feature: .extension_ruff, keywords: ['ruff'] },
	FeatureKeywords{ feature: .extension_tailwind, keywords: ['tail', 'tailwind'] },
	FeatureKeywords{ feature: .extension_ty, keywords: ['ty'] },
	FeatureKeywords{ feature: .git, keywords: ['git'] },
	FeatureKeywords{ feature: .language_bash, keywords: ['sh', 'bash'] },
	FeatureKeywords{ feature: .language_c, keywords: ['c', 'clang'] },
	FeatureKeywords{ feature: .language_cpp, keywords: ['c++', 'cpp', 'clang'] },
	FeatureKeywords{ feature: .language_go, keywords: ['go', 'golang'] },
	FeatureKeywords{ feature: .language_python, keywords: ['python', 'py'] },
	FeatureKeywords{ feature: .language_react, keywords: ['react'] },
	FeatureKeywords{ feature: .language_rust, keywords: ['rust', 'rs'] },
	FeatureKeywords{ feature: .language_typescript, keywords: ['type', 'typescript', 'ts'] },
	FeatureKeywords{ feature: .open_in, keywords: ['github', 'gitlab', 'bitbucket', 'codeberg',
		'sourcehut', 'permalink', 'link', 'open in'] },
	FeatureKeywords{ feature: .vim, keywords: ['vim'] },
]

pub fn keywords_by_feature() &[]FeatureKeywords { return &all_feature_keywords }

pub struct FeatureBanner implements IClone {
pub:
	label    string
	docs_url string
	vim      bool
}

pub fn (feature Feature) banner() FeatureBanner {
	return match feature {
		.agent_claude {
			FeatureBanner{ label: 'Claude Agent support is built-in to Zed!', docs_url: 'https://zed.dev/docs/ai/external-agents#claude-agent', vim: false }
		}
		.agent_codex {
			FeatureBanner{ label: 'Codex CLI support is built-in to Zed!', docs_url: 'https://zed.dev/docs/ai/external-agents#codex-cli', vim: false }
		}
		.agent_gemini {
			FeatureBanner{ label: 'Gemini CLI support is built-in to Zed!', docs_url: 'https://zed.dev/docs/ai/external-agents#gemini-cli', vim: false }
		}
		.extension_basedpyright {
			FeatureBanner{ label: 'Basedpyright (Python language server) support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/python#basedpyright', vim: false }
		}
		.extension_ruff {
			FeatureBanner{ label: 'Ruff (linter for Python) support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/python#code-formatting--linting', vim: false }
		}
		.extension_tailwind {
			FeatureBanner{ label: 'Tailwind CSS support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/tailwindcss', vim: false }
		}
		.extension_ty {
			FeatureBanner{ label: 'Ty (Python language server) support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/python', vim: false }
		}
		.git {
			FeatureBanner{ label: 'Zed comes with basic Git support—more features are coming in the future.', docs_url: 'https://zed.dev/docs/git', vim: false }
		}
		.language_bash {
			FeatureBanner{ label: 'Shell support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/bash', vim: false }
		}
		.language_c {
			FeatureBanner{ label: 'C support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/c', vim: false }
		}
		.language_cpp {
			FeatureBanner{ label: 'C++ support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/cpp', vim: false }
		}
		.language_go {
			FeatureBanner{ label: 'Go support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/go', vim: false }
		}
		.language_python {
			FeatureBanner{ label: 'Python support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/python', vim: false }
		}
		.language_react {
			FeatureBanner{ label: 'React support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/typescript', vim: false }
		}
		.language_rust {
			FeatureBanner{ label: 'Rust support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/rust', vim: false }
		}
		.language_typescript {
			FeatureBanner{ label: 'Typescript support is built-in to Zed!', docs_url: 'https://zed.dev/docs/languages/typescript', vim: false }
		}
		.open_in {
			FeatureBanner{ label: 'Zed supports linking to a source line on GitHub and others.', docs_url: 'https://zed.dev/docs/git#git-integrations', vim: false }
		}
		.vim {
			FeatureBanner{ label: 'Vim support is built-in to Zed!', docs_url: 'https://zed.dev/docs/vim', vim: true }
		}
	}
}

pub fn (mut page ExtensionsPage) refresh_feature_upsells() {
	search := page.search_query() or {
		page.upsells = []Feature{}
		return
	}
	defer { drop_owned(search) }
	if search.starts_with('id:') {
		raw_id := search[3..]
		id := utf8.to_lower(raw_id)
		page.upsells = match id {
			'ruff' { [Feature.extension_ruff] }
			'basedpyright' { [Feature.extension_basedpyright] }
			'ty' { [Feature.extension_ty] }
			else { []Feature{} }
		}
		drop_owned(id)
		return
	}
	lower := utf8.to_lower(search)
	mut terms := []string{}
	mut current := []rune{}
	for character in lower.runes() {
		if utf8.is_space(character) {
			if current.len > 0 {
				terms << current.string()
				current = []rune{}
			}
		} else {
			current << character
		}
	}
	if current.len > 0 { terms << current.string() }
	mut features := []Feature{}
	for rule in keywords_by_feature() {
		for keyword in &rule.keywords {
			if *keyword in terms {
				features << rule.feature
				break
			}
		}
	}
	page.upsells = features
	drop_owned(terms)
	drop_owned(lower)
}
