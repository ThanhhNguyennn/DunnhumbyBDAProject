# Retail Promotion Effectiveness & Margin Optimization (dunnhumby)

End-to-end Business Data Analytics project following the **PSO (Problem – Symptoms – Root Causes – Solutions)** framework on the *dunnhumby – The Complete Journey* dataset (2,500 households, 102 weeks, ~2.6M transactions).

## Repository Structure
- `01_Scripts/`: Python database setup & SQL pipeline (`01_setup_database.py`, `02_prepare_data_marts.sql`, `03_diagnostic_queries.sql`, `04_clean_data_export.sql`).
- `02_Outputs/`: Pre-exported clean summary workbook (`26C20ISB57432004_G04_CleanedData.xlsx` with 8 analytical sheets).
- `03_Slide/`: Final PSO presentation deck (`26C20ISB57432004_G04_Slides.pdf`).
- `04_Dashboard/`: Interactive Power BI dashboard  (`26C20ISB57432004_G04_Dashboard.pbix`) and Power BI export (`26C20ISB57432004_G04_Dashboard.pdf`).
- `05_Data/raw/`: Placeholder directory for raw CSV files (excluded from Git due to GitHub's 100MB file size limit).

## How to Reproduce
1. **Download Raw Data:** Download the 8 raw CSV files from 'https://drive.google.com/file/d/1VXAVd1KhMCFw_8CbYU82r6Mctmrarhpq/view' and place them inside `05_Data/raw/`.
2. **Build SQLite Database:** Run `python 01_Scripts/01_setup_database.py` from the project root to generate `dunnhumby.db` with indexes.
3. **Run Data Marts & Export:** Connect DBeaver/DataGrip to `dunnhumby.db` and execute `02_prepare_data_marts.sql` $\rightarrow$ `03_diagnostic_queries.sql` $\rightarrow$ `04_clean_data_export.sql`.

> **Note on Excel Workbook Generation:** Because standard SQLite queries output individual result sets rather than multi-sheet workbooks natively, the 8 query outputs from `04_clean_data_export.sql` were exported via the SQL client (DBeaver/DataGrip) and consolidated into a single multi-sheet workbook (`02_Outputs/26C20ISB57432004_G04_CleanedData.xlsx`) to serve as a unified data source for Power BI.
>
> > **Note on Technical Report (`26C20ISB57432004_G04_Report.pdf`):** All executive findings, core metrics, and strategic recommendations are fully synthesized in the **Presentation Deck** (`03_Slide/`) and **Interactive Dashboard** (`04_Dashboard/`). The accompanying Technical Report serves strictly as a supplementary reference documenting underlying SQL cleaning rules, edge-case logic, and methodological trade-offs—no separate review is required unless granular engineering details are needed.
