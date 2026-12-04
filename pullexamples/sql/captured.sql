SELECT
    ep_request_id AS request_id,
    device_id AS device_id,
    requested_at::string AS continuation_time,
    requested_at::string AS time,
    input_payload AS input,
    settled_editable_region AS settled_editable_region,
    example_payload AS example,
    zed_version AS zed_version
FROM ZED_DBT.DBT_PROD.fct_edit_prediction_examples
WHERE settled_editable_region IS NOT NULL
    AND example_payload IS NOT NULL
    AND requested_at > TRY_TO_TIMESTAMP_NTZ(?)
    AND (? IS NULL OR (
        COALESCE(TRY_CAST(SPLIT_PART(zed_version, '.', 1) AS INTEGER), 0) * 1000000
        + COALESCE(TRY_CAST(SPLIT_PART(zed_version, '.', 2) AS INTEGER), 0) * 1000
        + COALESCE(TRY_CAST(SPLIT_PART(SPLIT_PART(zed_version, '.', 3), '+', 1) AS INTEGER), 0)
    ) >= ?)
ORDER BY requested_at ASC
LIMIT ?
OFFSET ?
