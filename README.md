## Data Architecture & Schema Reference
### 1. Standardized Views (Logical Cleaning Layer)
| Object Name | Grain / Primary Key | Business Meaning & Key Engineered Metrics |
| :--- | :--- | :--- |
| **`v_clean_product`** | `PRODUCT_ID` | Standardized product catalog replacing missing text attributes (`DEPARTMENT`, `COMMODITY_DESC`, `SUB_COMMODITY_DESC`, `BRAND`, `PRODUCT_SIZE`) with `'UNKNOWN'`. |
| **`v_clean_transactions`** | Transaction Line Item (`BASKET_ID` + `PRODUCT_ID`) | Valid positive sales records (`SALES_VALUE > 0`, `QUANTITY > 0`) split into `Year 1` (`WEEK_NO <= 51`) and `Year 2` (`WEEK_NO >= 52`). Separates financial flows into **Gross Shelf Revenue** (`GROSS_SHELF_REV`), **Net Retailer Revenue** (`NET_RETAILER_REV`), **Customer Out-of-Pocket Paid** (`CUSTOMER_PAID_AMT`), and binary flags (`IS_COUPON_USED`, `IS_LOYALTY_DISC_USED`). |
| **`v_clean_causal`** | `PRODUCT_ID` + `STORE_ID` + `WEEK_NO` | Normalized store-level promotional execution flags converting raw codes into binary statuses: `DISPLAY_STATUS` (`No Display` vs. `On Display`) and `MAILER_STATUS` (`No Mailer` vs. `In Mailer`). |
| **`v_clean_campaigns`** | `CAMPAIGN` | Campaign-level reach and true conversion table. Estimates actual issued coupons (`ISSUED_COUPONS_EST`) using the User Guide rule (`16 coupons/household` for personalized `TypeA`; full pool size for `TypeB`/`TypeC`) to compute both household conversion (`HH_CONVERSION_PCT`) and true coupon redemption rate (`COUPON_REDEMPTION_PCT`). |

---

### 2. Analytical Data Marts (Aggregated Physical Tables for EDA & BI)

| Object Name | Grain / Primary Key | Business Meaning & Key Engineered Metrics |
| :--- | :--- | :--- |
| **`dm_household_profile`** | `HOUSEHOLD_KEY` (2,500 households) | Household-level 2-year behavioral and financial profile combining trip frequency (`TRIPS_Y1`, `TRIPS_Y2`), net revenue (`NET_REV_Y1`, `NET_REV_Y2`), YoY revenue delta (`YOY_REV_CHANGE`), total retailer-funded subsidy (`TOTAL_RETAILER_SUBSIDY`), campaign exposure (`CAMPAIGNS_RECEIVED`), coupon redemptions (`COUPONS_REDEEMED`), and available demographic attributes (`CLASSIFICATION_1`–`5`). Segments households into `New Y2`, `Churned Y2`, `Growing (+10%)`, `Declining (-10%)`, and `Stable`. |
| **`dm_category_execution`** | `DEPARTMENT` × `BRAND` × `FISCAL_YEAR` × `DISPLAY_STATUS` × `MAILER_STATUS` × `IS_COUPON_USED` | Pre-aggregated multi-dimensional fact table compressing line-item transactions and 36M+ `causal_data` rows to evaluate category revenue realization, retailer subsidy dilution (`LOYALTY_DISC_AMT`, `RETAILER_MATCH_AMT`), manufacturer coupon offsets (`MFG_COUPON_AMT`), and in-store display/mailer lift without heavy runtime joins. |