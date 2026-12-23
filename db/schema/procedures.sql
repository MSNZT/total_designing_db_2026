CREATE OR REPLACE PROCEDURE add_product(
    p_restaurant_id UUID,
    p_product_category_id UUID,
    p_name VARCHAR,
    p_price NUMERIC,
    p_rating NUMERIC,
    p_status sorokin_food.dish_status,
    p_description TEXT,
    p_photo_url TEXT DEFAULT NULL
)
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
BEGIN
    INSERT INTO product (
        product_name, product_category_id, price, restaurant_id,
        photo_url, rating, status, description
    )
    VALUES (
        p_name, p_product_category_id, p_price, p_restaurant_id,
        p_photo_url, p_rating, p_status, p_description
    );
END;
$$;

CREATE OR REPLACE PROCEDURE courier_salary()
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
DECLARE
    v_month DATE := DATE_TRUNC('month', CURRENT_DATE)::DATE;
    v_next_month DATE := (v_month + INTERVAL '1 month')::DATE;
    v_year INT := EXTRACT(YEAR FROM v_month)::INT;
    v_month_number INT := EXTRACT(MONTH FROM v_month)::INT;
BEGIN
    WITH monthly AS (
        SELECT courier_id,
               COUNT(*) AS delivery_count,
               SUM(commission) AS commission_sum
        FROM orders
        WHERE status = 'доставлен'
          AND order_timestamp >= v_month
          AND order_timestamp < v_next_month
        GROUP BY courier_id
    ),
    calculated AS MATERIALIZED (
        SELECT c.courier_id,
               COALESCE(cp.coefficient_used, c.coefficient) AS coefficient_used,
               COALESCE(m.commission_sum, 0) AS commission_sum,
               CASE
                   WHEN COALESCE(m.delivery_count, 0) <= 150 THEN 0.1
                   WHEN m.delivery_count <= 250 THEN 0.2
                   WHEN m.delivery_count <= 500 THEN 0.3
                   ELSE 0.5
               END AS next_coefficient
        FROM courier c
        LEFT JOIN monthly m ON m.courier_id = c.courier_id
        LEFT JOIN courier_pay cp ON cp.courier_id = c.courier_id
                                AND cp.year = v_year
                                AND cp.month = v_month_number
        WHERE c.hire_date < v_next_month
          AND (c.status <> 'уволен' OR c.dismissal_date >= v_month)
    ),
    payroll AS (
        INSERT INTO courier_pay (year, month, courier_id, amount, coefficient_used)
        SELECT v_year, v_month_number, courier_id,
               ROUND(commission_sum * coefficient_used, 2), coefficient_used
        FROM calculated
        ON CONFLICT (year, month, courier_id)
        DO UPDATE SET amount = EXCLUDED.amount,
                      coefficient_used = EXCLUDED.coefficient_used
        RETURNING courier_id
    )
    UPDATE courier c
    SET coefficient = s.next_coefficient
    FROM calculated s
    JOIN payroll p ON p.courier_id = s.courier_id
    WHERE c.courier_id = s.courier_id
      AND c.status <> 'уволен';
END;
$$;