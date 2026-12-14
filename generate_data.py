# makes the sample data for our ABC Foodmart database
# run: python3 generate_data.py  (CSVs go into data/)
import math, os, random
from collections import defaultdict
from datetime import date, datetime, timedelta

import numpy as np
import pandas as pd
from faker import Faker

from catalog import CATALOG, SEAFOOD, VENDORS

SEED = 5310
rng = np.random.default_rng(SEED)
random.seed(SEED)
fake = Faker("en_US")
Faker.seed(SEED)

OUT = "data"
os.makedirs(OUT, exist_ok=True)

START = date(2026, 6, 1)  # Monday
END = date(2026, 11, 29)  # Sunday, inclusive
BK_OPEN = date(2026, 9, 1)
DAYS = [START + timedelta(d) for d in range((END - START).days + 1)]


def phone(area=None):
    area = area or random.choice(["718", "347", "929", "917"])
    return f"({area}) {rng.integers(200, 999)}-{rng.integers(1000, 9999)}"


def ts(d, hour, minute=0, second=0):
    return datetime(d.year, d.month, d.day) + timedelta(hours=hour, minutes=minute, seconds=second)


# store
stores = pd.DataFrame([
    (1, "ABC Foodmart Astoria", "31-15 Ditmars Blvd, Astoria, NY 11105", "(718) 555-0101"),
    (2, "ABC Foodmart Jackson Heights", "37-20 82nd St, Jackson Heights, NY 11372", "(718) 555-0102"),
    (3, "ABC Foodmart Park Slope", "214 7th Ave, Brooklyn, NY 11215", "(718) 555-0103"),
    (4, "ABC Foodmart Bushwick", "1150 Myrtle Ave, Brooklyn, NY 11221", "(718) 555-0104"),
    (5, "ABC Foodmart Bay Ridge", "7520 5th Ave, Brooklyn, NY 11209", "(718) 555-0105"),
], columns=["store_id", "store_name", "store_address", "store_phone"])
STORE_OPEN = {1: START, 2: START, 3: BK_OPEN, 4: BK_OPEN, 5: BK_OPEN}
BOROUGH = {1: "Queens", 2: "Queens", 3: "Brooklyn", 4: "Brooklyn", 5: "Brooklyn"}
# daily traffic based on Kaggle Stores.csv, scaled down (ABC is a small grocer)
KAGGLE_STORE = {1: 18, 2: 293, 3: 211, 4: 93, 5: 90}  # ABC store_id -> Kaggle Store ID
NEIGHBORHOOD_SCALE = 0.45
kag = pd.read_csv("kaggle/Stores.csv")
kag.columns = [c.strip() for c in kag.columns]
kag = kag.set_index("Store ID")
BASE_TX = {s: round(kag.loc[kid, "Daily_Customer_Count"] * NEIGHBORHOOD_SCALE) for s, kid in KAGGLE_STORE.items()}
RENT = {1: 18000, 2: 16000, 3: 24000, 4: 19000, 5: 17000}

# position
positions = pd.DataFrame([
    (1, "Store Manager", 34.00), (2, "Assistant Manager", 26.00), (3, "Cashier", 17.00),
    (4, "Stock Clerk", 17.50), (5, "Night Stocker", 18.50), (6, "Deli Clerk", 18.00),
    (7, "Produce Clerk", 17.50), (8, "Receiving Clerk", 19.00),
], columns=["position_id", "position_name", "hourly_rate"])
RATE = dict(zip(positions.position_id, positions.hourly_rate))

# pay_type / pay_period
pay_types = pd.DataFrame([(1, "Regular", 1.00), (2, "Overtime", 1.50)],
                         columns=["pay_type_id", "pay_type", "multiplier"])
pay_periods = []
for i in range(13):
    ps = START + timedelta(14 * i)
    pe = ps + timedelta(13)
    pay_periods.append((i + 1, ps, pe, pe + timedelta(5)))
pay_periods = pd.DataFrame(pay_periods, columns=["pay_period_id", "period_start", "period_end", "pay_date"])

# category / product
categories = pd.DataFrame([(i + 1, c) for i, c in enumerate(CATALOG)], columns=["category_id", "category_name"])
CAT_ID = dict(zip(categories.category_name, categories.category_id))
prod_rows = []
for cat, items in CATALOG.items():
    for name, price in items:
        prod_rows.append((len(prod_rows) + 1, CAT_ID[cat], name, price))
products = pd.DataFrame(prod_rows, columns=["product_id", "category_id", "product_name", "retail_price"])
NP = len(products)
PRICE = products.retail_price.to_numpy()
PCAT = products.category_id.to_numpy()
CAT_NAME = {v: k for k, v in CAT_ID.items()}

# scenario settings
BEEF_COST_RISE = 0.169  # beef cost +16.9% by end of Nov
BEEF_SHELF_STEPS = {date(2026, 8, 1): 1.08, date(2026, 10, 1): 1.08}  # beef price increases
FUEL_SURCHARGE = 0.0159  # fuel surcharge per month from Sep
ELECTRIC_RISE = 0.083  # electricity +8.3% from Sep
SNAP_START, SNAP_END = date(2026, 11, 1), date(2026, 11, 14)  # no SNAP payments
SNAP_CATCHUP_END = date(2026, 11, 21)  # restock week after

BEEF = {"Ground Beef 80/20 (per lb)", "Ribeye Steak (per lb)", "Beef Stew Meat (per lb)"}
CHICKEN = {"Boneless Chicken Breast (per lb)", "Chicken Thighs (per lb)", "Rotisserie Chicken", "Ground Turkey (1 lb)"}
beef_mask = products.product_name.isin(BEEF).to_numpy()
chicken_mask = products.product_name.isin(CHICKEN).to_numpy()
BASE_PRICE = PRICE.copy()
BEEF_FINAL = float(np.prod(list(BEEF_SHELF_STEPS.values())))
products.loc[beef_mask, "retail_price"] = np.round(BASE_PRICE[beef_mask] * BEEF_FINAL, 2)
PRICE = products.retail_price.to_numpy()  # current price

# some products got a price increase on Oct 1
raised = (rng.random(NP) < 0.25) & ~beef_mask
OLD_PRICE = np.where(raised, np.round(PRICE / 1.06, 2), PRICE)
PRICE_CHANGE = date(2026, 10, 1)


def beef_stage(d):
    # 0, 1 or 2 beef price increases so far
    return sum(d >= day for day in BEEF_SHELF_STEPS)


def price_on(d):
    p = (PRICE if d >= PRICE_CHANGE else OLD_PRICE).copy()
    factor = 1.0
    for day, step in BEEF_SHELF_STEPS.items():
        if d >= day:
            factor *= step
    p[beef_mask] = np.round(BASE_PRICE[beef_mask] * factor, 2)
    return p


def cost_factor(pid, d):
    # fuel surcharge for all, plus beef increase
    f = 1.0
    months_since_aug = (d.year - 2026) * 12 + d.month - 8
    if months_since_aug > 0:
        f *= (1 + FUEL_SURCHARGE) ** months_since_aug
    if beef_mask[pid - 1] and d >= date(2026, 7, 1):
        f *= 1 + BEEF_COST_RISE * min((d - date(2026, 7, 1)).days / (END - date(2026, 7, 1)).days, 1)
    return f

# product popularity + seasonality
base_pop = rng.lognormal(0, 0.8, NP)
cheap_boost = np.clip(6 / PRICE, 0.4, 3)  # cheaper staples sell more often
base_pop = base_pop * cheap_boost
SUMMER = {CAT_ID["Frozen Foods"], CAT_ID["Beverages"], CAT_ID["Produce"]}
THANKS = {"Whole Turkey (per lb)", "Stuffing Mix (6 oz)", "Cranberry Sauce Can (14 oz)", "Canned Pumpkin (15 oz)",
          "Pumpkin Pie (9 in)", "Apple Pie (9 in)", "Dinner Rolls (12 pk)", "Heavy Cream (1 pt)", "Unsalted Butter (1 lb)"}
thanks_mask = products.product_name.isin(THANKS).to_numpy()


def pop_weights(d):
    w = base_pop.copy()
    if d.month in (6, 7, 8):
        w[np.isin(PCAT, list(SUMMER))] *= 1.35
    if d.month == 11:
        w[thanks_mask] *= 2.5 if 16 <= d.day <= 26 else 1.3
    stage = beef_stage(d)  # beef -> chicken
    w[beef_mask] *= [1.0, 0.85, 0.70][stage]
    w[chicken_mask] *= [1.0, 1.08, 1.15][stage]
    return w / w.sum()


# vendor / vendor_product
vend_rows, vp_rows, VINFO = [], [], {}
for i, (vname, cats, late_p, late_max, short_p, cost_f) in enumerate(VENDORS):
    vid = i + 1
    vend_rows.append((vid, vname, phone(random.choice(["212", "718", "516", "201"])), fake.name()))
    VINFO[vid] = dict(late_p=late_p, late_max=late_max, short_p=short_p, order_dow=int(rng.integers(0, 5)), lead=int(rng.integers(2, 4)))
    for _, p in products.iterrows():
        cat = CAT_NAME[p.category_id]
        ok = ("SEAFOOD" in cats and p.product_name in SEAFOOD) or cat in cats
        if ok:
            unit_cost = round(BASE_PRICE[p.product_id - 1] * rng.uniform(0.55, 0.70) * cost_f * (1.06 if len(cats) > 1 else 1), 2)
            vp_rows.append((vid, p.product_id, unit_cost))
vendors = pd.DataFrame(vend_rows, columns=["vendor_id", "vendor_name", "vendor_phone", "vendor_contact"])
vendor_product = pd.DataFrame(vp_rows, columns=["vendor_id", "product_id", "unit_price"])
VP_COST = {(r.vendor_id, r.product_id): r.unit_price for r in vendor_product.itertuples()}
# vendor_product shows the current cost (what the vendor charges now)
vendor_product["unit_price"] = [round(c * cost_factor(int(p), END), 2) for c, p in zip(vendor_product.unit_price, vendor_product.product_id)]
VENDORS_OF = vendor_product.groupby("product_id").vendor_id.apply(list).to_dict()

# main vendor for each product per store
PRIMARY = {}
for s in stores.store_id:
    for pid, vlist in VENDORS_OF.items():
        if len(vlist) == 1:
            PRIMARY[(s, pid)] = vlist[0]
        else:
            # 13 = Northeast Grocers, the big wholesaler. stores use it ~30% of the time
            specialist = [v for v in vlist if v != 13]
            PRIMARY[(s, pid)] = 13 if (13 in vlist and rng.random() < 0.3) else random.choice(specialist)

# employee
STAFF = {  # position_id: (full-time count, part-time count)
    "Queens":   {1: (1, 0), 2: (2, 0), 3: (3, 3), 4: (1, 1), 5: (1, 0), 6: (1, 1), 7: (1, 0), 8: (1, 0)},
    "Brooklyn": {1: (1, 0), 2: (1, 0), 3: (3, 2), 4: (1, 0), 5: (1, 0), 6: (1, 0), 7: (0, 1), 8: (1, 0)},
}
emp_rows, EMP = [], {}
eid = 0
for s in stores.store_id:
    mgr = None
    for pos, (ft, pt) in STAFF[BOROUGH[s]].items():
        for k in range(ft + pt):
            eid += 1
            if pos == 1:
                mgr = eid
            emp_rows.append((eid, s, pos, None if pos == 1 else mgr, fake.first_name(), fake.last_name(), phone()))
            EMP[eid] = dict(store=s, pos=pos, ft=k < ft, idx=k)
employees = pd.DataFrame(emp_rows, columns=["employee_id", "store_id", "position_id", "manager_id",
                                            "first_name", "last_name", "employee_phone"])
employees["manager_id"] = employees.manager_id.astype("Int64")
MANAGER = dict(zip(employees.employee_id, employees.manager_id))

# time_off
to_rows, OFF = [], defaultdict(set)
for e, info in EMP.items():
    if info["pos"] == 1:
        continue
    first = STORE_OPEN[info["store"]]
    used = set()
    for _ in range(min(int(rng.poisson(0.9)), 2)):
        r = rng.random()
        if r < 0.15:  # pending
            start = date(2026, 12, int(rng.integers(7, 24)))
            status = "Pending"
        else:
            start = first + timedelta(int(rng.integers(3, (END - first).days - 6)))
            status = "Approved" if r < 0.85 else "Denied"
        if start in used:
            continue
        used.add(start)
        end = start + timedelta(int(rng.integers(0, 5)))
        approver = None if status == "Pending" else int(MANAGER[e])
        to_rows.append((e, approver, start, end, status))
        if status == "Approved":
            for k in range((end - start).days + 1):
                OFF[e].add(start + timedelta(k))
time_off = pd.DataFrame(to_rows, columns=["employee_id", "approved_by", "time_off_start", "time_off_end", "request_status"])
time_off["approved_by"] = time_off.approved_by.astype("Int64")

# shift
extra_week = {}  # extra shift = overtime


def works(e, d):
    info = EMP[e]
    if d < STORE_OPEN[info["store"]] or d in OFF[e]:
        return False
    wd, w, i = d.weekday(), (d - START).days // 7, info["idx"]
    if info["pos"] == 1:
        return wd < 5
    if info["ft"]:
        off = {(2 * i + w + info["pos"]) % 7, (2 * i + w + info["pos"] + 3) % 7}
        if wd in off:
            key = (e, w)
            if key not in extra_week:
                extra_week[key] = rng.random() < 0.12
            return extra_week[key] and wd == min(off)
        return True
    on = {(2 * i + w + info["pos"]) % 7, (2 * i + w + info["pos"] + 2) % 7, (2 * i + w + info["pos"] + 4) % 7}
    return wd in on


shift_rows = []
COVER = defaultdict(list)  # cashiers on shift
BACKUP = defaultdict(list)  # asst managers can cover registers
for s in stores.store_id:
    staff = [e for e, i in EMP.items() if i["store"] == s]
    for d in DAYS:
        working = [e for e in staff if works(e, d)]
        if d >= STORE_OPEN[s]:
            # need at least 2 full-time cashiers each day
            ft_cash = [e for e in working if EMP[e]["pos"] == 3 and EMP[e]["ft"]]
            spare = [e for e in staff if EMP[e]["pos"] == 3 and EMP[e]["ft"] and e not in working and d not in OFF[e]]
            random.shuffle(spare)
            while len(ft_cash) < 2 and spare:
                e = spare.pop()
                working.append(e)
                ft_cash.append(e)
        cashiers = [e for e in working if EMP[e]["pos"] == 3]
        random.shuffle(cashiers)
        cashiers.sort(key=lambda e: not EMP[e]["ft"])
        half = {e: ("M" if k % 2 == 0 else "E") for k, e in enumerate(cashiers)}
        for e in working:
            info = EMP[e]
            pos, ft = info["pos"], info["ft"]
            if pos == 1:
                h0, h1 = 8, 16
            elif pos == 5:
                h0, h1 = 22, 30  # 10pm-6am
            elif pos == 8:
                h0, h1 = 6, 14
            else:
                side = half.get(e) or ("M" if (d.toordinal() + info["idx"]) % 2 == 0 else "E")
                if ft:
                    h0, h1 = (7, 15) if side == "M" else (14, 22)
                else:
                    h0, h1 = (7, 13) if side == "M" else (16, 22)
            shift_rows.append((e, d, ts(d, h0), ts(d, h1)))
            if pos == 3:
                COVER[(s, d)].append((e, h0, h1))
            if pos == 2:
                BACKUP[(s, d)].append((e, h0, h1))
shifts = pd.DataFrame(shift_rows, columns=["employee_id", "shift_date", "shift_start", "shift_end"])
shifts["hours"] = (shifts.shift_end - shifts.shift_start).dt.total_seconds() / 3600

# payroll
shifts["pay_period_id"] = shifts.shift_date.apply(lambda d: (d - START).days // 14 + 1)
hrs = shifts.groupby(["employee_id", "pay_period_id"]).hours.sum().reset_index()
pr_rows = []
for r in hrs.itertuples():
    rate = RATE[EMP[r.employee_id]["pos"]]
    reg, ot = min(r.hours, 80.0), max(r.hours - 80.0, 0.0)
    pr_rows.append((r.employee_id, r.pay_period_id, 1, reg, round(reg * rate, 2)))
    if ot > 0:
        pr_rows.append((r.employee_id, r.pay_period_id, 2, ot, round(ot * rate * 1.5, 2)))
payroll = pd.DataFrame(pr_rows, columns=["employee_id", "pay_period_id", "pay_type_id", "hours_worked", "gross_pay"])

# customer_transaction / customer_purchase
payment_types = pd.DataFrame([(1, "Cash"), (2, "Credit Card"), (3, "Debit Card"), (4, "Mobile Pay"), (5, "EBT/SNAP")],
                             columns=["payment_type_id", "payment_type"])
PAY_W = {"Queens": [0.30, 0.28, 0.22, 0.10, 0.10], "Brooklyn": [0.12, 0.38, 0.20, 0.25, 0.05]}
HOURS = np.arange(7, 22)
HOUR_W = np.array([3, 4, 5, 5, 7, 8, 6, 5, 6, 8, 9, 8, 6, 4, 2], float)
HOUR_W /= HOUR_W.sum()
DOW_MULT = [0.92, 0.90, 0.93, 0.98, 1.10, 1.25, 1.15]
MONTH_MULT = {6: 0.97, 7: 0.95, 8: 0.94, 9: 1.00, 10: 1.02, 11: 1.06}
QTY = np.array([1, 2, 3, 4])
QTY_P = np.array([0.72, 0.18, 0.07, 0.03])

tx, lines = [], []
no_cover = 0
for d in DAYS:
    pw = pop_weights(d)
    price_today = price_on(d)
    for s in stores.store_id:
        if d < STORE_OPEN[s]:
            continue
        ramp = 1.0
        if s >= 3:
            ramp = 0.40 + 0.50 * min((d - BK_OPEN).days / 90, 1)
        mult = DOW_MULT[d.weekday()] * MONTH_MULT[d.month] * ramp
        if date(2026, 11, 23) <= d <= date(2026, 11, 25):
            mult *= 1.5  # Thanksgiving rush
        if d == date(2026, 11, 26):
            mult *= 0.45  # Thanksgiving day
        n = int(rng.poisson(BASE_TX[s] * mult * rng.lognormal(0, 0.06)))
        ebt_share = PAY_W[BOROUGH[s]][4]
        extra = int(round(n * ebt_share * 0.5)) if SNAP_END < d <= SNAP_CATCHUP_END else 0
        n += extra
        cover = COVER[(s, d)]
        tx_hours = rng.choice(HOURS, size=n, p=HOUR_W)
        mins = rng.integers(0, 60, n)
        secs = rng.integers(0, 60, n)
        pays = rng.choice(5, size=n, p=PAY_W[BOROUGH[s]]) + 1
        if extra:
            pays[-extra:] = 5
        if SNAP_START <= d <= SNAP_END:
            ebt = pays == 5
            keep = ~ebt | (rng.random(n) < 0.5)  # half don't come
            pays = np.where(ebt, rng.choice([1, 3], size=n), pays)  # rest pay cash/debit
            tx_hours, mins, secs, pays = tx_hours[keep], mins[keep], secs[keep], pays[keep]
            n = int(keep.sum())
        for j in range(n):
            h = int(tx_hours[j])
            on = [c[0] for c in cover if c[1] <= h < c[2]]
            if not on:
                on = [c[0] for c in BACKUP[(s, d)] if c[1] <= h < c[2]]
            if not on:
                no_cover += 1  # nobody on register that hour, give it to any cashier that day
                on = [c[0] for c in cover] or [e for e, i in EMP.items() if i["store"] == s and i["pos"] == 2]
            cashier = random.choice(on)
            k = min(1 + int(rng.poisson(5)), 20)
            items = rng.choice(NP, size=k, replace=False, p=pw)
            qtys = rng.choice(QTY, size=k, p=QTY_P)
            idx = len(tx)
            tx.append((cashier, s, int(pays[j]), ts(d, h, int(mins[j]), int(secs[j]))))
            for it, q in zip(items, qtys):
                price = price_today[it]
                if rng.random() < 0.07:  # promo
                    price = round(price * rng.uniform(0.80, 0.90), 2)
                lines.append((idx, int(it) + 1, int(q), float(price)))

tx_df = pd.DataFrame(tx, columns=["employee_id", "store_id", "payment_type_id", "transaction_datetime"])
order = tx_df.sort_values("transaction_datetime", kind="stable").index.to_numpy()
receipt_of = np.empty(len(tx_df), dtype=np.int64)
receipt_of[order] = np.arange(1, len(tx_df) + 1)
tx_df["receipt_no"] = receipt_of
transactions = tx_df.sort_values("receipt_no")[["receipt_no", "employee_id", "store_id", "payment_type_id", "transaction_datetime"]]
cp = pd.DataFrame(lines, columns=["tx_idx", "product_id", "qty_purchased", "unit_price"])
cp["receipt_no"] = receipt_of[cp.tx_idx.to_numpy()]
customer_purchase = cp.sort_values(["receipt_no", "product_id"])[["receipt_no", "product_id", "qty_purchased", "unit_price"]]

# purchase_order / purchase_detail
sales = cp.merge(tx_df[["store_id", "transaction_datetime"]], left_on="tx_idx", right_index=True)
sales["week"] = (sales.transaction_datetime.dt.normalize() - pd.Timestamp(START)).dt.days // 7
weekly = sales.groupby(["store_id", "product_id", "week"]).qty_purchased.sum()
CASE = {cid: (12 if cname in ("Pantry", "Canned Goods", "Beverages", "Snacks & Candy", "Household Items", "Personal Care", "Health & Wellness", "Dairy") else 6)
        for cname, cid in CAT_ID.items()}
LAST_WEEK = (END - START).days // 7  # 25
receivers = defaultdict(list)
for e, i in EMP.items():
    if i["pos"] == 8:
        receivers[i["store"]].append(e)
    if i["pos"] == 2:
        receivers[(i["store"], "am")].append(e)

po_rows, pd_rows = [], []
po_no = 0
for s in stores.store_id:
    first_week = (STORE_OPEN[s] - START).days // 7
    for w in range(first_week - (1 if s >= 3 else 0), LAST_WEEK + 2):
        need = defaultdict(dict)
        for pid in range(1, NP + 1):
            if w < first_week:  # opening stock
                q = weekly.get((s, pid, first_week), 0) * 1.5
            elif w > LAST_WEEK:  # December orders
                q = (weekly.get((s, pid, LAST_WEEK), 0) + weekly.get((s, pid, LAST_WEEK - 1), 0)) / 2 * 1.2
            else:
                q = weekly.get((s, pid, w), 0)
            if q <= 0:
                continue
            case = CASE[PCAT[pid - 1]]
            qty = int(math.ceil(q * rng.uniform(0.95, 1.15) / case) * case)
            need[PRIMARY[(s, pid)]][pid] = qty
        for vid, items in need.items():
            vi = VINFO[vid]
            po_no += 1
            week_start = START + timedelta(7 * w)
            order_date = week_start - timedelta(7) + timedelta(vi["order_dow"])
            expected = order_date + timedelta(vi["lead"])
            delivered = expected
            if rng.random() < vi["late_p"]:
                delivered = expected + timedelta(int(rng.integers(1, vi["late_max"] + 1)))
            pending = delivered > END
            rb = None if pending else random.choice(receivers[s] or receivers[(s, "am")])
            po_rows.append((po_no, vid, s, rb, order_date, expected, None if pending else delivered))
            for pid, qty in items.items():
                cost = round(VP_COST[(vid, pid)] * cost_factor(pid, order_date) * rng.uniform(0.985, 1.015), 2)
                rec = 0
                if not pending:
                    rec = qty
                    if rng.random() < vi["short_p"]:
                        rec = int(qty * rng.uniform(0.6, 0.95))
                pd_rows.append((po_no, pid, qty, cost, rec))
purchase_order = pd.DataFrame(po_rows, columns=["po_number", "vendor_id", "store_id", "received_by", "order_date",
                                                "expected_delivery", "delivery_date"])
purchase_order["received_by"] = purchase_order.received_by.astype("Int64")
purchase_detail = pd.DataFrame(pd_rows, columns=["po_number", "product_id", "qty_ordered", "unit_cost", "qty_received"])

# store_inventory
AISLE = {"Produce": "1", "Deli": "2", "Bakery": "3", "Meat & Seafood": "4", "Dairy": "5", "Frozen Foods": "6",
         "Pantry": "7", "Canned Goods": "8", "Beverages": "9", "Snacks & Candy": "10", "Household Items": "11",
         "Personal Care": "12", "Health & Wellness": "13"}
inv_rows = []
for s in stores.store_id:
    for pid in range(1, NP + 1):
        recent = sum(weekly.get((s, pid, w), 0) for w in (LAST_WEEK - 3, LAST_WEEK - 2, LAST_WEEK - 1, LAST_WEEK))
        daily = max(recent / 28, 0.3)
        reorder = max(int(math.ceil(daily * 3)), 5)
        qty = int(round(daily * rng.uniform(4, 12)))
        if rng.random() < 0.08:
            qty = int(rng.integers(0, reorder))  # low stock
        inv_rows.append((s, pid, qty, reorder, AISLE[CAT_NAME[PCAT[pid - 1]]], random.choice("ABCDE")))
store_inventory = pd.DataFrame(inv_rows, columns=["store_id", "product_id", "qty_on_hand", "reorder_level", "aisle", "shelf"])

# payee_detail / expense_detail
payees = pd.DataFrame([
    (1, "Astoria Realty Holdings LLC", "(718) 555-0201"), (2, "Northern Blvd Properties", "(718) 555-0202"),
    (3, "Seventh Avenue Realty Group", "(718) 555-0203"), (4, "Myrtle Commercial Partners", "(718) 555-0204"),
    (5, "Fifth Ave Bay Ridge Leasing", "(718) 555-0205"), (6, "Metro Power & Electric", "(800) 555-0206"),
    (7, "Five Boroughs Gas Service", "(800) 555-0207"), (8, "City Water Services", "(212) 555-0208"),
    (9, "Harborview Insurance Agency", "(212) 555-0209"), (10, "GreenCycle Waste Management", "(718) 555-0210"),
    (11, "Kleen-Pro Janitorial Supply", "(718) 555-0211"), (12, "CoolTech Refrigeration Repair", "(347) 555-0212"),
    (13, "Boro Facility Services", "(347) 555-0213"), (14, "TillPoint POS Software", "(888) 555-0214"),
    (15, "Spark Local Marketing", "(646) 555-0215"),
], columns=["payee_id", "payee_name", "payee_phone"])

exp_rows = []


def add_exp(payee, s, d, etype, amount, desc):
    exp_rows.append((len(exp_rows) + 1, payee, s, d, etype, round(float(amount), 2), desc))


months = [(2026, m) for m in range(6, 12)]
for s in stores.store_id:
    size = 1.0 if s in (1, 3) else 0.85
    for y, m in months:
        first = date(y, m, 1)
        if s >= 3 and m < 8:
            continue  # Brooklyn starts in Aug
        pre_open = s >= 3 and m == 8
        add_exp(s, s, first, "Rent", RENT[s], f"Monthly rent - {first:%B %Y}")
        add_exp(9, s, first, "Insurance", 1850 * size, "General liability and property insurance")
        add_exp(14, s, date(y, m, 3), "Software", 349 if not pre_open else 199, "POS system subscription")
        elec = 4700 * size * rng.uniform(0.97, 1.03) * (0.35 if pre_open else 1)
        if m >= 9:
            elec *= 1 + ELECTRIC_RISE
        add_exp(6, s, date(y, m, int(rng.integers(10, 16))), "Utilities", elec, "Electricity (refrigeration and lighting)")
        gas = (520 if m in (6, 7, 8) else 940 if m == 11 else 700) * size * rng.uniform(0.9, 1.1) * (0.3 if pre_open else 1)
        add_exp(7, s, date(y, m, int(rng.integers(10, 16))), "Utilities", gas, "Natural gas")
        add_exp(8, s, date(y, m, int(rng.integers(15, 21))), "Utilities", 560 * size * rng.uniform(0.9, 1.1) * (0.3 if pre_open else 1), "Water and sewer")
        if not pre_open:
            add_exp(10, s, date(y, m, 5), "Waste Removal", 920 * size, "Commercial waste pickup")
            for _ in range(2):
                add_exp(11, s, date(y, m, int(rng.integers(1, 28))), "Supplies", rng.uniform(380, 950) * size, "Cleaning and store supplies")
            for _ in range(int(rng.poisson(1.2))):
                if rng.random() < 0.5:
                    add_exp(12, s, date(y, m, int(rng.integers(1, 28))), "Maintenance", rng.uniform(450, 4200), "Refrigeration unit repair")
                else:
                    add_exp(13, s, date(y, m, int(rng.integers(1, 28))), "Maintenance", rng.uniform(300, 1800), "Facility repair and upkeep")
        if s >= 3:
            mk = {8: 7500, 9: 5000}.get(m, 1500)
            desc = "Grand opening campaign" if m in (8, 9) else "Local advertising"
        else:
            mk, desc = 1000, "Local advertising and flyers"
        add_exp(15, s, date(y, m, int(rng.integers(1, 10))), "Marketing", mk * rng.uniform(0.9, 1.1), desc)
        if pre_open:
            add_exp(13, s, date(2026, 8, int(rng.integers(10, 25))), "Maintenance", rng.uniform(6000, 9000), "Store fit-out before opening")
expenses = pd.DataFrame(exp_rows, columns=["expense_no", "payee_id", "store_id", "expense_date", "expense_type", "amount", "description"])

# write CSVs
def fmt_ts(series):
    return pd.to_datetime(series).dt.strftime("%Y-%m-%d %H:%M:%S")

shifts_out = shifts[["employee_id", "shift_date", "shift_start", "shift_end"]].copy()
shifts_out["shift_start"] = fmt_ts(shifts_out.shift_start)
shifts_out["shift_end"] = fmt_ts(shifts_out.shift_end)
transactions = transactions.copy()
transactions["transaction_datetime"] = fmt_ts(transactions.transaction_datetime)

TABLES = {
    "store": stores, "position": positions, "pay_period": pay_periods, "pay_type": pay_types,
    "category": categories, "vendor": vendors, "payment_type": payment_types, "payee_detail": payees,
    "employee": employees, "product": products, "shift": shifts_out, "time_off": time_off, "payroll": payroll,
    "vendor_product": vendor_product, "store_inventory": store_inventory, "purchase_order": purchase_order,
    "purchase_detail": purchase_detail, "customer_transaction": transactions, "customer_purchase": customer_purchase,
    "expense_detail": expenses,
}
for name, df in TABLES.items():
    df.to_csv(f"{OUT}/{name}.csv", index=False)

for name, df in TABLES.items():
    print(name, len(df))
print("no cashier on shift that hour:", no_cover)
