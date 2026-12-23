CREATE OR REPLACE FUNCTION rating_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
DECLARE
    v_old_id UUID;
    v_old_type entity_type;
    v_new_id UUID;
    v_new_type entity_type;
BEGIN
    CASE TG_OP
        WHEN 'INSERT' THEN
            v_new_id := NEW.entity_id;
            v_new_type := NEW.entity_type;
        WHEN 'DELETE' THEN
            v_old_id := OLD.entity_id;
            v_old_type := OLD.entity_type;
        WHEN 'UPDATE' THEN
            IF (OLD.entity_id, OLD.entity_type, OLD.rating)
               IS NOT DISTINCT FROM
               (NEW.entity_id, NEW.entity_type, NEW.rating) THEN
                RETURN NULL;
            END IF;
            v_old_id := OLD.entity_id;
            v_old_type := OLD.entity_type;
            v_new_id := NEW.entity_id;
            v_new_type := NEW.entity_type;
    END CASE;

    IF v_old_type = 'блюдо' OR v_new_type = 'блюдо' THEN
        UPDATE product p
        SET rating = (
            SELECT ROUND(AVG(r.rating), 2)
            FROM review r
            WHERE r.entity_type = 'блюдо'
              AND r.entity_id = p.product_id
        )
        WHERE (v_old_type = 'блюдо' AND p.product_id = v_old_id)
           OR (v_new_type = 'блюдо' AND p.product_id = v_new_id);
    END IF;

    IF v_old_type = 'ресторан' OR v_new_type = 'ресторан' THEN
        UPDATE restaurant rest
        SET rating = (
            SELECT ROUND(AVG(r.rating), 2)
            FROM review r
            WHERE r.entity_type = 'ресторан'
              AND r.entity_id = rest.restaurant_id
        )
        WHERE (v_old_type = 'ресторан' AND rest.restaurant_id = v_old_id)
           OR (v_new_type = 'ресторан' AND rest.restaurant_id = v_new_id);
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION get_statistic()
RETURNS TABLE (
    restaurant_name TEXT,
    best_product_name TEXT,
    total_amount NUMERIC,
    avg_amount NUMERIC,
    best_user TEXT
)
LANGUAGE sql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
    WITH delivered AS MATERIALIZED (
        SELECT order_id, restaurant_id, client_id, total_amount
        FROM orders
        WHERE status = 'доставлен'
    ),
    amounts AS (
        SELECT restaurant_id,
               SUM(total_amount) AS total_amount,
               AVG(total_amount) AS avg_amount
        FROM delivered
        GROUP BY restaurant_id
    ),
    product_counts AS MATERIALIZED (
        SELECT d.restaurant_id, os.product_id, SUM(os.quantity) AS quantity_sum
        FROM delivered d
        JOIN order_structure os ON os.order_id = d.order_id
        GROUP BY d.restaurant_id, os.product_id
    ),
    product_max AS (
        SELECT restaurant_id, MAX(quantity_sum) AS max_quantity
        FROM product_counts
        GROUP BY restaurant_id
    ),
    product_ties AS (
        SELECT p.restaurant_id, ARRAY_AGG(p.product_id) AS ids
        FROM product_counts p
        JOIN product_max m ON m.restaurant_id = p.restaurant_id
                          AND m.max_quantity = p.quantity_sum
        GROUP BY p.restaurant_id
    ),
    best_products AS (
        SELECT restaurant_id, ids[1 + FLOOR(RANDOM() * CARDINALITY(ids))::INT] AS product_id
        FROM product_ties
    ),
    client_counts AS MATERIALIZED (
        SELECT restaurant_id, client_id, COUNT(*) AS order_count
        FROM delivered
        GROUP BY restaurant_id, client_id
    ),
    client_max AS (
        SELECT restaurant_id, MAX(order_count) AS max_orders
        FROM client_counts
        GROUP BY restaurant_id
    ),
    client_ties AS (
        SELECT c.restaurant_id, ARRAY_AGG(c.client_id) AS ids
        FROM client_counts c
        JOIN client_max m ON m.restaurant_id = c.restaurant_id
                         AND m.max_orders = c.order_count
        GROUP BY c.restaurant_id
    ),
    best_clients AS (
        SELECT restaurant_id, ids[1 + FLOOR(RANDOM() * CARDINALITY(ids))::INT] AS client_id
        FROM client_ties
    )
    SELECT r.restaurant_name::TEXT,
           p.product_name::TEXT,
           COALESCE(a.total_amount, 0),
           a.avg_amount,
           c.login::TEXT
    FROM restaurant r
    LEFT JOIN amounts a ON a.restaurant_id = r.restaurant_id
    LEFT JOIN best_products bp ON bp.restaurant_id = r.restaurant_id
    LEFT JOIN product p ON p.product_id = bp.product_id
    LEFT JOIN best_clients bc ON bc.restaurant_id = r.restaurant_id
    LEFT JOIN client c ON c.client_id = bc.client_id;
$$;

CREATE OR REPLACE FUNCTION payment_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
DECLARE
    v_old_order UUID;
    v_new_order UUID;
BEGIN
    CASE TG_OP
        WHEN 'INSERT' THEN v_new_order := NEW.order_id;
        WHEN 'DELETE' THEN v_old_order := OLD.order_id;
        WHEN 'UPDATE' THEN
            v_old_order := OLD.order_id;
            v_new_order := NEW.order_id;
    END CASE;

    UPDATE orders o
    SET pay_status = (
        SELECT CASE WHEN BOOL_OR(p.status='успех') THEN 'оплачен'
                    WHEN BOOL_OR(p.status='в_обработке') OR COUNT(*)=0 THEN 'ожидает'
                    ELSE 'ошибка' END::order_pay_status
        FROM payment p WHERE p.order_id=o.order_id
    )
    WHERE o.order_id IN (v_old_order,v_new_order);
    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION validate_review_target()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
BEGIN
    IF NEW.entity_type='блюдо' AND NOT EXISTS (
        SELECT 1 FROM order_structure
        WHERE order_id=NEW.order_id AND product_id=NEW.entity_id
    ) THEN
        RAISE EXCEPTION 'Блюдо отзыва не входит в заказ (BR-9.2)'
            USING ERRCODE='23514';
    ELSIF NEW.entity_type='ресторан' AND NOT EXISTS (
        SELECT 1 FROM orders
        WHERE order_id=NEW.order_id AND restaurant_id=NEW.entity_id
    ) THEN
        RAISE EXCEPTION 'Ресторан отзыва не соответствует заказу (BR-9.2)'
            USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION validate_order_item()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
DECLARE
    v_removing BOOLEAN := FALSE;
BEGIN
    IF TG_OP='DELETE' THEN
        v_removing := TRUE;
    ELSIF TG_OP='UPDATE' THEN
        v_removing := (OLD.order_id,OLD.product_id)
                      IS DISTINCT FROM (NEW.order_id,NEW.product_id);
    END IF;

    IF v_removing THEN
        IF EXISTS (
            SELECT 1 FROM review r
            WHERE r.order_id=OLD.order_id AND r.entity_type='блюдо'
              AND r.entity_id=OLD.product_id
        ) THEN
            RAISE EXCEPTION 'Позиция заказа используется в отзыве (BR-9.2)'
                USING ERRCODE='23514';
        END IF;
    END IF;
    IF TG_OP='DELETE' THEN RETURN OLD; END IF;

    IF EXISTS (
        SELECT 1 FROM orders o CROSS JOIN product p
        WHERE o.order_id=NEW.order_id AND p.product_id=NEW.product_id
          AND o.restaurant_id<>p.restaurant_id
    ) THEN
        RAISE EXCEPTION 'Блюдо относится к другому ресторану (BR-7.3)'
            USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION validate_restaurant_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
BEGIN
    IF OLD.restaurant_id IS NOT DISTINCT FROM NEW.restaurant_id THEN
        RETURN NEW;
    END IF;
    IF TG_TABLE_NAME='orders' THEN
        IF EXISTS (
            SELECT 1 FROM order_structure s JOIN product p USING(product_id)
            WHERE s.order_id=OLD.order_id AND p.restaurant_id<>NEW.restaurant_id
        ) OR EXISTS (
            SELECT 1 FROM review r
            WHERE r.order_id=OLD.order_id AND r.entity_type='ресторан'
              AND r.entity_id<>NEW.restaurant_id
        ) THEN
            RAISE EXCEPTION 'Смена ресторана нарушает состав или отзыв (BR-7.3, BR-9.2)'
                USING ERRCODE='23514';
        END IF;
    ELSIF TG_TABLE_NAME='product' THEN
        IF EXISTS (
            SELECT 1 FROM order_structure s JOIN orders o USING(order_id)
            WHERE s.product_id=OLD.product_id AND o.restaurant_id<>NEW.restaurant_id
        ) THEN
            RAISE EXCEPTION 'Смена ресторана блюда нарушает состав заказа (BR-7.3)'
                USING ERRCODE='23514';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;