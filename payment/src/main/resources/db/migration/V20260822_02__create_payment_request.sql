CREATE TABLE payment_request (
 id VARCHAR(36) NOT NULL, payer_id BIGINT NOT NULL, operation_type VARCHAR(64) NOT NULL,
 idempotency_key VARCHAR(128) NOT NULL, request_fingerprint CHAR(64) NOT NULL,
 target_id BIGINT NOT NULL, target_name VARCHAR(100) NOT NULL, target_type INT NOT NULL,
 amount DECIMAL(18,2) NOT NULL, type INT NOT NULL, biz_category INT NOT NULL, state VARCHAR(32) NOT NULL,
 funds_mutation_id VARCHAR(36) NULL, payment_result_json TEXT NULL,
 created_at DATETIME NOT NULL, updated_at DATETIME NOT NULL, PRIMARY KEY(id),
 UNIQUE KEY uk_payment_request_identity(payer_id,operation_type,idempotency_key),
 UNIQUE KEY uk_payment_request_funds_mutation(funds_mutation_id)
) ENGINE=InnoDB;
