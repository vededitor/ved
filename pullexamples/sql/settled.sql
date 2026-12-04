SELECT
    ep_request_id AS request_id,
    device_id AS device_id,
    requested_at::string AS continuation_time,
    requested_at::string AS time,
    input_payload AS input,
    requested_output AS requested_output,
    settled_editable_region AS settled_editable_region,
    requested_format AS requested_format,
    zed_version AS zed_version
FROM ZED_DBT.DBT_PROD.fct_edit_prediction_examples
WHERE settled_editable_region IS NOT NULL
    AND requested_at > TRY_TO_TIMESTAMP_NTZ(?)
ORDER BY requested_at ASC
LIMIT ?
OFFSET ?
