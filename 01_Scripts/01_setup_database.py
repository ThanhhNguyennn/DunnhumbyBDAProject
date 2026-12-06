import pandas as pd
import sqlite3
import os
import time

def setup_database():
    db_path = 'dunnhumby.db'
    csv_dir = os.path.join('05_Data', 'raw')
    
    csv_files = [
        'transaction_data.csv', 'hh_demographic.csv', 'product.csv',
        'campaign_table.csv', 'campaign_desc.csv', 'coupon.csv',
        'coupon_redempt.csv', 'causal_data.csv'
    ]
    
    conn = sqlite3.connect(db_path)
    cursor = conn.cursor()
    
    print(f"Starting database creation: {db_path}")
    
    for csv_file in csv_files:
        file_path = os.path.join(csv_dir, csv_file)
        table_name = os.path.splitext(csv_file)[0]
        
        if not os.path.exists(file_path):
            print(f"Warning: {file_path} not found. Skipping.")
            continue
            
        print(f"Ingesting {csv_file} into table '{table_name}'...")
        start_time = time.time()
        
        # Using chunksize for memory efficiency
        chunk_iter = pd.read_csv(file_path, chunksize=100000)
        
        first_chunk = True
        total_rows = 0
        for chunk in chunk_iter:
            # Standardize column names: uppercase and strip whitespace
            chunk.columns = [str(col).upper().strip() for col in chunk.columns]
            
            if first_chunk:
                chunk.to_sql(table_name, conn, if_exists='replace', index=False)
                first_chunk = False
            else:
                chunk.to_sql(table_name, conn, if_exists='append', index=False)
            total_rows += len(chunk)
            
        end_time = time.time()
        print(f"Finished {table_name}: {total_rows} rows ingested in {end_time - start_time:.2f} seconds.")

    print("\nCreating indexes...")
    index_queries = [
        # transaction_data
        "CREATE INDEX idx_trans_hh ON transaction_data (HOUSEHOLD_KEY);",
        "CREATE INDEX idx_trans_prod ON transaction_data (PRODUCT_ID);",
        "CREATE INDEX idx_trans_basket ON transaction_data (BASKET_ID);",
        "CREATE INDEX idx_trans_store ON transaction_data (STORE_ID);",
        "CREATE INDEX idx_trans_week ON transaction_data (WEEK_NO);",
        "CREATE INDEX idx_trans_comp ON transaction_data (PRODUCT_ID, STORE_ID, WEEK_NO);",
        
        # hh_demographic
        "CREATE INDEX idx_hh_demog_hh ON hh_demographic (HOUSEHOLD_KEY);",
        
        # product
        "CREATE INDEX idx_prod_id ON product (PRODUCT_ID);",
        "CREATE INDEX idx_prod_dept ON product (DEPARTMENT);",
        
        # campaign_table
        "CREATE INDEX idx_camp_tab_hh ON campaign_table (HOUSEHOLD_KEY);",
        "CREATE INDEX idx_camp_tab_camp ON campaign_table (CAMPAIGN);",
        
        # campaign_desc
        "CREATE INDEX idx_camp_desc_camp ON campaign_desc (CAMPAIGN);",
        
        # coupon
        "CREATE INDEX idx_coupon_camp ON coupon (CAMPAIGN);",
        "CREATE INDEX idx_coupon_upc ON coupon (COUPON_UPC);",
        "CREATE INDEX idx_coupon_prod ON coupon (PRODUCT_ID);",
        
        # coupon_redempt
        "CREATE INDEX idx_redempt_hh ON coupon_redempt (HOUSEHOLD_KEY);",
        "CREATE INDEX idx_redempt_camp ON coupon_redempt (CAMPAIGN);",
        "CREATE INDEX idx_redempt_upc ON coupon_redempt (COUPON_UPC);",
        
        # causal_data
        "CREATE INDEX idx_causal_comp ON causal_data (PRODUCT_ID, STORE_ID, WEEK_NO);"
    ]
    
    for query in index_queries:
        try:
            cursor.execute(query)
            # print(f"Executed: {query}")
        except Exception as e:
            print(f"Error creating index: {e}")
            
    conn.commit()
    
    print("\nFinal Row Counts:")
    for csv_file in csv_files:
        table_name = os.path.splitext(csv_file)[0]
        try:
            count = cursor.execute(f"SELECT COUNT(*) FROM {table_name}").fetchone()[0]
            print(f"{table_name}: {count} rows")
        except:
            pass
            
    conn.close()
    print("\nDatabase setup complete.")

if __name__ == "__main__":
    setup_database()
