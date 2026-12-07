// SPDX-License-Identifier: GPL-3.0-or-later
module inputlatencyui

import math
import math.unsigned
import json2

pub const min_frames_to_report = u64(5000)
pub const min_draws_to_report = u64(1000)
pub const latency_bounds = [u64(1000000),2000000,4000000,8000000,16000000,33000000,100000000]
pub const frame_duration_buckets_ms = [u64(1),2,4,8,16,33,50,100,250,500,1000]
pub const frame_work_buckets_percent = [u64(25),50,75,100,150,200,400]
// Native HDR snapshots enter as sorted recorded buckets. value is HDR's
// value_iterated_to, not a newly sampled/rounded measurement.
pub struct HistogramBin { pub: value u64 count u64 lowest_equivalent ?u64 }
pub struct Histogram implements IClone { pub: bins []HistogramBin }
pub fn (hist &Histogram) len() u64 {mut total:=u64(0);for bin in hist.bins{total+=bin.count};return total}
pub fn (hist &Histogram) min() u64 {for bin in hist.bins{if bin.count>0{return bin.lowest_equivalent or { bin.value }}};return 0}
pub fn (hist &Histogram) max() u64 {for i:=hist.bins.len-1;i>=0;i--{if hist.bins[i].count>0{return hist.bins[i].value}};return 0}
pub fn (hist &Histogram) quantile(q f64) u64 {
 count:=hist.len();if count==0{return 0}
 mut target:=u64(math.ceil(q*f64(count)));if target==0{target=1}
 mut seen:=u64(0);for bin in hist.bins{seen+=bin.count;if seen>=target{return bin.value}};return hist.max()
}
pub fn (mut hist Histogram) subtract(earlier &Histogram) ! {
 mut counts:=map[u64]u64{}
 for bin in hist.bins{counts[bin.value]+=bin.count}
 for bin in earlier.bins{if counts[bin.value]<bin.count{return error('histogram subtraction underflow')};counts[bin.value]-=bin.count}
 mut result:=[]HistogramBin{cap:hist.bins.len}
 for bin in hist.bins{result<<HistogramBin{value:bin.value,count:counts[bin.value],lowest_equivalent:bin.lowest_equivalent};counts[bin.value]=0}
 hist=Histogram{bins:result}
}
pub fn histogram_bucket_counts(hist &Histogram,bounds &[]u64) []u64 {
 mut counted:=u64(0);mut counts:=[]u64{}
 for bound in bounds{mut cumulative:=u64(0);for bin in hist.bins{if (bin.lowest_equivalent or { bin.value })<=*bound{cumulative+=bin.count}};counts<<sub(cumulative,counted);if cumulative>counted{counted=cumulative}}
 counts<<sub(hist.len(),counted);return counts
}
pub struct InputLatencySnapshot implements IClone { pub: latency_histogram Histogram events_per_frame_histogram Histogram mid_draw_events_dropped u64 }
pub struct Timestamp implements IClone { pub: unix_seconds i64 nanoseconds u32 formatted string }
// Native Duration and Instant adapters retain subsecond precision and the full
// Rust u64-seconds Duration range before work bounds are clamped to u64 nanos.
pub struct Duration { pub: seconds u64 nanoseconds u32 }
pub fn duration_from_nanos(value u64) Duration {return Duration{seconds:value/1000000000,nanoseconds:u32(value%1000000000)}}
pub fn (duration &Duration) as_secs_f64() f64 {return f64(duration.seconds)+f64(duration.nanoseconds)/1000000000}
pub fn (duration &Duration) as_nanos() unsigned.Uint128 {return unsigned.uint128_from_64(duration.seconds).mul_64(1000000000).add_64(duration.nanoseconds)}
pub struct Instant { pub: seconds u64 nanoseconds u32 }
pub fn (now &Instant) elapsed_seconds(previous &Instant) u64 {
 if now.seconds<previous.seconds||(now.seconds==previous.seconds&&now.nanoseconds<previous.nanoseconds){return 0}
 elapsed:=now.seconds-previous.seconds
 return if now.nanoseconds<previous.nanoseconds{elapsed-1}else{elapsed}
}
fn report_elapsed(now &Timestamp,previous &Timestamp) i64 {
 if now.unix_seconds<=previous.unix_seconds{return 0}
 elapsed:=now.unix_seconds-previous.unix_seconds
 return if now.nanoseconds<previous.nanoseconds{elapsed-1}else{elapsed}
}
pub struct InputLatencyReportData {
pub:
 snapshot InputLatencySnapshot
 previous_snapshot ?InputLatencySnapshot
 previous_timestamp ?Timestamp
 timestamp Timestamp
 reported_by ?string
}
pub struct ReporterState { pub mut: previous_snapshot ?InputLatencySnapshot previous_timestamp ?Timestamp }
pub fn snapshot_input_latency_report(mut state ReporterState,snapshot InputLatencySnapshot,timestamp Timestamp,reported_by ?string) InputLatencyReportData {
 mut previous:=?InputLatencySnapshot(none)
 mut previous_time:=?Timestamp(none)
 if old:=state.previous_snapshot{previous=old.clone()}
 if old:=state.previous_timestamp{previous_time=old.clone()}
 result:=InputLatencyReportData{snapshot:snapshot.clone(),previous_snapshot:previous,previous_timestamp:previous_time,timestamp:timestamp.clone(),reported_by:reported_by}
 state.previous_snapshot=snapshot;state.previous_timestamp=timestamp
 return result
}
pub struct TelemetryBaseline { pub: instant Instant snapshot InputLatencySnapshot }
pub struct TelemetryReporterState { pub mut: previous map[u64]TelemetryBaseline }
pub struct TelemetryEvent { pub: event_type string properties map[string]json2.Any }
pub fn open_window_ids(windows &[]u64) map[u64]bool {mut result:=map[u64]bool{};for window in windows{result[*window]=true};return result}
pub fn report_input_latency_telemetry(mut state TelemetryReporterState,current InputLatencySnapshot,window_id u64,windows &[]u64,now Instant,measurement_version u64) ?TelemetryEvent {
 open:=open_window_ids(windows)
 for id in state.previous.keys(){if id !in open{state.previous.delete(id)}}
 mut latency:=current.latency_histogram.clone();mut coalesce:=current.events_per_frame_histogram.clone();mut elapsed:=u64(0)
 if previous:=state.previous[window_id]{latency.subtract(&previous.snapshot.latency_histogram) or{};coalesce.subtract(&previous.snapshot.events_per_frame_histogram) or{};elapsed=now.elapsed_seconds(&previous.instant)}
 total:=latency.len();if total<min_frames_to_report{return none}
 state.previous[window_id]=TelemetryBaseline{instant:now,snapshot:current}
 counts:=histogram_bucket_counts(&latency,&latency_bounds);coalesced:=histogram_bucket_counts(&coalesce,&[u64(1),2,3])
 return TelemetryEvent{event_type:'Latency Report',properties:{'frames_sub1':json2.Any(counts[0]),'frames_1to2':json2.Any(counts[1]),'frames_2to4':json2.Any(counts[2]),'frames_sub4':json2.Any(counts[0]+counts[1]+counts[2]),'frames_4to8':json2.Any(counts[3]),'frames_8to16':json2.Any(counts[4]),'frames_16to33':json2.Any(counts[5]),'frames_33to100':json2.Any(counts[6]),'total_frames':json2.Any(total),'frames_with_1_event':json2.Any(coalesced[0]),'frames_with_2_events':json2.Any(coalesced[1]),'frames_with_3_events':json2.Any(coalesced[2]),'report_window_seconds':json2.Any(elapsed),'measurement_version':json2.Any(measurement_version)}}
}
pub struct RefreshIntervalFrames implements IClone {
pub:
 refresh_interval ?Duration
 frames_drawn u64
 input_frames_on_time u64
 input_frames_late u64
 frames_on_time u64
 frames_late u64
 missed_refreshes u64
 frames_unmeasured u64
 work Histogram
 input_work Histogram
 draw_duration Histogram
}
pub fn (current &RefreshIntervalFrames) since(previous &RefreshIntervalFrames) RefreshIntervalFrames {
 mut work:=current.work.clone();work.subtract(&previous.work) or{}
 mut input_work:=current.input_work.clone();input_work.subtract(&previous.input_work) or{}
 mut draw:=current.draw_duration.clone();draw.subtract(&previous.draw_duration) or{}
 return RefreshIntervalFrames{refresh_interval:current.refresh_interval,frames_drawn:sub(current.frames_drawn,previous.frames_drawn),input_frames_on_time:sub(current.input_frames_on_time,previous.input_frames_on_time),input_frames_late:sub(current.input_frames_late,previous.input_frames_late),frames_on_time:sub(current.frames_on_time,previous.frames_on_time),frames_late:sub(current.frames_late,previous.frames_late),missed_refreshes:sub(current.missed_refreshes,previous.missed_refreshes),frames_unmeasured:sub(current.frames_unmeasured,previous.frames_unmeasured),work:work,input_work:input_work,draw_duration:draw}
}
pub struct FrameBaseline { pub: window_id u64 instant Instant frames RefreshIntervalFrames }
pub struct FrameDurationTelemetryState { pub mut: previous map[string]FrameBaseline }
pub struct GpuSpecs { pub: device_name string is_software_emulated bool }
pub struct MachineInfo { pub: gpu ?GpuSpecs cpu ?string root_entity_type_name string }
pub struct CpuNameCache { mut: initialized bool name string }
pub fn cpu_name(mut cache CpuNameCache,read fn () ?string) ?string {
 if !cache.initialized{cache.initialized=true;if brand:=read(){value:=brand.trim_space().clone();if value.len>0{cache.name=value}}}
 if cache.name.len>0{return cache.name.clone()};return none
}
pub fn report_frame_duration_telemetry(mut state FrameDurationTelemetryState,snapshot []RefreshIntervalFrames,window_id u64,windows &[]u64,now Instant,machine &MachineInfo,measurement_version u64) []TelemetryEvent {
 open:=open_window_ids(windows)
 for key in state.previous.keys(){if state.previous[key].window_id !in open{state.previous.delete(key)}}
 mut events:=[]TelemetryEvent{}
 for current in snapshot {
  suffix:=if interval:=current.refresh_interval{'${interval.seconds}:${interval.nanoseconds}'}else{'unknown'}
  key:='${window_id}:${suffix}'
  mut elapsed:=u64(0)
  mut frames:=current.clone()
  if previous:=state.previous[key]{frames=current.since(&previous.frames);elapsed=now.elapsed_seconds(&previous.instant)}
  if frames.frames_drawn<min_draws_to_report{continue}
  state.previous[key]=FrameBaseline{window_id:window_id,instant:now,frames:current.clone()}
  mut properties:={'refresh_interval_ms':json2.Any(json2.Null{}),'refresh_rate_hz':json2.Any(json2.Null{}),'frames_drawn':json2.Any(frames.frames_drawn),'input_frames_on_time':json2.Any(frames.input_frames_on_time),'input_frames_late':json2.Any(frames.input_frames_late),'frames_on_time':json2.Any(frames.frames_on_time),'frames_late':json2.Any(frames.frames_late),'missed_refreshes':json2.Any(frames.missed_refreshes),'frames_unmeasured':json2.Any(frames.frames_unmeasured),'gpu_name':json2.Any(json2.Null{}),'gpu_is_software_emulated':json2.Any(json2.Null{}),'cpu_name':json2.Any(json2.Null{}),'root_entity_type_name':json2.Any(machine.root_entity_type_name.clone()),'report_window_seconds':json2.Any(elapsed),'measurement_version':json2.Any(measurement_version)}
  if gpu:=machine.gpu{properties['gpu_name']=gpu.device_name.clone();properties['gpu_is_software_emulated']=gpu.is_software_emulated}
  if cpu:=machine.cpu{properties['cpu_name']=cpu.clone()}
  if interval:=frames.refresh_interval{
   properties['refresh_interval_ms']=interval.as_secs_f64()*1000
   properties['refresh_rate_hz']=if interval.seconds==0&&interval.nanoseconds==0{~u64(0)}else{u64(math.round(1/interval.as_secs_f64()))}
   mut bounds:=[]u64{}
   for percent in frame_work_buckets_percent{wide,_:=interval.as_nanos().mul_64(percent).quo_rem(unsigned.uint128_from_64(100));bounds<<if wide.hi>0{~u64(0)}else{wide.lo}}
   counts:=histogram_bucket_counts(&frames.work,&bounds);input_counts:=histogram_bucket_counts(&frames.input_work,&bounds)
   insert_buckets(mut properties,'work_pct',&frame_work_buckets_percent,&counts);insert_buckets(mut properties,'input_work_pct',&frame_work_buckets_percent,&input_counts)
  }
  mut bounds:=[]u64{};for milliseconds in frame_duration_buckets_ms{bounds<<milliseconds*1000000}
  draw:=histogram_bucket_counts(&frames.draw_duration,&bounds);insert_buckets(mut properties,'draw_ms',&frame_duration_buckets_ms,&draw)
  events<<TelemetryEvent{event_type:'Frame Duration Report',properties:properties}
 }
 return events
}
pub fn insert_buckets(mut properties map[string]json2.Any,prefix string,bounds &[]u64,counts &[]u64) {
 for index in 0 .. counts.len{name:=if index<bounds.len{'${prefix}_le_${bounds[index]}'}else{'${prefix}_gt_${if bounds.len>0{bounds[bounds.len-1]}else{u64(0)}}'};properties[name]=counts[index]}
}
fn sub(a u64,b u64) u64{return if a<b{u64(0)}else{a-b}}
pub fn format_input_latency_report(data &InputLatencyReportData) string{return format_report(data)}
pub struct Percentile { pub: label string quantile f64 }
pub fn percentiles() []Percentile{return [Percentile{'min  ',0},Percentile{'p50  ',0.50},Percentile{'p75  ',0.75},Percentile{'p90  ',0.90},Percentile{'p95  ',0.95},Percentile{'p99  ',0.99},Percentile{'p99.9',0.999},Percentile{'max  ',1}]}
pub struct ReportBuffer { pub mut: text string }
pub fn format_report(data &InputLatencyReportData) string {
 histogram:=&data.snapshot.latency_histogram;total:=histogram.len()
 if total==0{return 'No input latency samples recorded yet.\n\nTry typing or clicking in a buffer first.'}
 mut report:=ReportBuffer{text:'Input Latency Histogram\n=======================\nTimestamp: ${data.timestamp.formatted}\n'}
 if user:=data.reported_by{report.text+='Reported from ${user}\'s machine\n'}
 report.text+='Samples: ${total}\n'
 if data.snapshot.mid_draw_events_dropped>0{report.text+='Mid-draw events excluded: ${data.snapshot.mid_draw_events_dropped}\n'}
 values:=percentiles();write_latency_percentiles(mut report,'Percentiles',histogram,&values);write_latency_distribution(mut report,'Distribution',histogram)
 coalesce:=&data.snapshot.events_per_frame_histogram;coalesce_total:=coalesce.len()
 if coalesce_total>0 {
  report.text+='\nEvents coalesced per frame:\n'
  for p in values{value:=if p.quantile==0{coalesce.min()}else if p.quantile==1{coalesce.max()}else{coalesce.quantile(p.quantile)};report.text+='  ${p.label}: ${value:6} events\n'}
  report.text+='\nDistribution:\n'
  for bin in coalesce.bins{if bin.count==0||bin.value==0{continue};fraction:=f64(bin.count)/f64(coalesce_total);bar:='█'.repeat(int(fraction*30));report.text+='  ${bin.value:6} events: ${bin.count:6} (${fraction*100:5.1f}%) ${bar}\n'}
 }
 if previous:=data.previous_snapshot{if time:=data.previous_timestamp{
  previous_total:=previous.latency_histogram.len();delta_total:=total-previous_total
  elapsed:=report_elapsed(&data.timestamp,&time)
  report.text+='\nDelta Since Last Report\n-----------------------\nPrevious report: ${time.formatted} (${elapsed}s ago)\nNew samples: ${delta_total}\n'
  if delta_total>0{mut delta:=histogram.clone();delta.subtract(&previous.latency_histogram) or{};write_latency_percentiles(mut report,'Percentiles (new samples only)',&delta,&values);write_latency_distribution(mut report,'Distribution (new samples only)',&delta)}
 }}
 return report.text
}
pub fn write_latency_percentiles(mut report ReportBuffer,heading string,histogram &Histogram,values &[]Percentile) {
 report.text+='\n${heading}:\n'
 for p in values{value:=if p.quantile==0{histogram.min()}else if p.quantile==1{histogram.max()}else{histogram.quantile(p.quantile)};hz:=if value>0{1000000000/f64(value)}else{math.inf(1)};report.text+='  ${p.label}: ${f64(value)/1000000:8.2f}ms  (${hz:7.1f} Hz)\n'}
}
pub fn write_latency_distribution(mut report ReportBuffer,heading string,histogram &Histogram) {
 ranges:=['0–1ms','1–2ms','2–4ms','4–8ms','8–16ms','16–33ms','33–100ms','100ms+'];notes:=['(excellent)','(excellent)','(excellent)','(120fps)','(60fps)','(30fps)','','(sluggish)']
 bounds:=[u64(0),1000000,2000000,4000000,8000000,16000000,33000000,100000000,~u64(0)]
 total:=f64(histogram.len());report.text+='\n${heading}:\n'
 for i in 0 .. 8{mut count:=u64(0);for bin in histogram.bins{if bin.value>=bounds[i]&&bin.value<bounds[i+1]{count+=bin.count}};fraction:=if total>0{f64(count)/total}else{f64(0)};bar:='█'.repeat(int(fraction*30));range:=pad_left(&ranges[i],8);note:=pad_right(&notes[i],11);report.text+='  ${range}  ${note}: ${count:6} (${fraction*100:5.1f}%) ${bar}\n'}
}
fn pad_left(value &string,width int) string{return ' '.repeat(imax(0,width-value.runes().len))+*value}
fn pad_right(value &string,width int) string{return *value+' '.repeat(imax(0,width-value.runes().len))}
fn imax(a int,b int) int{return if a>b{a}else{b}}
