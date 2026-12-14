// SPDX-License-Identifier: Apache-2.0
module benchmetrics

import sync.arc

pub enum MeasurementKind {
	wall_time
	hardware
	resource
	allocation
	external
}

// A genuinely external Criterion Measurement may carry any native intermediate
// owner in Snapshot.native. Local counters never delegate their arithmetic.
pub struct ExternalMeasurement implements Owned, Drop {
pub:
	resource NativeHandle
	format   CountFormatter
	begin    fn (&NativeResource) Snapshot       = missing_measurement_start
	finish   fn (&NativeResource, &Snapshot) f64 = missing_measurement_end
}

@[markused]
pub fn (mut value ExternalMeasurement) drop() {
	value.resource.drop()
	value.format.drop()
}

fn missing_measurement_start(_ &NativeResource) Snapshot {
	panic('Criterion Measurement.start adapter unavailable')
}

fn missing_measurement_end(_ &NativeResource, _ &Snapshot) f64 {
	panic('Criterion Measurement.end adapter unavailable')
}

pub struct Measurement implements Owned, Drop {
pub:
	kind MeasurementKind
pub mut:
	hardware       []HardwareCounter
	resource       []ResourceCounter
	allocation     []AllocationCounter
	external       []ExternalMeasurement
	wall_host      []arc.Arc[Host]
	wall_formatter CountFormatter
}

pub fn wall_time(host &arc.Arc[Host]) Measurement {
	return Measurement{ kind: .wall_time, wall_host: [host.clone()], wall_formatter: CountFormatter{ kind: .wall_time, unit: 'ns' } }
}

pub fn hardware_measurement(counter HardwareCounter) Measurement {
	return Measurement{ kind: .hardware, hardware: [counter] }
}

pub fn resource_measurement(counter ResourceCounter) Measurement {
	return Measurement{ kind: .resource, resource: [counter] }
}

pub fn allocation_measurement(counter AllocationCounter) Measurement {
	return Measurement{ kind: .allocation, allocation: [counter] }
}

pub fn external_measurement(counter ExternalMeasurement) Measurement {
	return Measurement{ kind: .external, external: [counter] }
}

@[markused]
pub fn (mut value Measurement) drop() {
	value.hardware.clear()
	value.resource.clear()
	value.allocation.clear()
	value.external.clear()
	value.wall_host.clear()
	unsafe {
		value.hardware.free()
		value.resource.free()
		value.allocation.free()
		value.external.free()
		value.wall_host.free()
	}
	value.wall_formatter.drop()
}

pub fn (value &Measurement) start() Snapshot {
	return match value.kind {
		.wall_time {
			Snapshot{ value: value.wall_host[0].get().now_ns(value.wall_host[0].get().resource.resource()) }
		}
		.hardware { value.hardware[0].start() }
		.resource { Snapshot{ value: value.resource[0].start() } }
		.allocation { Snapshot{ value: value.allocation[0].start() } }
		.external { value.external[0].begin(value.external[0].resource.resource()) }
	}
}

pub fn (mut value Measurement) end(initial Snapshot) f64 {
	mut snapshot := initial
	defer { snapshot.drop() }
	return match value.kind {
		.wall_time {
			f64(sat_sub(value.wall_host[0].get().now_ns(value.wall_host[0].get().resource.resource()), snapshot.value))
		}
		.hardware { value.hardware[0].end(snapshot.clone()) }
		.resource { value.resource[0].end(snapshot.value) }
		.allocation { value.allocation[0].end(snapshot.value) }
		.external { value.external[0].finish(value.external[0].resource.resource(), &snapshot) }
	}
}

pub fn (value &Measurement) formatter() CountFormatter {
	return match value.kind {
		.wall_time { value.wall_formatter.clone() }
		.hardware { value.hardware[0].format.clone() }
		.resource { value.resource[0].format.clone() }
		.allocation { value.allocation[0].format.clone() }
		.external { value.external[0].format.clone() }
	}
}

struct ErasedCell implements Owned, Drop {
mut:
	measurement  Measurement
	intermediate []Snapshot
}

@[markused]
fn (mut cell ErasedCell) drop() {
	cell.measurement.drop()
	cell.intermediate.clear()
	unsafe { cell.intermediate.free() }
}

pub struct ErasedMeasurement implements Owned, IClone, Drop {
	inner arc.Arc[ErasedCell]
}

pub fn erased_measurement(measurement Measurement) ErasedMeasurement {
	return ErasedMeasurement{ inner: arc.new(ErasedCell{ measurement: measurement }) }
}

pub fn (value &ErasedMeasurement) clone() ErasedMeasurement {
	return ErasedMeasurement{ inner: value.inner.clone() }
}

@[markused]
pub fn (mut value ErasedMeasurement) drop() { value.inner.drop() }

pub fn (value &ErasedMeasurement) start() {
	mut cell := unsafe { value.inner.get() }
	mut snapshot := cell.measurement.start()
	defer { snapshot.drop() }
	previous := cell.intermediate.len > 0
	cell.intermediate.clear()
	cell.intermediate << snapshot.clone()
	assert !previous, 'Measurement::start called again before Measurement::end'
}

pub fn (value &ErasedMeasurement) end() f64 {
	mut cell := unsafe { value.inner.get() }
	assert cell.intermediate.len == 1, 'Measurement::end called without a matching Measurement::start'
	return cell.measurement.end(cell.intermediate.pop())
}

pub fn (value &ErasedMeasurement) formatter() CountFormatter {
	return value.inner.get().measurement.formatter()
}

pub struct SecondaryMetric implements Owned, Drop {
pub:
	name        string
	measurement ErasedMeasurement
pub mut:
	total f64
}

@[markused]
pub fn (mut metric SecondaryMetric) drop() {
	metric.measurement.drop()
	unsafe { metric.name.free() }
}

pub struct RatioMetric implements Owned, IClone {
pub:
	name        string
	numerator   string
	denominator string
}

pub struct SecondaryMeasurements implements Owned, Drop {
pub mut:
	metrics       []arc.Arc[SecondaryMetric]
	ratios        []RatioMetric
	primary_name  string = primary_metric_name
	primary_total f64
}

@[markused]
pub fn (mut values SecondaryMeasurements) drop() {
	values.metrics.clear()
	values.ratios.clear()
	unsafe {
		values.metrics.free()
		values.ratios.free()
		values.primary_name.free()
	}
}

pub struct MetricTotal implements Owned, Drop {
pub:
	metric arc.Arc[SecondaryMetric]
	total  f64
}

@[markused]
pub fn (mut total MetricTotal) drop() { total.metric.drop() }

pub struct Totals implements Owned, Drop {
pub mut:
	values []MetricTotal
}

@[markused]
pub fn (mut totals Totals) drop() {
	totals.values.clear()
	unsafe { totals.values.free() }
}

pub fn (values &SecondaryMeasurements) take_totals() Totals {
	mut result := []MetricTotal{}
	for index in 0 .. values.metrics.len {
		owner := &values.metrics[index]
		mut metric := unsafe { owner.get() }
		result << MetricTotal{ metric: owner.clone(), total: metric.total }
		metric.total = 0
	}
	return Totals{ values: result }
}

pub struct PrimaryTotal implements Owned, Drop {
pub:
	name  string
	total f64
}

@[markused]
pub fn (mut total PrimaryTotal) drop() {
	unsafe { total.name.free() }
}

pub fn (mut values SecondaryMeasurements) take_primary_total() PrimaryTotal {
	total := values.primary_total
	values.primary_total = 0
	return PrimaryTotal{ name: values.primary_name.clone(), total: total }
}

struct ActiveBox {
mut:
	owner arc.Arc[SecondaryMeasurements]
}

fn release_active(raw voidptr) {
	mut box := unsafe { &ActiveBox(raw) }
	box.owner.drop()
	C.bm_box_free(raw)
}

fn set_active(owner &arc.Arc[SecondaryMeasurements]) {
	// The native TLS owns this real Arc until replacement or thread exit.
	mut box := unsafe { &ActiveBox(C.bm_box_alloc(sizeof(ActiveBox))) }
	box.owner = owner.clone()
	C.bm_active_set(voidptr(box), release_active)
}

pub fn clear_active_secondaries() { C.bm_active_set(unsafe { nil }, release_active) }

pub struct ActiveSecondaries implements Owned, Drop {
pub mut:
	values []arc.Arc[SecondaryMeasurements]
}

@[markused]
pub fn (mut active ActiveSecondaries) drop() {
	active.values.clear()
	unsafe { active.values.free() }
}

pub fn active_secondaries() ActiveSecondaries {
	raw := C.bm_active_get()
	if isnil(raw) { return ActiveSecondaries{} }
	box := unsafe { &ActiveBox(raw) }
	return ActiveSecondaries{ values: [box.owner.clone()] }
}
