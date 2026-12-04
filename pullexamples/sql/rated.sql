SELECT
    ep_request_id AS request_id,
    rated_inputs AS inputs,
    rated_output AS output,
    settled_editable_region AS settled_editable_region,
    rating AS rating,
    feedback AS feedback,
    device_id AS device_id,
    requested_at::string AS continuation_time,
    requested_at::string AS time,
    NULL AS experiment_name,
    NULL AS environment,
    zed_version AS zed_version
FROM ZED_DBT.DBT_PROD.fct_edit_prediction_examples
WHERE rating IS NOT NULL
    AND (? IS NULL OR rating = ?)
    AND requested_at > TRY_TO_TIMESTAMP_NTZ(?)
    AND rated_inputs IS NOT NULL
    AND rated_inputs:cursor_excerpt IS NOT NULL
    AND rated_output IS NOT NULL
ORDER BY requested_at ASC
LIMIT ?
OFFSET ?
