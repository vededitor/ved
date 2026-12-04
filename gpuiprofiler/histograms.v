// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import sync.arc

// hdrhistogram owns native histograms. clone_handle must copy all counts and
// precision into a distinct allocation, never retain the same mutable handle.
pub struct HistogramFactory implements IClone, Drop {
pub mut:
	resource arc.Arc[NativeResource]
pub:
	create        fn (&NativeResource, int) !u64          = missing_histogram_create
	clone_handle  fn (&NativeResource, u64) u64           = missing_histogram_clone
	close         fn (&NativeResource, u64)               = missing_histogram_close
	record        fn (&NativeResource, u64, u64) !        = missing_histogram_record
	count_between fn (&NativeResource, u64, u64, u64) u64 = missing_histogram_count
	length        fn (&NativeResource, u64) u64           = missing_histogram_length
	subtract      fn (&NativeResource, u64, u64) !        = missing_histogram_subtract
	log           fn (&NativeResource, &string)           = histogram_log
}

fn (mut factory HistogramFactory) drop() { factory.resource.drop() }

pub fn placeholder_histogram_factory() HistogramFactory {
	return HistogramFactory{ resource: empty_resource() }
}

pub struct Histogram implements IClone, Drop {
mut:
	factory HistogramFactory
	handle  u64
	active  bool
}

pub fn new_histogram(factory &HistogramFactory, significant_digits int) !Histogram {
	handle := factory.create(factory.resource.get(), significant_digits)!
	return Histogram{ factory: factory.clone(), handle: handle, active: true }
}

fn (mut histogram Histogram) drop() {
	if histogram.active {
		histogram.factory.close(histogram.factory.resource.get(), histogram.handle)
		histogram.factory.drop()
		histogram.active = false
	}
}

pub fn (histogram &Histogram) clone() Histogram {
	assert histogram.active
	handle := histogram.factory.clone_handle(histogram.factory.resource.get(), histogram.handle)
	return Histogram{ factory: histogram.factory.clone(), handle: handle, active: true }
}

pub fn (mut histogram Histogram) record(value u64) ! {
	if !histogram.active { return error('gpuiprofiler: histogram is not initialized') }
	histogram.factory.record(histogram.factory.resource.get(), histogram.handle, value)!
}

pub fn (histogram &Histogram) count_between(low u64, high u64) u64 {
	assert histogram.active
	return histogram.factory.count_between(histogram.factory.resource.get(), histogram.handle, low, high)
}

pub fn (histogram &Histogram) len() u64 {
	assert histogram.active
	return histogram.factory.length(histogram.factory.resource.get(), histogram.handle)
}

pub fn (mut histogram Histogram) subtract(earlier &Histogram) ! {
	if !histogram.active || !earlier.active {
		return error('gpuiprofiler: histogram is not initialized')
	}
	if histogram.factory.resource.get().id != earlier.factory.resource.get().id {
		return error('gpuiprofiler: cannot subtract histograms from different native contexts')
	}
	histogram.factory.subtract(histogram.factory.resource.get(), histogram.handle, earlier.handle)!
}

fn (histogram &Histogram) log_error(message &string) {
	histogram.factory.log(histogram.factory.resource.get(), message)
}

pub fn histogram_bucket_counts(histogram &Histogram, upper_bounds []u64) []u64 {
	mut counted := u64(0)
	mut counts := []u64{}
	for bound in upper_bounds {
		// Adjacent HDR bounds can address the same internal bucket. Cumulative
		// counts avoid counting it twice, including non-increasing bounds.
		cumulative := histogram.count_between(0, bound)
		counts << frame_saturating_sub(cumulative, counted)
		if cumulative > counted { counted = cumulative }
	}
	counts << frame_saturating_sub(histogram.len(), counted)
	return counts
}

pub fn record_duration(mut histogram Histogram, duration Duration) {
	histogram.record(duration.as_nanos_u64_saturating()) or {
		message := 'failed to record frame duration: ${err.msg()}'
		histogram.log_error(&message)
	}
}

fn subtract_frame_histograms(current &Histogram, earlier &Histogram) Histogram {
	mut delta := current.clone()
	delta.subtract(earlier) or {
		message := 'failed to subtract frame histograms: ${err.msg()}'
		current.log_error(&message)
		return current.clone()
	}
	return delta
}

fn frame_saturating_sub(value u64, earlier u64) u64 {
	return if value < earlier { 0 } else { value - earlier }
}

fn missing_histogram_create(_ &NativeResource, _ int) !u64 {
	return error('gpuiprofiler: connect hdrhistogram.Histogram.new')
}

fn missing_histogram_clone(_ &NativeResource, _ u64) u64 {
	panic('gpuiprofiler: connect hdrhistogram.Histogram.clone')
}

fn missing_histogram_close(_ &NativeResource, _ u64) {
	panic('gpuiprofiler: connect hdrhistogram.Histogram.drop')
}

fn missing_histogram_record(_ &NativeResource, _ u64, _ u64) ! {
	return error('gpuiprofiler: connect hdrhistogram.Histogram.record')
}

fn missing_histogram_count(_ &NativeResource, _ u64, _ u64, _ u64) u64 {
	panic('gpuiprofiler: connect hdrhistogram.Histogram.count_between')
}

fn missing_histogram_length(_ &NativeResource, _ u64) u64 {
	panic('gpuiprofiler: connect hdrhistogram.Histogram.len')
}

fn missing_histogram_subtract(_ &NativeResource, _ u64, _ u64) ! {
	return error('gpuiprofiler: connect hdrhistogram.Histogram.subtract')
}

fn histogram_log(_ &NativeResource, message &string) { eprintln(*message) }
