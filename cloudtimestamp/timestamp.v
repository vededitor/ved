module cloudtimestamp

import time
import json

// Source: crates/cloud_api_types/src/timestamp.rs (rank 1301).
// A timestamp with a serialized representation in RFC 3339 format.
pub struct Timestamp {
pub:
	datetime time.Time
}

pub fn new(datetime time.Time) Timestamp {
	return Timestamp{datetime: time.unix_nanosecond(datetime.unix(), datetime.nanosecond)}
}

pub fn from_datetime(datetime time.Time) Timestamp {
	return new(datetime)
}

pub fn from_naive_datetime(datetime time.Time) Timestamp {
	// Naive wall-clock fields are interpreted as UTC, not as local time.
	return Timestamp{datetime: datetime.as_utc()}
}

pub fn (timestamp &Timestamp) serialize() string {
	return json.encode(timestamp.datetime.format_rfc3339())
}

pub fn deserialize(encoded &string) !Timestamp {
	value := json.decode(string, *encoded)!
	datetime := time.parse_rfc3339(value)!
	return new(datetime)
}
