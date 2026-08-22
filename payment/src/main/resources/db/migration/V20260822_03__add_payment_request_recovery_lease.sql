ALTER TABLE payment_request
    ADD COLUMN lease_owner VARCHAR(64) NULL AFTER payment_result_json,
    ADD COLUMN lease_expires_at DATETIME(6) NULL AFTER lease_owner,
    ADD INDEX idx_payment_request_recovery (state, updated_at, lease_expires_at);
