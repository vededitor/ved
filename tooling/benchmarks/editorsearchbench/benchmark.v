// SPDX-License-Identifier: GPL-3.0-or-later
module editorsearchbench

import os
import time
import sync.arc

pub struct Args {
pub mut:
 file string
 query string
 replacement ?string
 regex bool
 whole_word bool
 case_sensitive bool
 single bool
 help bool
}
pub const usage='Usage: editor-benchmarks [OPTIONS] <FILE> <QUERY>\n-r, --replace <TEXT>  Replacement text\n--regex  Treat query as regex\n--whole-word  Match whole words\n--case-sensitive  Case sensitive\n--single  Replace only the first match\n-h, --help  Print help'
pub fn parse_args(args &[]string) !Args {
 mut parsed:=Args{}
 mut positional:=[]string{}
 mut i:=0
 for i<args.len{
  match args[i]{
   '--regex'{parsed.regex=true}
   '--whole-word'{parsed.whole_word=true}
   '--case-sensitive'{parsed.case_sensitive=true}
   '--single'{parsed.single=true}
   '-r','--replace'{i++;if i<args.len{parsed.replacement=args[i].clone()}}
   '-h','--help'{parsed.help=true;return parsed}
   else{positional<<args[i].clone()}
  }
  i++
 }
 if positional.len<2{return error(usage)}
 parsed.file=positional[0].clone()
 parsed.query=positional[1].clone()
 return parsed
}
pub struct Query {pub: text string; replacement ?string; regex bool; whole_word bool; case_sensitive bool}
pub struct AnchorRange {pub: start u64; end u64}
pub interface Host {
mut:
 // Headless V UI host initializes release channel, settings, base theme,
 // editor, local buffer, and invisible non-focused 800x600 window.
 init_headless(string,int,int) !
 prepare_find(arc.Arc[Query]) !
 wait_matches() ![]AnchorRange
 replace_all(&[]AnchorRange,&Query) !
}
pub struct Result {pub: matches int; find_ns i64; replaced int; replace_ns i64}
pub fn run(args &Args,mut host Host) !Result {
 if args.help{println(usage);return Result{}}
 content:=os.read_file(args.file) or {return error('failed to read input file: ${err.msg()}')}
 println('Read ${args.file} (${content.len} bytes)')
 query:=arc.new(Query{text:args.query.clone(),replacement:args.replacement.clone(),regex:args.regex,whole_word:args.whole_word,case_sensitive:args.case_sensitive})
 host.init_headless(content,800,600)!
 host.prepare_find(query.clone())!
 println('Finding matches...')
 mut timer:=time.new_stopwatch()
 matches:=host.wait_matches()!
 find:=timer.elapsed().nanoseconds()
 println('Found ${matches.len} matches in ${find} ns')
 mut count:=0
 mut replace_ns:=i64(0)
 if args.replacement!=none&&matches.len>0{
  count=if args.single{1}else{matches.len}
  println('Replacing ${count} matches...')
  timer=time.new_stopwatch()
  subset:=matches[..count].clone()
  host.replace_all(&subset,query.get())!
  replace_ns=timer.elapsed().nanoseconds()
  println('Replaced ${count} matches in ${replace_ns} ns')
 }
 return Result{matches:matches.len,find_ns:find,replaced:count,replace_ns:replace_ns}
}
