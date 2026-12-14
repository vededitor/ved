// SPDX-License-Identifier: GPL-3.0-or-later
module keptratebench

import strings
import time
import modules.agent.edit_prediction.keptrate
import modules.agent.edit_prediction.predictiontokenize

pub struct Inputs {
pub:
 base string
 predicted string
 final_text string
}
pub fn repeated_function_lines(line_count int) string{
 mut text:=strings.new_builder(line_count*40)
 for index in 0 .. line_count{text.writeln('fn helper_${index%16}() { value += old_name + 1; }')}
 return text.str()
}
pub fn localized_rename_inputs(line_count int) !Inputs{
 base:=repeated_function_lines(line_count)
 needle:='value += old_name + 1;'
 offset:=base.last_index(needle) or {return error('expected needle in synthetic input')}
 end:=offset+needle.len
 predicted:=base[..offset]+'value += very_long_predicted_name + 1;'+base[end..]
 final_text:=base[..offset]+'value += new_name + 1;'+base[end..]
 return Inputs{base:base,predicted:predicted,final_text:final_text}
}
pub fn identical_new_content_inputs(line_count int) Inputs{
 predicted:=repeated_function_lines(line_count)
 return Inputs{base:'',predicted:predicted.clone(),final_text:predicted}
}
pub fn repetitive_token_inputs(repetitions int) Inputs{
 return Inputs{base:'foo + foo + foo + foo + foo\n'.repeat(repetitions),predicted:'foo + foo + prediction_token + foo + foo\n'.repeat(repetitions),final_text:'foo + foo + kept_token + foo + foo\n'.repeat(repetitions)}
}
pub struct Case {
pub:
 group string
 parameter string
 count int
 inputs Inputs
}
pub fn cases() ![]Case{
 mut result:=[]Case{}
 for count in [128,512,2048]{
  text:=repeated_function_lines(count)
  result<<Case{group:'kept_rate/no_change',parameter:'lines',count:count,inputs:Inputs{base:text.clone(),predicted:text.clone(),final_text:text}}
 }
 for count in [128,512,2048]{result<<Case{group:'kept_rate/localized_rename',parameter:'lines',count:count,inputs:localized_rename_inputs(count)!}}
 for count in [128,512,2048]{result<<Case{group:'kept_rate/identical_addition',parameter:'lines',count:count,inputs:identical_new_content_inputs(count)}}
 for count in [64,256,1024]{result<<Case{group:'kept_rate/repetitive_tokens',parameter:'repetitions',count:count,inputs:repetitive_token_inputs(count)}}
 return result
}
// Benchmark inputs are constructed before measurement; the same borrowed
// strings are reused each iteration. The checksum consumes computed results.
pub struct Measurement {
pub:
 group string
 parameter string
 count int
 iterations int
 elapsed_ns i64
 checksum f64
}
pub fn measure(test_case &Case,iterations int,engine &keptrate.Engine) !Measurement{
 if iterations<1{return error('iterations must be positive')}
 mut checksum:=f64(0)
 watch:=time.new_stopwatch()
 for _ in 0 .. iterations{
  rate:=engine.compute_kept_rate(&test_case.inputs.base,&test_case.inputs.predicted,&test_case.inputs.final_text)
  checksum+=rate.kept_rate+rate.recall_rate+f64(rate.kept_chars)
 }
 return Measurement{group:test_case.group.clone(),parameter:test_case.parameter.clone(),count:test_case.count,iterations:iterations,elapsed_ns:watch.elapsed().nanoseconds(),checksum:checksum}
}
pub fn kept_rate_benchmark(iterations int) ![]Measurement{
 engine:=keptrate.Engine{tokenize:predictiontokenize.tokenize}
 inputs:=cases()!
 mut result:=[]Measurement{}
 for i in 0 .. inputs.len{result<<measure(&inputs[i],iterations,&engine)!}
 return result
}
