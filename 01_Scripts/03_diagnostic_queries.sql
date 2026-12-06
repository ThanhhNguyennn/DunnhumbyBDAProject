-- Run this line first to speed up the Stockpiling query (5B) below (36M rows)
CREATE INDEX IF NOT EXISTS idx_causal_lookup ON causal_data (PRODUCT_ID, STORE_ID, WEEK_NO);

-- 1. Spending increase/decrease polarization across 2,500 households (Year 1 vs Year 2)
SELECT
    SPEND_SEGMENT,
    COUNT(*) AS HH_COUNT,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS PCT_HH,
    ROUND(SUM(NET_REV_Y1), 2) AS REV_Y1,
    ROUND(SUM(NET_REV_Y2), 2) AS REV_Y2,
    ROUND(SUM(YOY_REV_CHANGE), 2) AS NET_CHANGE,
    ROUND(AVG(CAMPAIGNS_RECEIVED), 1) AS AVG_CAMPAIGNS,
    ROUND(AVG(COUPONS_REDEEMED), 1) AS AVG_REDEEMED
FROM dm_household_profile
GROUP BY SPEND_SEGMENT
ORDER BY NET_CHANGE ASC;

-- 2. Actual conversion effectiveness of the 3 campaign types (TypeA, TypeB, TypeC)
SELECT
    CAMPAIGN_TYPE,
    COUNT(*) AS NUM_CAMPAIGNS,
    SUM(TARGETED_HH) AS TOTAL_REACH,
    SUM(ISSUED_COUPONS_EST) AS EST_COUPONS_ISSUED,
    SUM(REDEEMED_COUPONS) AS TOTAL_REDEEMED,
    ROUND(SUM(REDEEMED_COUPONS) * 100.0 / NULLIF(SUM(ISSUED_COUPONS_EST), 0), 2) AS OVERALL_REDEMPTION_PCT
FROM v_clean_campaigns
GROUP BY CAMPAIGN_TYPE;

-- 3. Discount structure & Revenue leakage between Coupon vs Non-Coupon transactions (runs in 2 seconds)
SELECT
    IS_COUPON_USED,
    COUNT(*) AS LINE_ITEMS,
    ROUND(SUM(GROSS_SHELF_REV), 2) AS GROSS_REV,
    ROUND(SUM(NET_RETAILER_REV), 2) AS NET_REV,
    ROUND(SUM(LOYALTY_DISC_AMT + RETAILER_MATCH_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS RETAILER_SUBSIDY_PCT
FROM v_clean_transactions
GROUP BY IS_COUPON_USED;

-- 4. Inspect actual column names of the demographic table
SELECT * FROM hh_demographic LIMIT 5;

-- 5. Trade Promotion & Private vs. National Brand (Run directly on dm_category_execution)
-- Purpose: Measure display and mailer effectiveness and compare margin leakage between Private Label vs National Brand
SELECT
    BRAND,
    DISPLAY_STATUS,
    MAILER_STATUS,
    SUM(BASKETS) AS TOTAL_BASKETS,
    SUM(TOTAL_UNITS) AS TOTAL_UNITS,
    ROUND(SUM(GROSS_SHELF_REV), 2) AS GROSS_REV,
    ROUND(SUM(NET_RETAILER_REV), 2) AS NET_REV,
    ROUND(SUM(NET_RETAILER_REV) * 1.0 / NULLIF(SUM(BASKETS), 0), 2) AS NET_REV_PER_BASKET,
    ROUND(SUM(LOYALTY_DISC_AMT + RETAILER_MATCH_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS RETAILER_SUBSIDY_PCT
FROM dm_category_execution
WHERE BRAND IN ('National', 'Private')
GROUP BY BRAND, DISPLAY_STATUS, MAILER_STATUS
ORDER BY BRAND, NET_REV DESC;

-- 5B. Check weekly Stockpiling / Post-Promotion Dip phenomenon
-- Purpose: Compare weekly sales during deep promotions/mailers with sales in the following 2 weeks for the same product-store

WITH weekly_sales AS (
    SELECT
        t.PRODUCT_ID,
        t.STORE_ID,
        t.WEEK_NO,
        SUM(t.QUANTITY) AS QTY_SOLD,
        ROUND(SUM(t.NET_RETAILER_REV), 2) AS NET_REV,
        MAX(CASE WHEN c.DISPLAY_STATUS = 'On Display' OR c.MAILER_STATUS = 'In Mailer' THEN 1 ELSE 0 END) AS IS_PROMO_WEEK
    FROM v_clean_transactions t
    LEFT JOIN v_clean_causal c
        ON t.PRODUCT_ID = c.PRODUCT_ID
        AND t.STORE_ID = c.STORE_ID
        AND t.WEEK_NO = c.WEEK_NO
    GROUP BY t.PRODUCT_ID, t.STORE_ID, t.WEEK_NO
),
lag_lead AS (
    SELECT
        *,
        LAG(IS_PROMO_WEEK, 1) OVER (PARTITION BY PRODUCT_ID, STORE_ID ORDER BY WEEK_NO) AS PREV_1W_PROMO,
        LAG(IS_PROMO_WEEK, 2) OVER (PARTITION BY PRODUCT_ID, STORE_ID ORDER BY WEEK_NO) AS PREV_2W_PROMO
    FROM weekly_sales
)
SELECT
    CASE
        WHEN IS_PROMO_WEEK = 1 THEN '1. Promo Week (Active Display/Mailer)'
        WHEN PREV_1W_PROMO = 1 THEN '2. Post-Promo Week +1 (Dip Check)'
        WHEN PREV_2W_PROMO = 1 THEN '3. Post-Promo Week +2 (Dip Check)'
        ELSE '4. Baseline Non-Promo Week'
    END AS PROMO_PHASE,
    COUNT(*) AS PROD_STORE_WEEKS,
    ROUND(AVG(QTY_SOLD), 2) AS AVG_WEEKLY_UNITS,
    ROUND(AVG(NET_REV), 2) AS AVG_WEEKLY_NET_REV
FROM lag_lead
GROUP BY PROMO_PHASE
ORDER BY PROMO_PHASE;

-- 6. Basket-Level Incrementality (Measure true incrementality at the Basket level - BASKET_ID)
-- Purpose: Check whether coupon baskets drive additional full-price item purchases or strictly cherry-pick discounted items
WITH basket_summary AS (
    SELECT
        BASKET_ID,
        MAX(IS_COUPON_USED) AS HAS_COUPON_IN_BASKET,
        COUNT(*) AS TOTAL_ITEMS_IN_BASKET,
        SUM(CASE WHEN IS_COUPON_USED = 0 AND IS_LOYALTY_DISC_USED = 0 THEN 1 ELSE 0 END) AS FULL_PRICE_ITEMS,
        ROUND(SUM(GROSS_SHELF_REV), 2) AS BASKET_GROSS_REV,
        ROUND(SUM(NET_RETAILER_REV), 2) AS BASKET_NET_REV,
        ROUND(SUM(CASE WHEN IS_COUPON_USED = 0 THEN NET_RETAILER_REV ELSE 0 END), 2) AS NON_COUPON_ITEMS_REV
    FROM v_clean_transactions
    GROUP BY BASKET_ID
)
SELECT
    HAS_COUPON_IN_BASKET,
    COUNT(*) AS TOTAL_BASKETS,
    ROUND(AVG(TOTAL_ITEMS_IN_BASKET), 2) AS AVG_ITEMS_PER_BASKET,
    ROUND(AVG(FULL_PRICE_ITEMS), 2) AS AVG_FULL_PRICE_ITEMS,
    ROUND(AVG(BASKET_GROSS_REV), 2) AS AVG_BASKET_GROSS_REV,
    ROUND(AVG(BASKET_NET_REV), 2) AS AVG_BASKET_NET_REV,
    ROUND(AVG(NON_COUPON_ITEMS_REV), 2) AS AVG_NON_COUPON_REV_IN_BASKET
FROM basket_summary
GROUP BY HAS_COUPON_IN_BASKET;
-- 7. Campaign Lifecycle & Time-to-Redeem (Redemption timing dynamics within the campaign lifecycle)
-- Purpose: Find the saturation point in days post-campaign launch to determine optimal campaign duration
WITH redemption_lag AS (
    SELECT
        cd.DESCRIPTION AS CAMPAIGN_TYPE,
        cd.CAMPAIGN,
        (cd.END_DAY - cd.START_DAY + 1) AS CAMPAIGN_DURATION,
        (cr.DAY - cd.START_DAY) AS DAYS_SINCE_START
    FROM coupon_redempt cr
    JOIN campaign_desc cd ON cr.CAMPAIGN = cd.CAMPAIGN
    WHERE cr.DAY >= cd.START_DAY
)
SELECT
    CAMPAIGN_TYPE,
    CASE
        WHEN DAYS_SINCE_START <= 7 THEN '01. Week 1 (Days 0-7)'
        WHEN DAYS_SINCE_START <= 14 THEN '02. Week 2 (Days 8-14)'
        WHEN DAYS_SINCE_START <= 30 THEN '03. Days 15-30'
        WHEN DAYS_SINCE_START <= 45 THEN '04. Days 31-45'
        ELSE '05. After Day 45 (Tail)'
    END AS REDEMPTION_WINDOW,
    COUNT(*) AS REDEMPTIONS,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY CAMPAIGN_TYPE), 2) AS PCT_WITHIN_TYPE
FROM redemption_lag
GROUP BY CAMPAIGN_TYPE, REDEMPTION_WINDOW
ORDER BY CAMPAIGN_TYPE, REDEMPTION_WINDOW;
-- 8. Detailed breakdown of Net Revenue Leakage (Loyalty Discount vs. Retailer Coupon Match)
-- Purpose: Identify the source of retailer out-of-pocket leakage by transaction type and top categories
SELECT
    IS_COUPON_USED,
    IS_LOYALTY_DISC_USED,
    COUNT(*) AS LINE_ITEMS,
    ROUND(SUM(GROSS_SHELF_REV), 2) AS GROSS_SHELF_REV,
    ROUND(SUM(NET_RETAILER_REV), 2) AS NET_RETAILER_REV,
    ROUND(SUM(LOYALTY_DISC_AMT), 2) AS TOTAL_LOYALTY_DISC,
    ROUND(SUM(RETAILER_MATCH_AMT), 2) AS TOTAL_RETAILER_MATCH,
    ROUND(SUM(MFG_COUPON_AMT), 2) AS TOTAL_MFG_REIMBURSED,
    ROUND(SUM(LOYALTY_DISC_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS LOYALTY_DILUTION_PCT,
    ROUND(SUM(RETAILER_MATCH_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS MATCH_DILUTION_PCT
FROM v_clean_transactions
GROUP BY IS_COUPON_USED, IS_LOYALTY_DISC_USED
ORDER BY IS_COUPON_USED, IS_LOYALTY_DISC_USED;

--9 Department analysis
SELECT
    DEPARTMENT,
    ROUND(SUM(GROSS_SHELF_REV), 2) AS GROSS_REV,
    ROUND(SUM(NET_RETAILER_REV), 2) AS NET_REV,
    ROUND(SUM(LOYALTY_DISC_AMT + RETAILER_MATCH_AMT), 2) AS RETAILER_SUBSIDY,
    ROUND(SUM(LOYALTY_DISC_AMT + RETAILER_MATCH_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS SUBSIDY_PCT
FROM dm_category_execution
GROUP BY DEPARTMENT
ORDER BY RETAILER_SUBSIDY DESC
LIMIT 10;
--10
SELECT
    h.SPEND_SEGMENT,
    cd.DESCRIPTION AS CAMPAIGN_TYPE,
    COUNT(DISTINCT ct.HOUSEHOLD_KEY) AS HH_REACHED,
    COUNT(*) AS CAMPAIGN_EXPOSURES,
    COUNT(DISTINCT cr.HOUSEHOLD_KEY || '-' || cr.CAMPAIGN || '-' || cr.COUPON_UPC) AS REDEEMED_COUNT
FROM dm_household_profile h
JOIN campaign_table ct ON h.HOUSEHOLD_KEY = ct.HOUSEHOLD_KEY
JOIN campaign_desc cd ON ct.CAMPAIGN = cd.CAMPAIGN
LEFT JOIN coupon_redempt cr
    ON ct.HOUSEHOLD_KEY = cr.HOUSEHOLD_KEY
    AND ct.CAMPAIGN = cr.CAMPAIGN
WHERE h.SPEND_SEGMENT IN ('Growing (+10%)', 'Declining (-10%)', 'Stable')
GROUP BY h.SPEND_SEGMENT, cd.DESCRIPTION
ORDER BY h.SPEND_SEGMENT, cd.DESCRIPTION;