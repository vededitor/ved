module predictionollama

// Source comments: crates/edit_prediction/src/ollama.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L38: Fetches models from the Ollama server at `api_url` directly, independent
// L39: of the Assistant's Ollama language model provider. Only returns models
// L40: with a known completion prompt format, since edit predictions need
// L41: FIM-style models rather than chat models.
