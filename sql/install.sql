-- serverdepth_businesses | sql/install.sql
-- Run once on a fresh install. The resource also creates these tables
-- automatically on first start, so this file is for manual DB setup
-- or version-control reference.

SET NAMES utf8mb4;
SET time_zone = '+00:00';

-- ─────────────────────────────────────────────────────────────────────────────
-- businesses
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `businesses` (
    `id`               INT            NOT NULL AUTO_INCREMENT,
    `zone_id`          VARCHAR(50)    NOT NULL,
    `owner_citizenid`  VARCHAR(50)    NULL         DEFAULT NULL,
    `business_type`    VARCHAR(50)    NOT NULL,
    `business_name`    VARCHAR(100)   NOT NULL,
    `cash_balance`     INT            NOT NULL     DEFAULT 0,
    `upgrade_tier`     ENUM('basic','improved','premium')
                                      NOT NULL     DEFAULT 'basic',
    `purchased_at`     TIMESTAMP      NULL         DEFAULT NULL,
    `last_income_tick` TIMESTAMP      NULL         DEFAULT NULL,
    `last_wage_tick`   TIMESTAMP      NULL         DEFAULT NULL,
    `for_sale_price`   INT            NULL         DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_zone`  (`zone_id`),
    INDEX `idx_owner`     (`owner_citizenid`),
    INDEX `idx_type`      (`business_type`)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_unicode_ci
  COMMENT='Player-owned business zones';

-- ─────────────────────────────────────────────────────────────────────────────
-- business_npcs
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `business_npcs` (
    `id`          INT           NOT NULL AUTO_INCREMENT,
    `business_id` INT           NOT NULL,
    `role`        VARCHAR(50)   NOT NULL,
    `npc_name`    VARCHAR(100)  NOT NULL,
    `wage`        INT           NOT NULL,
    `happiness`   INT           NOT NULL DEFAULT 75,
    `hired_at`    TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_npc_business` (`business_id`),
    CONSTRAINT `fk_npc_business`
        FOREIGN KEY (`business_id`)
        REFERENCES `businesses` (`id`)
        ON DELETE CASCADE
        ON UPDATE CASCADE
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_unicode_ci
  COMMENT='NPC staff roster per business';

-- ─────────────────────────────────────────────────────────────────────────────
-- business_transactions
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS `business_transactions` (
    `id`              INT           NOT NULL AUTO_INCREMENT,
    `business_id`     INT           NOT NULL,
    `type`            ENUM(
        'income_tick',
        'customer_sale',
        'wage_payment',
        'withdrawal',
        'deposit',
        'tax',
        'purchase',
        'sale_received',
        'robbery_loss'
    )                               NOT NULL,
    `amount`          INT           NOT NULL COMMENT 'Positive = income, negative = expense',
    `actor_citizenid` VARCHAR(50)   NULL DEFAULT NULL,
    `notes`           VARCHAR(255)  NULL DEFAULT NULL,
    `created_at`      TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_txn_business` (`business_id`),
    INDEX `idx_txn_type`     (`type`),
    INDEX `idx_txn_created`  (`created_at`),
    CONSTRAINT `fk_txn_business`
        FOREIGN KEY (`business_id`)
        REFERENCES `businesses` (`id`)
        ON DELETE CASCADE
        ON UPDATE CASCADE
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_unicode_ci
  COMMENT='Full audit ledger for all business financial events';

-- ─────────────────────────────────────────────────────────────────────────────
-- Optional: pre-seed all zones as unowned rows.
-- The resource does this automatically, but you can run it manually too.
-- (Rows are INSERT IGNORE so re-running is safe.)
-- ─────────────────────────────────────────────────────────────────────────────
-- INSERT IGNORE INTO `businesses` (`zone_id`, `business_type`, `business_name`)
-- VALUES
--     ('bar_pillbox',           'bar',              'The Rusty Nail Bar'),
--     ('bar_vinewood',          'bar',              'Vinewood Lounge'),
--     ('carwash_strawberry',    'car_wash',         'Strawberry Auto Spa'),
--     ('carwash_ls',            'car_wash',         'LS Quick Clean'),
--     ('foodstand_mirror_park', 'food_stand',       'Mirror Park Bites'),
--     ('foodstand_downtown',    'food_stand',       'Downtown Dogs'),
--     ('laundromat_paleto',     'laundromat',       'Paleto Fresh Wash'),
--     ('laundromat_strawberry', 'laundromat',       'Strawberry Suds'),
--     ('tattoo_hawick',         'tattoo_parlor',    'Hawick Ink'),
--     ('tattoo_vespucci',       'tattoo_parlor',    'Vespucci Body Art'),
--     ('garage_benny',          'garage',           "Benny's Workshop"),
--     ('garage_sandy',          'garage',           'Sandy Shores Auto Repair'),
--     ('clothing_ponsonbys',    'clothing_store',   'Ponsonbys Boutique'),
--     ('clothing_suburban',     'clothing_store',   'Suburban Threads'),
--     ('convstore_strawberry',  'convenience_store','24/7 Strawberry'),
--     ('convstore_sandy',       'convenience_store','Sandy Shores Grab & Go');
