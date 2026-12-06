// SPDX-License-Identifier: GPL-3.0-or-later
module availablelanguages

import sync.arc
import encoding.utf8

pub enum LanguageOrigin { native extension }

// Regex, GlobSet and UniCase are sibling service boundaries, not approximate
// pattern implementations. ASCII name matching is exact without an adapter.
pub struct MatchServices {
pub:
 regex_matches fn (&string, &string) bool = unavailable_regex
 glob_matches fn (&[]string, &string) bool = unavailable_glob
 unicode_case_eq fn (&string, &string) bool = unavailable_unicode_case
}
fn unavailable_regex(_ &string, _ &string) bool { panic('LanguageMatcher regex adapter unavailable') }
fn unavailable_glob(_ &[]string, _ &string) bool { panic('LanguageMatcher GlobSet adapter unavailable') }
fn unavailable_unicode_case(a &string, b &string) bool {
 if a.is_ascii() && b.is_ascii() { return a.to_lower() == b.to_lower() }
 panic('UniCase Unicode folding adapter unavailable')
}

pub struct LanguageMatcher {
pub:
 path_suffixes []string
 modeline_aliases []string
 first_line_pattern ?string
}

pub struct LoadedLanguage { pub: name string }
pub interface Loader { load() !LoadedLanguage }
pub struct MissingLoader {}
pub fn (_ MissingLoader) load() !LoadedLanguage { return error('LanguageLoader adapter unavailable') }

pub struct AvailableLanguage {
pub mut:
 id_value u64
 name_value arc.Arc[string]
 grammar ?arc.Arc[string]
 matcher_value arc.Arc[LanguageMatcher]
 hidden_value bool
 load arc.Arc[Loader]
 loaded bool
 manifest_name ?string
 origin LanguageOrigin
}

pub fn (language &AvailableLanguage) clone() AvailableLanguage {
 mut grammar := ?arc.Arc[string](none)
 if value := language.grammar { grammar = value.clone() }
 return AvailableLanguage{
  id_value:language.id_value
  name_value:language.name_value.clone()
  grammar:grammar
  matcher_value:language.matcher_value.clone()
  hidden_value:language.hidden_value
  load:language.load.clone()
  loaded:language.loaded
  manifest_name:language.manifest_name
  origin:language.origin
 }
}

pub fn (language &AvailableLanguage) id() u64 { return language.id_value }
pub fn (language &AvailableLanguage) name() arc.Arc[string] { return language.name_value.clone() }
pub fn (language &'a AvailableLanguage) matcher['a]() &'a LanguageMatcher { return language.matcher_value.get() }
pub fn (language &AvailableLanguage) hidden() bool { return language.hidden_value }

const next_id = arc.new_atomic(u64(1))

pub struct AvailableLanguages {
pub mut:
 languages []AvailableLanguage
pub:
 services MatchServices
}

pub fn new_available_languages(services MatchServices) AvailableLanguages {
 return AvailableLanguages{services: services}
}

pub fn (mut languages AvailableLanguages) register(name arc.Arc[string], grammar ?arc.Arc[string], matcher arc.Arc[LanguageMatcher], hidden bool, manifest_name ?string, load arc.Arc[Loader], origin LanguageOrigin) ?bool {
 for i in 0 .. languages.languages.len {
  if *languages.languages[i].name_value.get() != *name.get() { continue }
  if origin == .extension && languages.languages[i].origin == .native { return none }
  was_loaded := languages.languages[i].loaded
  old_name := languages.languages[i].name_value.clone()
  languages.languages[i] = AvailableLanguage{
   id_value:next_id.add(1), name_value:old_name, grammar:grammar,
   matcher_value:matcher, hidden_value:hidden, load:load, loaded:false,
   manifest_name:manifest_name, origin:origin
  }
  return was_loaded
 }
 languages.add(AvailableLanguage{id_value:next_id.add(1),name_value:name,grammar:grammar,matcher_value:matcher,hidden_value:hidden,load:load,manifest_name:manifest_name,origin:origin})
 return false
}

pub fn (mut languages AvailableLanguages) add(language AvailableLanguage) { languages.languages << language }

pub fn (languages &AvailableLanguages) unloaded_language_names() []arc.Arc[string] {
 mut names := []arc.Arc[string]{}
 for language in languages.languages { if !language.loaded { names << language.name() } }
 return names
}

pub fn (languages &'a AvailableLanguages) get_language['a](id u64) ?&'a AvailableLanguage {
 for i in 0 .. languages.languages.len { if languages.languages[i].id() == id { return &languages.languages[i] } }
 return none
}

pub fn (languages &AvailableLanguages) find_name_by_extension(extension &string) ?arc.Arc[string] {
 for language in languages.languages {
  for suffix in language.matcher().path_suffixes {
   if suffix == *extension { return language.name() }
  }
 }
 return none
}

pub fn (languages &AvailableLanguages) find_by_exact_name(name &string) ?AvailableLanguage {
 for language in languages.languages { if *language.name_value.get() == *name { return language.clone() } }
 return none
}

pub fn (languages &AvailableLanguages) find_by_modeline_name(name &string) ?AvailableLanguage {
 lowered := utf8.to_lower(*name)
 for language in languages.languages {
  for alias in language.matcher().modeline_aliases {
   if utf8.to_lower(alias) == lowered { return language.clone() }
  }
 }
 for language in languages.languages {
  if grammar := language.grammar {
   if utf8.to_lower(*grammar.get()) == lowered { return language.clone() }
  }
 }
 for language in languages.languages {
  if utf8.to_lower(*language.name_value.get()) == lowered { return language.clone() }
 }
 return none
}

pub fn (mut languages AvailableLanguages) mark_all_unloaded() {
 for i in 0 .. languages.languages.len { languages.languages[i].loaded = false }
}

pub fn (mut languages AvailableLanguages) remove_extension_languages(names &[]string) []arc.Arc[string] {
 mut removed := []arc.Arc[string]{}
 mut i:=0
 for i < languages.languages.len {
  if languages.languages[i].origin == .extension && *languages.languages[i].name_value.get() in *names {
   removed << languages.languages[i].name()
   languages.languages.delete(i)
  } else { i++ }
 }
 return removed
}

pub fn (mut languages AvailableLanguages) mark_loaded(id u64) {
 for i in 0 .. languages.languages.len { if languages.languages[i].id() == id { languages.languages[i].loaded = true; return } }
}

pub enum PrecedenceKind { undetermined path_or_content user_configured }
pub struct MatchPrecedence {
pub:
 kind PrecedenceKind
 length int
}
pub type MatchCallback = fn (&string, &LanguageMatcher, MatchPrecedence) ?MatchPrecedence

pub fn (languages &AvailableLanguages) find_best_match(callback MatchCallback) ?u64 {
 mut best := ?u64(none)
 mut current := MatchPrecedence{}
 for i:=languages.languages.len-1; i>=0; i-- {
  language := &languages.languages[i]
  score:=callback(language.name_value.get(),language.matcher(),current) or {continue}
  if score.kind==.undetermined {continue}
  // no current best, so our candidate is better
  // our candidate is better only if the name is longer
  // our candidate is better if the name is longer or equal to
  // no candidate, use current best
  better := current.kind==.undetermined || (score.kind==.user_configured && current.kind==.path_or_content && score.length>=current.length) || score.length>current.length
  if better { best=language.id(); current=score }
 }
 return best
}

pub fn (languages &AvailableLanguages) find_by_name(name &string) ?u64 {
 comparator:=languages.services.unicode_case_eq
 query:=name.clone()
 return languages.find_best_match(fn [comparator, query] (candidate &string, _ &LanguageMatcher, current MatchPrecedence) ?MatchPrecedence {
  if current.kind==.undetermined && comparator(candidate,&query) { return MatchPrecedence{kind:.path_or_content,length:query.len} }
  return none
 })
}

pub fn (languages &AvailableLanguages) find_by_name_or_extension(name &string) ?u64 {
 comparator:=languages.services.unicode_case_eq
 query:=name.clone()
 return languages.find_best_match(fn [comparator,query] (candidate &string, matcher &LanguageMatcher,current MatchPrecedence) ?MatchPrecedence {
  if current.kind==.user_configured || (current.kind==.path_or_content && query.len<=current.length) {return none}
  mut matched:=comparator(candidate,&query)
  for suffix in matcher.path_suffixes { if comparator(&suffix,&query) {matched=true;break} }
  if matched {return MatchPrecedence{kind:.path_or_content,length:query.len}}
  return none
 })
}

pub struct UserFileTypes { pub: patterns map[string][]string }

pub fn (languages &AvailableLanguages) find_for_file(filename ?string, paths &[]string, content ?string, user_file_types &UserFileTypes) ?u64 {
 // `Path.extension()` returns None for files with a leading '.'
 // and no other extension which is not the desired behavior here,
 // as we want `.zshrc` to result in extension being `Some("zshrc")`
 mut suffixes:=[]string{}
 if name:=filename {
  suffixes << name.all_after_last('.').clone()
  suffixes << name.clone()
 }
 for path in paths {suffixes << path.clone()}
 // Rope's first-line byte point is clipped left at UTF-8 boundaries.
 mut first_line:=?string(none)
 if text:=content {
  line:=text.all_before('\n')
  mut end:=if line.len<256 {line.len} else {256}
  for end>0 && end<line.len && (line[end]&0xc0)==0x80 {end--}
  first_line=line[..end].clone()
 }
 services:=languages.services
 patterns:=user_file_types.patterns.clone()
 return languages.find_best_match(fn [suffixes,first_line,services,patterns] (name &string,matcher &LanguageMatcher,current MatchPrecedence) ?MatchPrecedence {
  if current.kind==.user_configured {return none}
  mut custom:=?int(none)
  if custom_patterns:=patterns[*name] {
   for suffix in suffixes {
    if services.glob_matches(&custom_patterns,&suffix) {custom=suffix.len;break}
   }
  }
  mut longest:=0
  for path_suffix in matcher.path_suffixes {
   ext:='.'+path_suffix
   for suffix in suffixes {
    if suffix.ends_with(ext) || suffix==path_suffix {if suffix.len>longest {longest=suffix.len};break}
   }
  }
  // Only return a match for the given file if we have a better match than
  // the current one.
  if len:=custom {
   // >= because user config should win tie with system ext len
   if current.kind==.undetermined || len>=current.length {return MatchPrecedence{kind:.user_configured,length:len}}
   return none
  }
  if longest>0 {
   // >= because user config should win tie with system ext len
   if current.kind==.undetermined || longest>=current.length {return MatchPrecedence{kind:.path_or_content,length:longest}}
   return none
  }
  if current.kind==.undetermined {
   if pattern:=matcher.first_line_pattern {
    if text:=first_line {
     if services.regex_matches(&pattern,&text) {return MatchPrecedence{kind:.path_or_content,length:1}}
    }
   }
  }
  return none
 })
}
