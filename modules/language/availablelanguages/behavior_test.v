module availablelanguages
import sync.arc
fn add_test_language(mut langs AvailableLanguages, name string, suffixes []string, aliases []string, grammar ?arc.Arc[string], origin LanguageOrigin) u64 {
 matcher:=arc.new(LanguageMatcher{path_suffixes:suffixes,modeline_aliases:aliases})
 langs.register(arc.new(name),grammar,matcher,false,none,arc.new(Loader(MissingLoader{})),origin) or {panic('registration rejected')}
 return langs.languages.last().id()
}
fn test_registration_state_and_native_protection() {
 mut langs:=new_available_languages(MatchServices{})
 id:=add_test_language(mut langs,'Rust',['rs'],[],none,.native)
 langs.mark_loaded(id)
 assert langs.unloaded_language_names().len==0
 matcher:=arc.new(LanguageMatcher{})
 rejected:=langs.register(arc.new('Rust'.to_owned()),none,matcher,false,none,arc.new(Loader(MissingLoader{})),.extension)
 assert rejected==none
 assert langs.languages[0].loaded
 replacement:=langs.register(arc.new('Rust'.to_owned()),none,arc.new(LanguageMatcher{path_suffixes:['rust']}),true,none,arc.new(Loader(MissingLoader{})),.native) or {panic('replacement')}
 assert replacement
 assert langs.languages[0].id()!=id
 assert langs.languages[0].hidden()
 assert !langs.languages[0].loaded
 next:=langs.languages[0].id()
 langs.mark_loaded(next)
 langs.mark_all_unloaded()
 assert langs.unloaded_language_names().len==1
}
fn test_matching_order_and_modeline_priority() {
 mut langs:=new_available_languages(MatchServices{})
 first:=add_test_language(mut langs,'First',['ts'],['special'],arc.new('tsx'.to_owned()),.native)
 second:=add_test_language(mut langs,'Second',['ts'],[],none,.extension)
 query:='TS'
 assert (langs.find_by_name_or_extension(&query) or {panic('expected language')})==second
 modeline:='SPECIAL'
 assert (langs.find_by_modeline_name(&modeline) or {panic('alias')}).id()==first
 extension:='ts'
 assert *(langs.find_name_by_extension(&extension) or {panic('extension')}).get()=='First'
 name:='second'
 assert (langs.find_by_name(&name) or {panic('expected language')})==second
 exact:='Second'
 clone:=langs.find_by_exact_name(&exact) or {panic('exact')}
 assert arc.ptr_eq(&clone.matcher_value,&langs.languages[1].matcher_value)
 names:=['First','Second']
 removed:=langs.remove_extension_languages(&names)
 assert removed.len==1 && *removed[0].get()=='Second'
 assert langs.languages.len==1
}
fn test_file_longest_suffix_dotfiles_and_reverse_ties() {
 mut langs:=new_available_languages(MatchServices{})
 plain:=add_test_language(mut langs,'TypeScript',['ts'],[],none,.native)
 special:=add_test_language(mut langs,'Definitions',['d.ts'],[],none,.native)
 shell:=add_test_language(mut langs,'Shell',['zshrc'],[],none,.native)
 no_types:=UserFileTypes{}
 paths:=[]string{}
 assert (langs.find_for_file('file.d.ts',&paths,none,&no_types) or {panic('expected language')})==special
 assert (langs.find_for_file('file.ts',&paths,none,&no_types) or {panic('expected language')})==plain
 assert (langs.find_for_file('.zshrc',&paths,none,&no_types) or {panic('expected language')})==shell
 assert langs.find_for_file('unknown',&paths,none,&no_types)==none
}
fn test_custom_patterns_override_equal_default_suffix() {
 mut langs:=new_available_languages(MatchServices{glob_matches:fn(patterns &[]string,text &string) bool {return *text in *patterns}})
 custom:=add_test_language(mut langs,'Custom',[],[],none,.native)
 add_test_language(mut langs,'Default',['ts'],[],none,.native)
 rules:=UserFileTypes{patterns:{'Custom':['file.ts']}}
 paths:=[]string{}
 assert (langs.find_for_file('file.ts',&paths,none,&rules) or {panic('expected language')})==custom
}
fn test_content_first_line_utf8_clip() {
 mut langs:=new_available_languages(MatchServices{regex_matches:fn(pattern &string,text &string) bool{return *text==*pattern}})
 text:='x'.repeat(255)+'é ignored\nsecond'
 matcher:=arc.new(LanguageMatcher{first_line_pattern:'x'.repeat(255)})
 langs.register(arc.new('First line'.to_owned()),none,matcher,false,none,arc.new(Loader(MissingLoader{})),.native) or {panic('register')}
 paths:=[]string{}
 rules:=UserFileTypes{}
 assert (langs.find_for_file(none,&paths,text,&rules) or {panic('expected language')})==langs.languages[0].id()
}
