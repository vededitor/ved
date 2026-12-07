module inputlatencyui
import json2
fn make_histogram(value u64,count u64) Histogram{return Histogram{bins:[HistogramBin{value:value,count:count}]}}
fn snapshot(count u64) InputLatencySnapshot{return InputLatencySnapshot{latency_histogram:make_histogram(2000000,count),events_per_frame_histogram:make_histogram(1,count)}}
fn test_independent_user_report_baselines_and_delta_text() {
 mut state:=ReporterState{}
 first:=snapshot_input_latency_report(mut state,snapshot(10),Timestamp{unix_seconds:10,formatted:'2026-01-01 00:00:10 UTC'},'alice')
 report:=format_input_latency_report(&first)
 assert report.contains('Samples: 10')&&report.contains("Reported from alice's machine")&&!report.contains('Delta Since')
 next:=snapshot_input_latency_report(mut state,snapshot(15),Timestamp{unix_seconds:15,formatted:'2026-01-01 00:00:15 UTC'},none)
 text:=format_input_latency_report(&next)
 assert text.contains('New samples: 5')&&text.contains('(5s ago)')&&text.contains('Percentiles (new samples only)')
 assert first.snapshot.latency_histogram.len()==10
}
fn test_latency_flush_threshold_retains_baseline_and_prunes_closed_windows() {
 mut state:=TelemetryReporterState{}
 assert report_input_latency_telemetry(mut state,snapshot(4999),1,&[u64(1)],Instant{seconds:100},2)==none
 assert state.previous.len==0
 event:=report_input_latency_telemetry(mut state,snapshot(5000),1,&[u64(1)],Instant{seconds:200},2) or {panic('flush')}
 assert property_u64(&event,'report_window_seconds')==0
 assert property_u64(&event,'frames_sub4')==5000
 assert report_input_latency_telemetry(mut state,snapshot(9999),1,&[u64(1)],Instant{seconds:300},2)==none
 next:=report_input_latency_telemetry(mut state,snapshot(10000),1,&[u64(1)],Instant{seconds:400},2) or {panic('second')}
 assert property_u64(&next,'report_window_seconds')==200
 assert property_u64(&next,'total_frames')==5000
 _=report_input_latency_telemetry(mut state,snapshot(0),2,&[u64(2)],Instant{seconds:500},2)
 assert state.previous.len==0
}
fn make_frames(interval ?u64,count u64) RefreshIntervalFrames{mut duration:=?Duration(none);if nanos:=interval{duration=duration_from_nanos(nanos)};return RefreshIntervalFrames{refresh_interval:duration,frames_drawn:count,frames_on_time:count,work:make_histogram(1000000,count),input_work:make_histogram(1000000,count),draw_duration:make_histogram(2000000,count)}}
fn test_frame_reports_split_refresh_intervals_and_omit_unknown_work() {
 mut state:=FrameDurationTelemetryState{}
 machine:=MachineInfo{root_entity_type_name:'Workspace',gpu:GpuSpecs{device_name:'gpu'},cpu:'cpu'}
 events:=report_frame_duration_telemetry(mut state,[make_frames(16666667,1000),make_frames(none,1000),make_frames(8333333,999)],7,&[u64(7)],Instant{seconds:100},&machine,3)
 assert events.len==2
 assert property_u64(&events[0],'refresh_rate_hz')==60
 assert 'work_pct_le_25' in events[0].properties
 assert 'work_pct_le_25' !in events[1].properties
 assert (events[1].properties['refresh_interval_ms'] or {panic("property")}) is json2.Null
 assert property_u64(&events[0],'draw_ms_le_2')==1000
 assert property_string(&events[0],'gpu_name')=='gpu'
}
fn test_hdr_equivalence_boundaries_and_format_exclusive_ranges() {
 hist:=Histogram{bins:[HistogramBin{value:1000007,lowest_equivalent:999992,count:2},HistogramBin{value:2000000,count:1}]}
 buckets:=histogram_bucket_counts(&hist,&[u64(1000000),1000001,2000000])
 assert buckets==[u64(2),0,1,0]
 assert hist.min()==999992&&hist.max()==2000000
 mut report:=ReportBuffer{}
 write_latency_distribution(mut report,'Distribution',&hist)
 assert report.text.contains('1–2ms')
 assert hist.quantile(0.5)==1000007
}
fn brand() ?string{return '  Example CPU  '}
fn wrong_brand() ?string{panic('cached CPU lookup ran twice')}
fn test_cpu_once_cache_and_empty_report() {
 mut cache:=CpuNameCache{}
 assert cpu_name(mut cache,brand) or {''}=='Example CPU'
 assert cpu_name(mut cache,wrong_brand) or {''}=='Example CPU'
 data:=InputLatencyReportData{}
 assert format_input_latency_report(&data)=='No input latency samples recorded yet.\n\nTry typing or clicking in a buffer first.'
}

fn property_u64(event &TelemetryEvent,key string) u64 {value:=event.properties[key] or {panic(key)};return match value {u64 {value} else {panic('not a u64')} }}
fn property_string(event &TelemetryEvent,key string) string {value:=event.properties[key] or {panic(key)};return match value {string {value.clone()} else {panic('not a string')} }}

fn test_subsecond_baselines_and_full_duration_range() {
 mut state:=TelemetryReporterState{}
 _=report_input_latency_telemetry(mut state,snapshot(5000),1,&[u64(1)],Instant{seconds:100,nanoseconds:900000000},1)
 event:=report_input_latency_telemetry(mut state,snapshot(10000),1,&[u64(1)],Instant{seconds:101,nanoseconds:100000000},1) or {panic('event')}
 assert property_u64(&event,'report_window_seconds')==0
 mut reports:=ReporterState{}
 _=snapshot_input_latency_report(mut reports,snapshot(1),Timestamp{unix_seconds:100,nanoseconds:900000000},none)
 data:=snapshot_input_latency_report(mut reports,snapshot(2),Timestamp{unix_seconds:101,nanoseconds:100000000},none)
 assert format_input_latency_report(&data).contains('(0s ago)')
 mut frames:=FrameDurationTelemetryState{}
 snapshot:=[RefreshIntervalFrames{refresh_interval:Duration{seconds:~u64(0),nanoseconds:999999999},frames_drawn:1000,work:make_histogram(~u64(0),1000)}]
 events:=report_frame_duration_telemetry(mut frames,snapshot,1,&[u64(1)],Instant{},&MachineInfo{},1)
 assert events.len==1&&property_u64(&events[0],'work_pct_le_25')==1000&&property_u64(&events[0],'refresh_rate_hz')==0
}
