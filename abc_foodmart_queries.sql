-- ABC Foodmart, Group 4
-- SQL queries (APAN 5310 final project)


-- Q1: operating profit per store per month (revenue - cogs - payroll - other expenses)

WITH avg_cost AS (
    SELECT product_id,
           SUM(unit_cost * qty_ordered) / SUM(qty_ordered) AS avg_unit_cost
    FROM purchase_detail
    GROUP BY product_id
),
sales AS (
    SELECT ct.store_id,
           DATE_TRUNC('month', ct.transaction_datetime)::DATE AS month,
           SUM(cp.qty_purchased * cp.unit_price) AS revenue,
           SUM(cp.qty_purchased * ac.avg_unit_cost) AS cogs
    FROM customer_transaction ct
    JOIN customer_purchase cp ON cp.receipt_no = ct.receipt_no
    JOIN avg_cost ac ON ac.product_id = cp.product_id
    GROUP BY ct.store_id, month
),
shift_hours AS (
    SELECT sh.employee_id,
           pp.pay_period_id,
           DATE_TRUNC('month', sh.shift_date)::DATE AS month,
           SUM(EXTRACT(EPOCH FROM (sh.shift_end - sh.shift_start))::NUMERIC / 3600) AS hours
    FROM shift sh
    JOIN pay_period pp ON sh.shift_date BETWEEN pp.period_start AND pp.period_end
    GROUP BY sh.employee_id, pp.pay_period_id, month
),
period_pay AS (
    SELECT employee_id, pay_period_id,
           SUM(gross_pay) AS gross_pay,
           SUM(hours_worked) AS hours
    FROM payroll
    GROUP BY employee_id, pay_period_id
),
labor AS (
    SELECT e.store_id,
           h.month,
           SUM(p.gross_pay * h.hours / p.hours) AS payroll_cost
    FROM shift_hours h
    JOIN period_pay p ON p.employee_id = h.employee_id AND p.pay_period_id = h.pay_period_id
    JOIN employee e ON e.employee_id = h.employee_id
    GROUP BY e.store_id, h.month
),
expenses AS (
    SELECT store_id,
           DATE_TRUNC('month', expense_date)::DATE AS month,
           SUM(amount) AS other_expenses
    FROM expense_detail
    GROUP BY store_id, month
)
SELECT s.store_name,
       ex.month,
       ROUND(COALESCE(sa.revenue, 0), 2) AS revenue,
       ROUND(COALESCE(sa.cogs, 0), 2) AS cogs,
       ROUND(COALESCE(l.payroll_cost, 0), 2) AS payroll,
       ROUND(ex.other_expenses, 2) AS other_expenses,
       ROUND(COALESCE(sa.revenue, 0) - COALESCE(sa.cogs, 0)
             - COALESCE(l.payroll_cost, 0) - ex.other_expenses, 2) AS operating_profit,
       CASE
           WHEN COALESCE(sa.revenue, 0) - COALESCE(sa.cogs, 0)
                - COALESCE(l.payroll_cost, 0) - ex.other_expenses >= 0 THEN 'Profit'
           ELSE 'Loss'
       END AS result
FROM expenses ex
JOIN store s ON s.store_id = ex.store_id
LEFT JOIN sales sa ON sa.store_id = ex.store_id AND sa.month = ex.month
LEFT JOIN labor l ON l.store_id = ex.store_id AND l.month = ex.month
ORDER BY s.store_name, ex.month;


-- Q2: brooklyn stores ramp-up vs queens average

WITH monthly AS (
    SELECT s.store_name,
           CASE WHEN s.store_address LIKE '%Brooklyn%' THEN 'Brooklyn' ELSE 'Queens' END AS borough,
           DATE_TRUNC('month', ct.transaction_datetime)::DATE AS month,
           COUNT(DISTINCT ct.receipt_no) AS transactions,
           SUM(cp.qty_purchased * cp.unit_price) AS revenue
    FROM customer_transaction ct
    JOIN customer_purchase cp ON cp.receipt_no = ct.receipt_no
    JOIN store s ON s.store_id = ct.store_id
    WHERE ct.transaction_datetime >= '2026-09-01'
    GROUP BY s.store_name, borough, month
),
queens_avg AS (
    SELECT month, AVG(revenue) AS queens_avg_revenue
    FROM monthly
    WHERE borough = 'Queens'
    GROUP BY month
)
SELECT m.store_name,
       m.borough,
       m.month,
       m.transactions,
       ROUND(m.revenue, 2) AS revenue,
       ROUND(100 * (m.revenue - LAG(m.revenue) OVER (PARTITION BY m.store_name ORDER BY m.month))
             / LAG(m.revenue) OVER (PARTITION BY m.store_name ORDER BY m.month), 1) AS mom_growth_pct,
       ROUND(100 * m.revenue / q.queens_avg_revenue, 1) AS pct_of_queens_avg
FROM monthly m
JOIN queens_avg q ON q.month = m.month
ORDER BY m.borough, m.store_name, m.month;


-- Q3: pareto: how many products make 80% of gross profit

WITH avg_cost AS (
    SELECT product_id,
           SUM(unit_cost * qty_ordered) / SUM(qty_ordered) AS avg_unit_cost
    FROM purchase_detail
    GROUP BY product_id
),
product_profit AS (
    SELECT p.product_id,
           SUM(cp.qty_purchased * (cp.unit_price - ac.avg_unit_cost)) AS gross_profit
    FROM customer_purchase cp
    JOIN product p ON p.product_id = cp.product_id
    JOIN avg_cost ac ON ac.product_id = cp.product_id
    GROUP BY p.product_id
),
cumulative AS (
    SELECT product_id,
           gross_profit,
           SUM(gross_profit) OVER (ORDER BY gross_profit DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
               / SUM(gross_profit) OVER () AS cumulative_share
    FROM product_profit
)
SELECT CASE
           WHEN cumulative_share <= 0.80 THEN 'A: top 80% of profit'
           WHEN cumulative_share <= 0.95 THEN 'B: next 15% of profit'
           ELSE 'C: last 5% of profit'
       END AS product_class,
       COUNT(*) AS products,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM cumulative), 1) AS pct_of_products,
       ROUND(SUM(gross_profit), 2) AS gross_profit,
       ROUND(100 * SUM(gross_profit) / (SELECT SUM(gross_profit) FROM cumulative), 1) AS pct_of_profit
FROM cumulative
GROUP BY product_class
ORDER BY product_class;


-- Q4: thanksgiving demand, products with the biggest lift

WITH product_daily AS (
    SELECT p.product_name,
           c.category_name,
           SUM(cp.qty_purchased) FILTER (WHERE ct.transaction_datetime < '2026-11-01') / 27.0 AS baseline_daily_units,
           SUM(cp.qty_purchased) FILTER (WHERE ct.transaction_datetime >= '2026-11-16') / 10.0 AS holiday_daily_units
    FROM customer_purchase cp
    JOIN customer_transaction ct ON ct.receipt_no = cp.receipt_no
    JOIN product p ON p.product_id = cp.product_id
    JOIN category c ON c.category_id = p.category_id
    WHERE (ct.transaction_datetime >= '2026-10-05' AND ct.transaction_datetime < '2026-11-01')
       OR (ct.transaction_datetime >= '2026-11-16' AND ct.transaction_datetime < '2026-11-26')
    GROUP BY p.product_name, c.category_name
),
store_wide AS (
    SELECT SUM(holiday_daily_units) / SUM(baseline_daily_units) AS avg_lift
    FROM product_daily
)
SELECT pd.product_name,
       pd.category_name,
       ROUND(pd.baseline_daily_units, 1) AS normal_daily_units,
       ROUND(pd.holiday_daily_units, 1) AS holiday_daily_units,
       ROUND(100 * (pd.holiday_daily_units / pd.baseline_daily_units - 1), 1) AS lift_pct,
       ROUND(pd.holiday_daily_units / pd.baseline_daily_units / sw.avg_lift, 2) AS lift_vs_average_product,
       RANK() OVER (ORDER BY pd.holiday_daily_units / pd.baseline_daily_units DESC) AS lift_rank
FROM product_daily pd
CROSS JOIN store_wide sw
WHERE pd.baseline_daily_units > 0
ORDER BY lift_rank
LIMIT 15;


-- Q5: beef price increases, did they pay off (queens stores only)

WITH monthly_cost AS (
    SELECT pd.product_id,
           DATE_TRUNC('month', po.order_date)::DATE AS month,
           SUM(pd.unit_cost * pd.qty_ordered) / SUM(pd.qty_ordered) AS unit_cost
    FROM purchase_detail pd
    JOIN purchase_order po ON po.po_number = pd.po_number
    GROUP BY pd.product_id, month
),
beef_sales AS (
    SELECT CASE
               WHEN ct.transaction_datetime < '2026-08-01' THEN '1. Before increases (Jun-Jul)'
               WHEN ct.transaction_datetime < '2026-10-01' THEN '2. After first +8% (Aug-Sep)'
               ELSE '3. After second +8% (Oct-Nov)'
           END AS period,
           ct.transaction_datetime::DATE AS day,
           cp.qty_purchased,
           cp.unit_price,
           mc.unit_cost
    FROM customer_purchase cp
    JOIN customer_transaction ct ON ct.receipt_no = cp.receipt_no
    JOIN store s ON s.store_id = ct.store_id
    JOIN product p ON p.product_id = cp.product_id
    JOIN monthly_cost mc ON mc.product_id = cp.product_id
                        AND mc.month = DATE_TRUNC('month', ct.transaction_datetime)::DATE
    WHERE s.store_address NOT LIKE '%Brooklyn%'
      AND (p.product_name ILIKE '%beef%' OR p.product_name ILIKE '%ribeye%')
)
SELECT period,
       ROUND(SUM(qty_purchased * unit_price) / SUM(qty_purchased), 2) AS avg_shelf_price,
       ROUND(SUM(qty_purchased * unit_cost) / SUM(qty_purchased), 2) AS avg_vendor_cost,
       ROUND(SUM(qty_purchased)::NUMERIC / COUNT(DISTINCT day), 1) AS avg_daily_units,
       ROUND(SUM(qty_purchased * unit_price) / COUNT(DISTINCT day), 2) AS avg_daily_revenue,
       ROUND(SUM(qty_purchased * (unit_price - unit_cost)) / COUNT(DISTINCT day), 2) AS avg_daily_gross_profit,
       ROUND(100 * SUM(qty_purchased * (unit_price - unit_cost)) / SUM(qty_purchased * unit_price), 1) AS margin_pct
FROM beef_sales
GROUP BY period
ORDER BY period;


-- Q6: vendor cost change vs shelf price change by category, aug vs nov

WITH cost_month AS (
    SELECT pd.product_id,
           DATE_TRUNC('month', po.order_date)::DATE AS month,
           SUM(pd.unit_cost * pd.qty_ordered) / SUM(pd.qty_ordered) AS avg_cost
    FROM purchase_detail pd
    JOIN purchase_order po ON po.po_number = pd.po_number
    WHERE po.order_date >= '2026-08-01' AND po.order_date < '2026-12-01'
    GROUP BY pd.product_id, month
),
price_month AS (
    SELECT cp.product_id,
           DATE_TRUNC('month', ct.transaction_datetime)::DATE AS month,
           SUM(cp.qty_purchased * cp.unit_price) / SUM(cp.qty_purchased) AS avg_price,
           SUM(cp.qty_purchased) AS units
    FROM customer_purchase cp
    JOIN customer_transaction ct ON ct.receipt_no = cp.receipt_no
    WHERE ct.transaction_datetime >= '2026-08-01'
    GROUP BY cp.product_id, month
),
product_change AS (
    SELECT p.category_id,
           pn.units,
           cn.avg_cost / ca.avg_cost - 1 AS cost_change,
           pn.avg_price / pa.avg_price - 1 AS price_change
    FROM product p
    JOIN cost_month ca ON ca.product_id = p.product_id AND ca.month = '2026-08-01'
    JOIN cost_month cn ON cn.product_id = p.product_id AND cn.month = '2026-11-01'
    JOIN price_month pa ON pa.product_id = p.product_id AND pa.month = '2026-08-01'
    JOIN price_month pn ON pn.product_id = p.product_id AND pn.month = '2026-11-01'
)
SELECT c.category_name,
       ROUND(100 * SUM(pc.cost_change * pc.units) / SUM(pc.units), 1) AS vendor_cost_change_pct,
       ROUND(100 * SUM(pc.price_change * pc.units) / SUM(pc.units), 1) AS shelf_price_change_pct,
       ROUND(100 * (SUM(pc.price_change * pc.units) - SUM(pc.cost_change * pc.units)) / SUM(pc.units), 1) AS gap_pts,
       CASE
           WHEN SUM(pc.price_change * pc.units) < SUM(pc.cost_change * pc.units) - 0.01 * SUM(pc.units)
               THEN 'Margin squeezed: review prices'
           ELSE 'Prices kept up'
       END AS action
FROM product_change pc
JOIN category c ON c.category_id = pc.category_id
GROUP BY c.category_name
ORDER BY gap_pts;


-- Q7: snap lapse, which stores depend most on ebt

WITH receipts AS (
    SELECT ct.receipt_no,
           s.store_name,
           ct.transaction_datetime::DATE AS day,
           pt.payment_type,
           CASE
               WHEN ct.transaction_datetime < '2026-11-01' THEN 'before'
               WHEN ct.transaction_datetime < '2026-11-15' THEN 'lapse'
               ELSE 'restock'
           END AS period
    FROM customer_transaction ct
    JOIN store s ON s.store_id = ct.store_id
    JOIN payment_type pt ON pt.payment_type_id = ct.payment_type_id
    WHERE ct.transaction_datetime >= '2026-10-18'
      AND ct.transaction_datetime < '2026-11-22'
),
daily AS (
    SELECT store_name,
           period,
           COUNT(*)::NUMERIC / COUNT(DISTINCT day) AS daily_tx,
           (COUNT(*) FILTER (WHERE payment_type = 'EBT/SNAP'))::NUMERIC / COUNT(*) AS ebt_share
    FROM receipts
    GROUP BY store_name, period
)
SELECT store_name,
       ROUND(100 * MAX(ebt_share) FILTER (WHERE period = 'before'), 1) AS ebt_share_before_pct,
       ROUND(MAX(daily_tx) FILTER (WHERE period = 'before'), 0) AS daily_tx_before,
       ROUND(MAX(daily_tx) FILTER (WHERE period = 'lapse'), 0) AS daily_tx_during_lapse,
       ROUND(MAX(daily_tx) FILTER (WHERE period = 'restock'), 0) AS daily_tx_restock_week,
       ROUND(100 * MAX(ebt_share) FILTER (WHERE period = 'restock'), 1) AS ebt_share_restock_pct,
       RANK() OVER (ORDER BY MAX(ebt_share) FILTER (WHERE period = 'before') DESC) AS snap_exposure_rank
FROM daily
GROUP BY store_name
ORDER BY snap_exposure_rank;


-- Q8: vendor scorecard

WITH delivered_orders AS (
    SELECT po.vendor_id,
           po.po_number,
           po.delivery_date - po.expected_delivery AS days_late,
           SUM(pd.qty_ordered) AS qty_ordered,
           SUM(pd.qty_received) AS qty_received,
           SUM(pd.qty_received * pd.unit_cost) AS spend
    FROM purchase_order po
    JOIN purchase_detail pd ON pd.po_number = po.po_number
    WHERE po.delivery_date IS NOT NULL
    GROUP BY po.vendor_id, po.po_number, po.delivery_date, po.expected_delivery
)
SELECT v.vendor_name,
       COUNT(*) AS orders_delivered,
       ROUND(100.0 * COUNT(*) FILTER (WHERE d.days_late <= 0) / COUNT(*), 1) AS on_time_pct,
       ROUND(AVG(d.days_late) FILTER (WHERE d.days_late > 0), 1) AS avg_days_late_when_late,
       ROUND(100.0 * SUM(d.qty_received) / SUM(d.qty_ordered), 1) AS fill_rate_pct,
       ROUND(SUM(d.spend), 2) AS total_spend,
       RANK() OVER (ORDER BY (COUNT(*) FILTER (WHERE d.days_late <= 0))::NUMERIC / COUNT(*)
                             * SUM(d.qty_received) / SUM(d.qty_ordered) DESC) AS reliability_rank
FROM delivered_orders d
JOIN vendor v ON v.vendor_id = d.vendor_id
GROUP BY v.vendor_name
ORDER BY reliability_rank;


-- Q9: reorder list for low stock items

WITH recent_sales AS (
    SELECT ct.store_id,
           cp.product_id,
           SUM(cp.qty_purchased) / 28.0 AS avg_daily_units
    FROM customer_purchase cp
    JOIN customer_transaction ct ON ct.receipt_no = cp.receipt_no
    WHERE ct.transaction_datetime >= '2026-11-02'
    GROUP BY ct.store_id, cp.product_id
),
cheapest_vendor AS (
    SELECT vp.product_id,
           v.vendor_name,
           vp.unit_price AS vendor_cost,
           ROW_NUMBER() OVER (PARTITION BY vp.product_id ORDER BY vp.unit_price) AS rn
    FROM vendor_product vp
    JOIN vendor v ON v.vendor_id = vp.vendor_id
)
SELECT s.store_name,
       p.product_name,
       si.qty_on_hand,
       si.reorder_level,
       ROUND(rs.avg_daily_units, 1) AS avg_daily_units,
       ROUND(si.qty_on_hand / rs.avg_daily_units, 1) AS days_of_stock_left,
       CEIL(rs.avg_daily_units * 14 - si.qty_on_hand) AS order_qty_for_2_weeks,
       cv.vendor_name AS cheapest_vendor,
       ROUND(CEIL(rs.avg_daily_units * 14 - si.qty_on_hand) * cv.vendor_cost, 2) AS est_order_cost
FROM store_inventory si
JOIN store s ON s.store_id = si.store_id
JOIN product p ON p.product_id = si.product_id
JOIN recent_sales rs ON rs.store_id = si.store_id AND rs.product_id = si.product_id
JOIN cheapest_vendor cv ON cv.product_id = si.product_id AND cv.rn = 1
WHERE si.qty_on_hand <= si.reorder_level
ORDER BY days_of_stock_left, est_order_cost DESC;


-- Q10: cashiers on duty vs customers by time of day (oct-nov)

WITH hourly_tx AS (
    SELECT ct.store_id,
           DATE_TRUNC('hour', ct.transaction_datetime) AS hour_start,
           COUNT(*) AS transactions
    FROM customer_transaction ct
    WHERE ct.transaction_datetime >= '2026-10-01'
    GROUP BY ct.store_id, hour_start
),
cashiers_on_duty AS (
    SELECT h.store_id,
           h.hour_start,
           h.transactions,
           COUNT(sh.employee_id) AS cashiers
    FROM hourly_tx h
    LEFT JOIN employee e ON e.store_id = h.store_id
                        AND e.position_id = (SELECT position_id FROM public.position WHERE position_name = 'Cashier')
    LEFT JOIN shift sh ON sh.employee_id = e.employee_id
                      AND sh.shift_start <= h.hour_start
                      AND sh.shift_end > h.hour_start
    GROUP BY h.store_id, h.hour_start, h.transactions
),
by_block AS (
    SELECT store_id,
           CASE
               WHEN EXTRACT(HOUR FROM hour_start) < 11 THEN '1. Morning (7-11)'
               WHEN EXTRACT(HOUR FROM hour_start) < 14 THEN '2. Midday (11-14)'
               WHEN EXTRACT(HOUR FROM hour_start) < 17 THEN '3. Afternoon (14-17)'
               ELSE '4. Evening (17-22)'
           END AS time_block,
           AVG(transactions) AS avg_tx_per_hour,
           AVG(cashiers) AS avg_cashiers,
           SUM(transactions)::NUMERIC / NULLIF(SUM(cashiers), 0) AS tx_per_cashier_hour
    FROM cashiers_on_duty
    GROUP BY store_id, time_block
)
SELECT s.store_name,
       b.time_block,
       ROUND(b.avg_tx_per_hour, 1) AS avg_customers_per_hour,
       ROUND(b.avg_cashiers, 1) AS avg_cashiers_on_duty,
       ROUND(b.tx_per_cashier_hour, 1) AS customers_per_cashier,
       CASE
           WHEN b.tx_per_cashier_hour > 1.2 * AVG(b.tx_per_cashier_hour) OVER (PARTITION BY b.store_id) THEN 'Understaffed'
           WHEN b.tx_per_cashier_hour < 0.8 * AVG(b.tx_per_cashier_hour) OVER (PARTITION BY b.store_id) THEN 'Overstaffed'
           ELSE 'Balanced'
       END AS staffing_status
FROM by_block b
JOIN store s ON s.store_id = b.store_id
ORDER BY s.store_name, b.time_block;


-- Q11: payroll % of sales, overtime and sales per labor hour (sep 7 - nov 29)

WITH labor AS (
    SELECT e.store_id,
           SUM(pr.gross_pay) AS payroll_cost,
           SUM(pr.gross_pay) FILTER (WHERE pt.pay_type = 'Overtime') AS overtime_cost,
           SUM(pr.hours_worked) AS labor_hours
    FROM payroll pr
    JOIN employee e ON e.employee_id = pr.employee_id
    JOIN pay_type pt ON pt.pay_type_id = pr.pay_type_id
    JOIN pay_period pp ON pp.pay_period_id = pr.pay_period_id
    WHERE pp.period_start >= '2026-09-07'
    GROUP BY e.store_id
),
sales AS (
    SELECT ct.store_id,
           SUM(cp.qty_purchased * cp.unit_price) AS revenue
    FROM customer_transaction ct
    JOIN customer_purchase cp ON cp.receipt_no = ct.receipt_no
    WHERE ct.transaction_datetime >= '2026-09-07'
    GROUP BY ct.store_id
)
SELECT s.store_name,
       ROUND(sa.revenue, 2) AS revenue,
       ROUND(l.payroll_cost, 2) AS payroll_cost,
       ROUND(100 * l.payroll_cost / sa.revenue, 1) AS payroll_pct_of_sales,
       ROUND(COALESCE(l.overtime_cost, 0), 2) AS overtime_cost,
       ROUND(100 * COALESCE(l.overtime_cost, 0) / l.payroll_cost, 1) AS overtime_pct_of_payroll,
       ROUND(sa.revenue / l.labor_hours, 2) AS sales_per_labor_hour
FROM labor l
JOIN sales sa ON sa.store_id = l.store_id
JOIN store s ON s.store_id = l.store_id
ORDER BY payroll_pct_of_sales DESC, s.store_name;


-- Q12: payment mix and estimated card fees per store

WITH payment_sales AS (
    SELECT ct.store_id,
           pt.payment_type,
           SUM(cp.qty_purchased * cp.unit_price) AS revenue
    FROM customer_transaction ct
    JOIN customer_purchase cp ON cp.receipt_no = ct.receipt_no
    JOIN payment_type pt ON pt.payment_type_id = ct.payment_type_id
    GROUP BY ct.store_id, pt.payment_type
),
with_fees AS (
    -- assumed fee rates: credit/mobile 2.5%, debit 1%
    SELECT store_id,
           payment_type,
           revenue,
           revenue * CASE payment_type
                         WHEN 'Credit Card' THEN 0.025
                         WHEN 'Mobile Pay' THEN 0.025
                         WHEN 'Debit Card' THEN 0.010
                         ELSE 0
                     END AS est_fee
    FROM payment_sales
)
SELECT s.store_name,
       ROUND(100 * SUM(revenue) FILTER (WHERE payment_type = 'Cash') / SUM(revenue), 1) AS cash_pct,
       ROUND(100 * SUM(revenue) FILTER (WHERE payment_type IN ('Credit Card', 'Mobile Pay')) / SUM(revenue), 1) AS credit_and_mobile_pct,
       ROUND(100 * SUM(revenue) FILTER (WHERE payment_type = 'Debit Card') / SUM(revenue), 1) AS debit_pct,
       ROUND(100 * SUM(revenue) FILTER (WHERE payment_type = 'EBT/SNAP') / SUM(revenue), 1) AS ebt_pct,
       ROUND(SUM(est_fee), 2) AS est_card_fees,
       ROUND(100 * SUM(est_fee) / SUM(revenue), 2) AS fees_pct_of_revenue
FROM with_fees w
JOIN store s ON s.store_id = w.store_id
GROUP BY s.store_name
ORDER BY fees_pct_of_revenue DESC, s.store_name;
