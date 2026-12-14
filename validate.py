# quick checks on the csv files before loading them into postgres
import pandas as pd

TABLES = ["store", "position", "pay_period", "pay_type", "category", "vendor", "payment_type",
          "payee_detail", "employee", "product", "shift", "time_off", "payroll", "vendor_product",
          "store_inventory", "purchase_order", "purchase_detail", "customer_transaction",
          "customer_purchase", "expense_detail"]
D = {t: pd.read_csv(f"data/{t}.csv") for t in TABLES}

# primary keys, same as in ABC_Foodmart.sql
PK = {
    "store": ["store_id"], "position": ["position_id"], "pay_period": ["pay_period_id"],
    "pay_type": ["pay_type_id"], "category": ["category_id"], "vendor": ["vendor_id"],
    "payment_type": ["payment_type_id"], "payee_detail": ["payee_id"], "employee": ["employee_id"],
    "product": ["product_id"], "shift": ["employee_id", "shift_date", "shift_start"],
    "time_off": ["employee_id", "time_off_start"],
    "payroll": ["employee_id", "pay_period_id", "pay_type_id"],
    "vendor_product": ["vendor_id", "product_id"], "store_inventory": ["store_id", "product_id"],
    "purchase_order": ["po_number"], "purchase_detail": ["po_number", "product_id"],
    "customer_transaction": ["receipt_no"], "customer_purchase": ["receipt_no", "product_id"],
    "expense_detail": ["expense_no"],
}

# foreign keys: (table, column, points to table, column)
FK = [
    ("employee", "store_id", "store", "store_id"),
    ("employee", "position_id", "position", "position_id"),
    ("employee", "manager_id", "employee", "employee_id"),
    ("product", "category_id", "category", "category_id"),
    ("shift", "employee_id", "employee", "employee_id"),
    ("time_off", "employee_id", "employee", "employee_id"),
    ("time_off", "approved_by", "employee", "employee_id"),
    ("payroll", "employee_id", "employee", "employee_id"),
    ("payroll", "pay_period_id", "pay_period", "pay_period_id"),
    ("payroll", "pay_type_id", "pay_type", "pay_type_id"),
    ("vendor_product", "vendor_id", "vendor", "vendor_id"),
    ("vendor_product", "product_id", "product", "product_id"),
    ("store_inventory", "store_id", "store", "store_id"),
    ("store_inventory", "product_id", "product", "product_id"),
    ("purchase_order", "vendor_id", "vendor", "vendor_id"),
    ("purchase_order", "store_id", "store", "store_id"),
    ("purchase_order", "received_by", "employee", "employee_id"),
    ("purchase_detail", "po_number", "purchase_order", "po_number"),
    ("purchase_detail", "product_id", "product", "product_id"),
    ("customer_transaction", "employee_id", "employee", "employee_id"),
    ("customer_transaction", "store_id", "store", "store_id"),
    ("customer_transaction", "payment_type_id", "payment_type", "payment_type_id"),
    ("customer_purchase", "receipt_no", "customer_transaction", "receipt_no"),
    ("customer_purchase", "product_id", "product", "product_id"),
    ("expense_detail", "payee_id", "payee_detail", "payee_id"),
    ("expense_detail", "store_id", "store", "store_id"),
]

problems = 0

for t, cols in PK.items():
    if D[t].duplicated(cols).any():
        print("duplicate key in", t)
        problems += 1

for t, col, ref_t, ref_col in FK:
    vals = D[t][col].dropna()  # empty is ok (like store managers with no manager)
    if not vals.isin(D[ref_t][ref_col]).all():
        print("bad foreign key:", t, col)
        problems += 1

# some of the CHECK rules
pd_ = D["purchase_detail"]
sh = D["shift"]
checks = {
    "qty_purchased > 0": (D["customer_purchase"].qty_purchased > 0).all(),
    "unit_price >= 0": (D["customer_purchase"].unit_price >= 0).all(),
    "vendor price >= 0": (D["vendor_product"].unit_price >= 0).all(),
    "qty_on_hand >= 0": (D["store_inventory"].qty_on_hand >= 0).all(),
    "expense amount >= 0": (D["expense_detail"].amount >= 0).all(),
    "received <= ordered": (pd_.qty_received <= pd_.qty_ordered).all(),
    "shift_end > shift_start": (pd.to_datetime(sh.shift_end) > pd.to_datetime(sh.shift_start)).all(),
    "shift_date = start date": (pd.to_datetime(sh.shift_start).dt.strftime("%Y-%m-%d") == sh.shift_date).all(),
}
for name, ok in checks.items():
    if not ok:
        print("failed:", name)
        problems += 1

print("ALL CHECKS PASSED" if problems == 0 else f"{problems} problems")
