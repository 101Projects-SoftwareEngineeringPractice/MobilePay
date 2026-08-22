CREATE TABLE `funds_mutation` (
  `id` varchar(36) NOT NULL COMMENT 'Funds Mutation stable identifier',
  `payer_id` bigint NOT NULL,
  `operation_type` varchar(64) NOT NULL,
  `idempotency_key` varchar(128) NOT NULL,
  `request_fingerprint` char(64) NOT NULL,
  `outcome` varchar(32) NOT NULL,
  `amount` decimal(18,2) NOT NULL,
  `resulting_balance` decimal(18,2) DEFAULT NULL,
  `asset_ledger_entry_id` bigint DEFAULT NULL,
  `asset_ledger_entry_number` varchar(64) DEFAULT NULL,
  `completed_at` datetime DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_funds_mutation_identity` (`payer_id`,`operation_type`,`idempotency_key`),
  UNIQUE KEY `uk_funds_mutation_ledger` (`asset_ledger_entry_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
