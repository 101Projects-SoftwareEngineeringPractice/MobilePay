CREATE DATABASE IF NOT EXISTS mobilepay CHARACTER SET utf8mb4;
CREATE DATABASE IF NOT EXISTS appAssets CHARACTER SET utf8mb4;

USE appAssets;

CREATE TABLE user_balance (
  id BIGINT NOT NULL AUTO_INCREMENT,
  user_id BIGINT NOT NULL,
  balance DECIMAL(18,2) NOT NULL DEFAULT 0.00,
  update_time DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_user_balance_user_id (user_id)
) ENGINE=InnoDB;

CREATE TABLE transfer_record (
  id BIGINT NOT NULL AUTO_INCREMENT,
  transfer_number VARCHAR(64) NOT NULL,
  user_id BIGINT NOT NULL,
  user_name VARCHAR(100) NOT NULL,
  type TINYINT NOT NULL,
  bank_card_id BIGINT NULL,
  target_id BIGINT NULL,
  target_type TINYINT NULL,
  target_name VARCHAR(100) NULL,
  biz_category TINYINT DEFAULT 4,
  amount DECIMAL(10,2) NULL,
  discount_amount DECIMAL(10,2) DEFAULT 0.00,
  actual_amount DECIMAL(10,2) NULL,
  complete_time DATETIME NULL,
  remark VARCHAR(255) NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uk_transfer_record_number (transfer_number)
) ENGINE=InnoDB;

CREATE TABLE funds_mutation (
  id VARCHAR(36) NOT NULL,
  payer_id BIGINT NOT NULL,
  operation_type VARCHAR(64) NOT NULL,
  idempotency_key VARCHAR(128) NOT NULL,
  request_fingerprint CHAR(64) NOT NULL,
  outcome VARCHAR(32) NOT NULL,
  amount DECIMAL(18,2) NOT NULL,
  resulting_balance DECIMAL(18,2) NULL,
  asset_ledger_entry_id BIGINT NULL,
  asset_ledger_entry_number VARCHAR(64) NULL,
  completed_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_funds_mutation_identity (payer_id, operation_type, idempotency_key),
  UNIQUE KEY uk_funds_mutation_ledger (asset_ledger_entry_id)
) ENGINE=InnoDB;

INSERT INTO user_balance (user_id, balance) VALUES (900001, 100.00), (900002, 100.00);

USE mobilepay;

CREATE TABLE payment_request (
 id VARCHAR(36) NOT NULL, payer_id BIGINT NOT NULL, operation_type VARCHAR(64) NOT NULL,
 idempotency_key VARCHAR(128) NOT NULL, request_fingerprint CHAR(64) NOT NULL,
 target_id BIGINT NOT NULL, target_name VARCHAR(100) NOT NULL, target_type INT NOT NULL,
 amount DECIMAL(18,2) NOT NULL, type INT NOT NULL, biz_category INT NOT NULL, state VARCHAR(32) NOT NULL,
  funds_mutation_id VARCHAR(36) NULL, payment_result_json TEXT NULL,
  lease_owner VARCHAR(64) NULL, lease_expires_at DATETIME(6) NULL,
 created_at DATETIME NOT NULL, updated_at DATETIME NOT NULL, PRIMARY KEY(id),
 UNIQUE KEY uk_payment_request_identity(payer_id,operation_type,idempotency_key),
  UNIQUE KEY uk_payment_request_funds_mutation(funds_mutation_id),
  KEY idx_payment_request_recovery(state,updated_at,lease_expires_at)
) ENGINE=InnoDB;

CREATE TABLE receipt_transaction (
  id BIGINT NOT NULL AUTO_INCREMENT,
  transaction_id VARCHAR(255) NOT NULL,
  payer_id BIGINT NOT NULL,
  receiver_id BIGINT NOT NULL,
  receiver_name VARCHAR(50) NOT NULL,
  amount DECIMAL(10,2) NOT NULL,
  receipt_code_id VARCHAR(20) NULL,
  `timestamp` DATETIME NOT NULL,
  create_time DATETIME DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_receipt_transaction_id (transaction_id)
) ENGINE=InnoDB;
