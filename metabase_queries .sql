/* Total Revenue */
SELECT
    ROUND(COALESCE(SUM(cp.qty_purchased * cp.unit_price), 0), 2) AS total_revenue
FROM public.customer_purchase AS cp;

/* Total Transactions */
SELECT
    COUNT(*) AS total_transactions
FROM public.customer_transaction;

/* Revenue by Store */
SELECT
    s.store_name,
    ROUND(SUM(cp.qty_purchased * cp.unit_price), 2) AS revenue
FROM public.store AS s
JOIN public.customer_transaction AS ct
    ON ct.store_id = s.store_id
JOIN public.customer_purchase AS cp
    ON cp.receipt_no = ct.receipt_no
GROUP BY s.store_id, s.store_name
ORDER BY revenue DESC;

/* Monthly Revenue */
SELECT
    DATE_TRUNC('month', ct.transaction_datetime)::DATE AS month,
    ROUND(SUM(cp.qty_purchased * cp.unit_price), 2) AS revenue
FROM public.customer_transaction AS ct
JOIN public.customer_purchase AS cp
    ON cp.receipt_no = ct.receipt_no
GROUP BY 1
ORDER BY 1;

/* Low Stock by Store */
SELECT
    s.store_name,
    COUNT(si.product_id) FILTER (
        WHERE si.qty_on_hand <= si.reorder_level
    ) AS low_stock_products
FROM public.store AS s
LEFT JOIN public.store_inventory AS si
    ON si.store_id = s.store_id
GROUP BY s.store_id, s.store_name
ORDER BY low_stock_products DESC, s.store_name;
