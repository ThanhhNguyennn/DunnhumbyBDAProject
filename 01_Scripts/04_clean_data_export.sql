-- ============================================================================
-- FILE: 04_export_dashboard_data.sql
-- PURPOSE: Export all 8 clean data tables for the 5-Tab Power BI Dashboard
--          into a single Excel (.xlsx) file (each SELECT query = 1 Sheet).
-- Prerequisite: Must have executed 02_prepare_data_marts.sql beforehand.
-- HOW TO EXPORT A SINGLE .XLSX FILE IN DBEAVER:
--   1. Highlight all 8 SELECT queries below (from Sheet 1 to Sheet 8).
--   2. Press Alt + X (Execute SQL Script) to run them all simultaneously.
--   3. Right-click on the result tab bar (Result 1..8) -> Export Data -> XLSX.
--   4. Choose to export all Result sets into a single .xlsx file and name each
--      sheet exactly according to the comments at the top of each query.
-- ============================================================================

-- Ensure indexes exist so queries run fast
CREATE INDEX IF NOT EXISTS idx_causal_lookup ON causal_data (PRODUCT_ID, STORE_ID, WEEK_NO);
CREATE INDEX IF NOT EXISTS idx_tx_hh ON transaction_data (HOUSEHOLD_KEY);
CREATE INDEX IF NOT EXISTS idx_tx_prod_store_wk ON transaction_data (PRODUCT_ID, STORE_ID, WEEK_NO);


-- ============================================================================
-- SHEET 1: dm_household_profile
-- Purpose: Tab 1 (Symptom - YoY by household segment), Tab 2B (Problem H3), Tab 4 (Solutions)
-- Scale: 2,500 rows (1 row / household)
-- ============================================================================
SELECT
    HOUSEHOLD_KEY,
    SPEND_SEGMENT,
    TOTAL_TRIPS,
    TRIPS_Y1,
    TRIPS_Y2,
    TOTAL_UNITS,
    TOTAL_GROSS_REV,
    TOTAL_NET_REV,
    NET_REV_Y1,
    NET_REV_Y2,
    YOY_REV_CHANGE,
    TOTAL_RETAILER_SUBSIDY,
    TOTAL_MFG_COUPON,
    CAMPAIGNS_RECEIVED,
    COUPONS_REDEEMED,
    HAS_DEMOGRAPHIC,
    CLASSIFICATION_1,
    CLASSIFICATION_2,
    CLASSIFICATION_3,
    CLASSIFICATION_4,
    CLASSIFICATION_5
FROM dm_household_profile
ORDER BY HOUSEHOLD_KEY;


-- ============================================================================
-- SHEET 2: dm_category_execution
-- Purpose: Tab 1 (Symptom - Slicer Department/Year & Waterfall),
--          Tab 2A (Problem H1 - Display/Mailer & Top Departments), Tab 4 (Solutions)
-- ============================================================================
SELECT
    DEPARTMENT,
    BRAND,
    FISCAL_YEAR,
    DISPLAY_STATUS,
    MAILER_STATUS,
    IS_COUPON_USED,
    LINE_ITEMS,
    BASKETS,
    TOTAL_UNITS,
    GROSS_SHELF_REV,
    NET_RETAILER_REV,
    LOYALTY_DISC_AMT,
    RETAILER_MATCH_AMT,
    ROUND(LOYALTY_DISC_AMT + RETAILER_MATCH_AMT, 2) AS TOTAL_RETAILER_SUBSIDY,
    MFG_COUPON_AMT
FROM dm_category_execution
ORDER BY DEPARTMENT, FISCAL_YEAR, BRAND;


-- ============================================================================
-- SHEET 3: discount_matrix
-- Purpose: Tab 1 (Waterfall Bridge), Tab 2B (Problem H3 - 97.18% Loyalty & $4.26 Leverage),
--          Tab 3 (Root Cause - 63.67% Double-Dipping), Tab 4 (Solutions)
-- ============================================================================
SELECT
    CASE
        WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) = 0
         AND ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) = 0 THEN 'No Coupon & No Loyalty'
        WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) = 0
         AND ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) > 0 THEN 'Loyalty Only (No Coupon)'
        WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) > 0
         AND ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) = 0 THEN 'Coupon Only (No Loyalty)'
        ELSE 'Double-Dipping (Coupon + Loyalty)'
    END AS PROMO_COMBINATION,

    COUNT(*) AS LINE_ITEMS,
    ROUND(SUM(GROSS_SHELF_REV), 2) AS GROSS_SHELF_REV,
    ROUND(SUM(NET_RETAILER_REV), 2) AS NET_RETAILER_REV,

    -- Use CASE WHEN to force erroneous amounts to 0 before SUM
    ROUND(SUM(CASE WHEN ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) = 0 THEN 0 ELSE LOYALTY_DISC_AMT END), 2) AS TOTAL_LOYALTY_DISC,
    ROUND(SUM(CASE WHEN ROUND(COALESCE(RETAILER_MATCH_AMT, 0), 2) = 0 THEN 0 ELSE RETAILER_MATCH_AMT END), 2) AS TOTAL_RETAILER_MATCH,
    ROUND(SUM(CASE WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) = 0 THEN 0 ELSE MFG_COUPON_AMT END), 2) AS TOTAL_MFG_REIMBURSED,

    -- Tính tổng Subsidy dựa trên số đã làm sạch
    ROUND(SUM(
        (CASE WHEN ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) = 0 THEN 0 ELSE LOYALTY_DISC_AMT END) +
        (CASE WHEN ROUND(COALESCE(RETAILER_MATCH_AMT, 0), 2) = 0 THEN 0 ELSE RETAILER_MATCH_AMT END)
    ), 2) AS TOTAL_RETAILER_SUBSIDY,

    -- Keep % metrics as is
    ROUND(SUM(LOYALTY_DISC_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS LOYALTY_DILUTION_PCT,
    ROUND(SUM(RETAILER_MATCH_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS MATCH_DILUTION_PCT,
    ROUND(SUM(LOYALTY_DISC_AMT + RETAILER_MATCH_AMT) * 100.0 / NULLIF(SUM(GROSS_SHELF_REV), 0), 2) AS TOTAL_SUBSIDY_PCT

FROM v_clean_transactions
GROUP BY
    CASE
        WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) = 0
         AND ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) = 0 THEN 'No Coupon & No Loyalty'

        WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) = 0
         AND ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) > 0 THEN 'Loyalty Only (No Coupon)'

        WHEN ROUND(COALESCE(MFG_COUPON_AMT, 0), 2) > 0
         AND ROUND(COALESCE(LOYALTY_DISC_AMT, 0), 2) = 0 THEN 'Coupon Only (No Loyalty)'

        ELSE 'Double-Dipping (Coupon + Loyalty)'
    END
ORDER BY PROMO_COMBINATION;

-- ============================================================================
-- SHEET 4: basket_incrementality
-- Purpose: Tab 2B (Problem H3 - Basket size $71.02 vs $27.04 & 5.01% coverage)
-- ============================================================================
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
    CASE WHEN HAS_COUPON_IN_BASKET = 1 THEN 'Coupon Basket' ELSE 'Non-Coupon Basket' END AS BASKET_TYPE,
    COUNT(*) AS TOTAL_BASKETS,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS PCT_OF_BASKETS,
    ROUND(AVG(TOTAL_ITEMS_IN_BASKET), 2) AS AVG_ITEMS_PER_BASKET,
    ROUND(AVG(FULL_PRICE_ITEMS), 2) AS AVG_FULL_PRICE_ITEMS,
    ROUND(AVG(BASKET_GROSS_REV), 2) AS AVG_BASKET_GROSS_REV,
    ROUND(AVG(BASKET_NET_REV), 2) AS AVG_BASKET_NET_REV,
    ROUND(AVG(NON_COUPON_ITEMS_REV), 2) AS AVG_NON_COUPON_REV_IN_BASKET
FROM basket_summary
GROUP BY HAS_COUPON_IN_BASKET
ORDER BY HAS_COUPON_IN_BASKET;
-- ============================================================================
-- SHEET 5: post_promo_dip
-- Purpose: Tab 2A (Problem H2 - Rule out post-promotion stockpiling hypothesis)
-- ============================================================================
WITH weekly_sales AS (
    SELECT
        t.PRODUCT_ID,
        t.STORE_ID,
        t.WEEK_NO,
        SUM(t.QUANTITY) AS QTY_SOLD,
        ROUND(SUM(t.NET_RETAILER_REV), 2) AS NET_REV,
        MAX(CASE WHEN c.DISPLAY_STATUS = 'On Display' OR c.MAILER_STATUS = 'In Mailer' THEN 1 ELSE 0 END) AS IS_PROMO_WEEK
    FROM v_clean_transactions t
    JOIN v_clean_product p ON t.PRODUCT_ID = p.PRODUCT_ID
    LEFT JOIN v_clean_causal c
        ON t.PRODUCT_ID = c.PRODUCT_ID
        AND t.STORE_ID = c.STORE_ID
        AND t.WEEK_NO = c.WEEK_NO
    WHERE p.DEPARTMENT NOT IN ('KIOSK-GAS', 'MISC SALES TRAN')
    GROUP BY t.PRODUCT_ID, t.STORE_ID, t.WEEK_NO
),
lag_lead AS (
    SELECT
        *,
        LAG(WEEK_NO, 1) OVER (PARTITION BY PRODUCT_ID, STORE_ID ORDER BY WEEK_NO) AS W_LAG1,
        LAG(IS_PROMO_WEEK, 1) OVER (PARTITION BY PRODUCT_ID, STORE_ID ORDER BY WEEK_NO) AS P_LAG1,
        LAG(WEEK_NO, 2) OVER (PARTITION BY PRODUCT_ID, STORE_ID ORDER BY WEEK_NO) AS W_LAG2,
        LAG(IS_PROMO_WEEK, 2) OVER (PARTITION BY PRODUCT_ID, STORE_ID ORDER BY WEEK_NO) AS P_LAG2
    FROM weekly_sales
)
SELECT
    CASE
        WHEN IS_PROMO_WEEK = 1 THEN '1. Promo Week (Active Display/Mailer)'
        WHEN (WEEK_NO - W_LAG1 = 1 AND P_LAG1 = 1) THEN '2. Post-Promo Week +1 (Dip Check)'
        WHEN (WEEK_NO - W_LAG2 = 2 AND P_LAG2 = 1) OR (WEEK_NO - W_LAG1 = 2 AND P_LAG1 = 1) THEN '3. Post-Promo Week +2 (Dip Check)'
        ELSE '4. Baseline Non-Promo Week'
    END AS PROMO_PHASE,
    COUNT(*) AS PROD_STORE_WEEKS,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS PCT_OF_OBSERVATIONS,
    ROUND(AVG(QTY_SOLD), 2) AS AVG_WEEKLY_UNITS,
    ROUND(AVG(NET_REV), 2) AS AVG_WEEKLY_NET_REV
FROM lag_lead
GROUP BY PROMO_PHASE
ORDER BY PROMO_PHASE;
-- ============================================================================
-- SHEET 6: campaign_summary
-- Purpose: Tab 3 (Root Cause 1 - TypeA 2.81% vs TypeB/C 0.98%) & Tab 4 (Solutions)
-- ============================================================================
SELECT
    CAMPAIGN_TYPE,
    COUNT(*) AS NUM_CAMPAIGNS,
    ROUND(AVG(DURATION_DAYS), 1) AS AVG_DURATION_DAYS,
    SUM(TARGETED_HH) AS TOTAL_REACH,
    SUM(REDEEMING_HH) AS TOTAL_REDEEMING_HH,
    SUM(ISSUED_COUPONS_EST) AS EST_COUPONS_ISSUED,
    SUM(REDEEMED_COUPONS) AS TOTAL_REDEEMED,
    ROUND(SUM(REDEEMED_COUPONS) * 100.0 / NULLIF(SUM(ISSUED_COUPONS_EST), 0), 2) AS OVERALL_REDEMPTION_PCT,
    ROUND(SUM(REDEEMED_COUPONS) * 1.0 / NULLIF(SUM(TARGETED_HH), 0), 4) AS REDEMPTIONS_PER_EXPOSURE
FROM v_clean_campaigns
GROUP BY CAMPAIGN_TYPE
ORDER BY CAMPAIGN_TYPE;
-- ============================================================================
-- SHEET 7: redemption_timing
-- Purpose: Tab 3 (Root Cause 3 - 30-day saturation point: 77.56% TypeA, 89.21% TypeB)
-- ============================================================================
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
-- ============================================================================
-- SHEET 8: segment_campaign_matrix
-- Purpose: Tab 3 (Root Cause 2 - 44.37% Declining households haven't received TypeA & 2.84x redemption rate)
-- ============================================================================
WITH seg_totals AS (
    SELECT SPEND_SEGMENT, COUNT(*) AS SEGMENT_TOTAL_HH
    FROM dm_household_profile
    GROUP BY SPEND_SEGMENT
),
hh_camp_redempt AS (
    SELECT
        HOUSEHOLD_KEY,
        CAMPAIGN,
        COUNT(DISTINCT COUPON_UPC) AS REDEEMED_COUPONS
    FROM coupon_redempt
    GROUP BY HOUSEHOLD_KEY, CAMPAIGN
)
SELECT
    h.SPEND_SEGMENT,
    s.SEGMENT_TOTAL_HH,
    cd.DESCRIPTION AS CAMPAIGN_TYPE,
    COUNT(DISTINCT ct.HOUSEHOLD_KEY) AS HH_REACHED,
    ROUND(COUNT(DISTINCT ct.HOUSEHOLD_KEY) * 100.0 / s.SEGMENT_TOTAL_HH, 2) AS REACH_PCT_OF_SEGMENT,
    COUNT(*) AS CAMPAIGN_EXPOSURES,
    COALESCE(SUM(r.REDEEMED_COUPONS), 0) AS REDEEMED_COUNT,
    ROUND(COALESCE(SUM(r.REDEEMED_COUPONS), 0) * 1.0 / NULLIF(COUNT(*), 0), 4) AS REDEMPTIONS_PER_EXPOSURE
FROM dm_household_profile h
JOIN seg_totals s ON h.SPEND_SEGMENT = s.SPEND_SEGMENT
JOIN campaign_table ct ON h.HOUSEHOLD_KEY = ct.HOUSEHOLD_KEY
JOIN campaign_desc cd ON ct.CAMPAIGN = cd.CAMPAIGN
LEFT JOIN hh_camp_redempt r
    ON ct.HOUSEHOLD_KEY = r.HOUSEHOLD_KEY
    AND ct.CAMPAIGN = r.CAMPAIGN
WHERE h.SPEND_SEGMENT IN ('Growing (+10%)', 'Declining (-10%)', 'Stable')
GROUP BY h.SPEND_SEGMENT, s.SEGMENT_TOTAL_HH, cd.DESCRIPTION
ORDER BY h.SPEND_SEGMENT, cd.DESCRIPTION;