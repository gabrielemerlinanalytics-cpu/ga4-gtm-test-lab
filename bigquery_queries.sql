-- Sostituisci `PROJECT.analytics_XXXXXXX` con il tuo dataset GA4 (export streaming o daily)

-- 1) Sanity check: volumi per evento negli ultimi 7 giorni
SELECT event_date, event_name, COUNT(*) AS events, COUNT(DISTINCT user_pseudo_id) AS users
FROM `PROJECT.analytics_XXXXXXX.events_*`
WHERE _TABLE_SUFFIX BETWEEN FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 7 DAY)) AND FORMAT_DATE('%Y%m%d', CURRENT_DATE())
GROUP BY 1,2 ORDER BY 1 DESC, 3 DESC;

-- 2) Purchase: deduplica per transaction_id e verifica duplicati
SELECT ecommerce.transaction_id, COUNT(*) AS n_hits, SUM(ecommerce.purchase_revenue) AS revenue
FROM `PROJECT.analytics_XXXXXXX.events_*`
WHERE event_name = 'purchase' AND ecommerce.transaction_id IS NOT NULL
GROUP BY 1 HAVING n_hits > 1;

-- 3) Copertura consenso: quota di eventi per stato analytics_storage
SELECT privacy_info.analytics_storage AS analytics_storage,
       COUNT(*) AS events,
       ROUND(COUNT(*) / SUM(COUNT(*)) OVER (), 3) AS share
FROM `PROJECT.analytics_XXXXXXX.events_*`
GROUP BY 1;

-- 4) Sessioni (session_id da event_params) e funnel semplice
WITH e AS (
  SELECT user_pseudo_id,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key='ga_session_id') AS session_id,
    event_name
  FROM `PROJECT.analytics_XXXXXXX.events_*`
  WHERE event_name IN ('view_item','add_to_cart','begin_checkout','purchase'))
SELECT event_name, COUNT(DISTINCT CONCAT(user_pseudo_id, CAST(session_id AS STRING))) AS sessions
FROM e GROUP BY 1
ORDER BY CASE event_name WHEN 'view_item' THEN 1 WHEN 'add_to_cart' THEN 2 WHEN 'begin_checkout' THEN 3 ELSE 4 END;

-- 5) Riconciliazione con backend: GA4 vs ordini reali (tabella orders di esempio)
WITH ga AS (
  SELECT DISTINCT ecommerce.transaction_id AS tid, ecommerce.purchase_revenue AS rev
  FROM `PROJECT.analytics_XXXXXXX.events_*` WHERE event_name='purchase')
SELECT COUNT(o.order_id) AS orders_backend, COUNT(ga.tid) AS orders_ga4,
       ROUND(1 - COUNT(ga.tid)/COUNT(o.order_id), 3) AS gap_pct
FROM `PROJECT.demo.orders` o LEFT JOIN ga ON ga.tid = o.order_id;
