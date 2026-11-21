CREATE OR REPLACE FUNCTION tf_order_structures_validate_restaurant()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    order_restaurant_id UUID;
    product_restaurant_id UUID;
BEGIN
    SELECT restaurant_id INTO order_restaurant_id FROM orders
    WHERE order_id = NEW.order_id;

    SELECT restaurant_id INTO product_restaurant_id from product
    WHERE product_id = NEW.product_id;

    IF order_restaurant_id != product_restaurant_id THEN
        RAISE EXCEPTION 'Продукт (id=%) принадлежит другому ресторану',
            NEW.product_id; 
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tf_product_validate_restaurant()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM order_structure os
        JOIN orders o ON os.order_id = o.order_id
        WHERE os.product_id = NEW.product_id and o.restaurant_id <> NEW.restaurant_id
    ) THEN
        RAISE EXCEPTION 'Изменение ресторана продукта нарушает принадлежность блюд заказам';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tf_order_validate_restaurant()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM order_structure os
        JOIN product p ON os.product_id = p.product_id
        WHERE os.order_id = NEW.order_id and p.restaurant_id <> NEW.restaurant_id
    ) THEN
        RAISE EXCEPTION 'Изменение ресторана заказа нарушает принадлежность блюд ресторану';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tf_payment_validate_amount()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ids UUID[];
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_ids := ARRAY[NEW.payment_id];
    ELSIF TG_OP = 'DELETE' THEN
        v_ids := ARRAY[OLD.payment_id];
    ELSE
        v_ids := ARRAY[OLD.payment_id, NEW.payment_id];
    END IF;

    IF EXISTS (
        SELECT 1
        FROM payment p
        JOIN orders o ON o.order_id = p.order_id
        LEFT JOIN payment_amount pa
            ON pa.payment_id = p.payment_id
        WHERE p.payment_id = ANY(v_ids)
          AND pa.amount IS DISTINCT FROM o.total_amount
    ) THEN
        RAISE EXCEPTION
            'У попытки оплаты отсутствует сумма или она не равна сумме заказа';
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tf_orders_validate_amount()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM orders o
        JOIN payment p ON p.order_id = o.order_id
        LEFT JOIN payment_amount pa
            ON pa.payment_id = p.payment_id
        WHERE o.order_id = NEW.order_id
          AND pa.amount IS DISTINCT FROM o.total_amount
    ) THEN
        RAISE EXCEPTION
            'Сумма попытки оплаты не соответствует сумме заказа';
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION sorokin_food.tf_payment_update_order_pay_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_order_id UUID;
    v_new_order_id UUID;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_new_order_id := NEW.order_id;
    ELSIF TG_OP = 'DELETE' THEN
        v_old_order_id := OLD.order_id;
    ELSE
        v_old_order_id := OLD.order_id;
        v_new_order_id := NEW.order_id;
    END IF;

    UPDATE sorokin_food.orders o
    SET pay_status = (
        CASE
            WHEN EXISTS (
                SELECT 1
                FROM sorokin_food.payment p
                WHERE p.order_id = o.order_id
                    AND p.status = 'успех'
            ) THEN 'оплачен'

            WHEN EXISTS (
                SELECT 1
                FROM sorokin_food.payment p
                WHERE p.order_id = o.order_id
                    AND p.status = 'в_обработке'
            ) THEN 'ожидает'

            WHEN EXISTS (
                SELECT 1
                FROM sorokin_food.payment p
                WHERE p.order_id = o.order_id
            ) THEN 'ошибка'

            ELSE 'ожидает'
        END
    )::sorokin_food.order_pay_status
    WHERE o.order_id IN (v_old_order_id, v_new_order_id);

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tf_review_validate_entity()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    CASE
        WHEN NEW.entity_type = 'заказ'
             AND NEW.entity_id <> NEW.order_id THEN
            RAISE EXCEPTION
                'entity_id должен совпадать с order_id';

        WHEN NEW.entity_type = 'ресторан'
             AND EXISTS (
                 SELECT 1
                 FROM orders o
                 WHERE o.order_id = NEW.order_id
                   AND o.restaurant_id <> NEW.entity_id
             ) THEN
            RAISE EXCEPTION
                'Отзыв должен относиться к ресторану заказа';

        WHEN NEW.entity_type = 'блюдо'
             AND NOT EXISTS (
                 SELECT 1
                 FROM order_structure os
                 WHERE os.order_id = NEW.order_id
                   AND os.product_id = NEW.entity_id
             ) THEN
            RAISE EXCEPTION
                'Отзыв должен относиться к блюду из заказа';

        ELSE NULL;
    END CASE;

    RETURN NEW;
END;
$$;


CREATE OR REPLACE FUNCTION rating_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    target_row review%ROWTYPE;
    i INT;
BEGIN
    FOR i IN 1..2 LOOP
        IF i = 1 THEN
            IF TG_OP = 'INSERT' THEN
                target_row := NEW;
            ELSE
                target_row := OLD;
            END IF;
        ELSE
            IF TG_OP <> 'UPDATE' THEN
                EXIT;
            END IF;

            IF OLD.entity_id = NEW.entity_id
               AND OLD.entity_type = NEW.entity_type THEN
                EXIT;
            END IF;
            target_row := NEW;
        END IF;

        CASE
            WHEN target_row.entity_type = 'блюдо' THEN
                UPDATE product
                SET rating = (
                    SELECT AVG(r.rating)
                    FROM review r
                    WHERE r.entity_type = 'блюдо'
                      AND r.entity_id = target_row.entity_id
                )
                WHERE product_id = target_row.entity_id;

            WHEN target_row.entity_type = 'ресторан' THEN
                UPDATE restaurant
                SET rating = (
                    SELECT AVG(r.rating)
                    FROM review r
                    WHERE r.entity_type = 'ресторан'
                      AND r.entity_id = target_row.entity_id
                )
                WHERE restaurant_id = target_row.entity_id;
            ELSE
                NULL;
        END CASE;
    END LOOP;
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
AS $$
    WITH delivered AS MATERIALIZED (
        SELECT order_id, restaurant_id, client_id, total_amount
        FROM orders
        WHERE status = 'доставлен'
    ),
    amounts AS (
        SELECT
            restaurant_id,
            SUM(total_amount) AS total_amount,
            AVG(total_amount) AS avg_amount
        FROM delivered
        GROUP BY restaurant_id
    ),
    popular_products AS (
        SELECT
            d.restaurant_id,
            os.product_id,
            SUM(os.quantity) AS total_quantity
        FROM delivered d
        JOIN order_structure os ON os.order_id = d.order_id
        GROUP BY d.restaurant_id, os.product_id
    ),
    best_products AS (
        SELECT DISTINCT ON (restaurant_id)
            restaurant_id,
            product_id
        FROM popular_products
        ORDER BY restaurant_id, total_quantity DESC, RANDOM()
    ),
    active_clients AS (
        SELECT
            restaurant_id,
            client_id,
            COUNT(*) AS orders_count
        FROM delivered
        GROUP BY restaurant_id, client_id
    ),
    best_clients AS (
        SELECT DISTINCT ON (restaurant_id)
            restaurant_id,
            client_id
        FROM active_clients
        ORDER BY restaurant_id, orders_count DESC, RANDOM()
    )
    SELECT
        r.restaurant_name::TEXT,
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

CREATE OR REPLACE FUNCTION tf_order_structure_snapshot_price()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT'
       OR NEW.product_id IS DISTINCT FROM OLD.product_id THEN

        SELECT p.price
        INTO NEW.unit_price
        FROM product p
        WHERE p.product_id = NEW.product_id;

    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tf_order_validate_composition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ids UUID[];
    v_id UUID;
    v_amount NUMERIC;
    v_count BIGINT;
    v_sum NUMERIC;
BEGIN
    IF TG_TABLE_NAME = 'orders' THEN
        v_ids := ARRAY[NEW.order_id];
    ELSIF TG_OP = 'INSERT' THEN
        v_ids := ARRAY[NEW.order_id];
    ELSIF TG_OP = 'DELETE' THEN
        v_ids := ARRAY[OLD.order_id];
    ELSE
        v_ids := ARRAY[OLD.order_id, NEW.order_id];
    END IF;

    FOR v_id IN
        SELECT DISTINCT id
        FROM unnest(v_ids) AS id
        WHERE id IS NOT NULL
    LOOP
        SELECT order_amount
        INTO v_amount
        FROM orders
        WHERE order_id = v_id
        FOR UPDATE;

        IF NOT FOUND THEN
            CONTINUE;
        END IF;

        SELECT
            COUNT(*),
            ROUND(SUM(unit_price * quantity), 2)
        INTO v_count, v_sum
        FROM order_structure
        WHERE order_id = v_id;

        IF v_count = 0 THEN
            RAISE EXCEPTION
                'Заказ % должен содержать минимум одну позицию',
                v_id;
        END IF;

        IF v_amount IS DISTINCT FROM v_sum THEN
            RAISE EXCEPTION
                'Сумма заказа %: указано %, сумма позиций %',
                v_id, v_amount, v_sum;
        END IF;
    END LOOP;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tf_review_validate_author()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ids UUID[];
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_ids := ARRAY[NEW.review_id];
    ELSIF TG_OP = 'DELETE' THEN
        v_ids := ARRAY[OLD.review_id];
    ELSE
        v_ids := ARRAY[OLD.review_id, NEW.review_id];
    END IF;

    IF EXISTS (
        SELECT 1
        FROM review r
        JOIN orders o ON o.order_id = r.order_id
        LEFT JOIN review_author ra
            ON ra.review_id = r.review_id
        WHERE r.review_id = ANY(v_ids)
          AND ra.client_id IS DISTINCT FROM o.client_id
    ) THEN
        RAISE EXCEPTION
            'Автор отзыва отсутствует или не совпадает с клиентом заказа';
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tf_orders_validate_review_links()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM orders o
        JOIN review r ON r.order_id = o.order_id
        LEFT JOIN review_author ra
            ON ra.review_id = r.review_id
        WHERE o.order_id = NEW.order_id
          AND (
              ra.client_id IS DISTINCT FROM o.client_id
              OR (
                  r.entity_type = 'ресторан'
                  AND r.entity_id <> o.restaurant_id
              )
          )
    ) THEN
        RAISE EXCEPTION
            'Изменение заказа нарушает связь с отзывами';
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tf_order_structure_validate_reviews()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM review r
        WHERE r.order_id = OLD.order_id
          AND r.entity_type = 'блюдо'
          AND r.entity_id = OLD.product_id
          AND NOT EXISTS (
              SELECT 1
              FROM order_structure os
              WHERE os.order_id = r.order_id
                AND os.product_id = r.entity_id
          )
    ) THEN
        RAISE EXCEPTION
            'Нельзя убрать блюдо % из заказа %: на него есть отзыв',
            OLD.product_id, OLD.order_id;
    END IF;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tf_orders_validate_pay_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM orders o
        WHERE o.order_id = NEW.order_id
          AND o.pay_status IS DISTINCT FROM (
              CASE
                  WHEN EXISTS (
                      SELECT 1 FROM payment p
                      WHERE p.order_id = o.order_id
                        AND p.status = 'успех'
                  ) THEN 'оплачен'

                  WHEN EXISTS (
                      SELECT 1 FROM payment p
                      WHERE p.order_id = o.order_id
                        AND p.status = 'в_обработке'
                  ) THEN 'ожидает'

                  WHEN EXISTS (
                      SELECT 1 FROM payment p
                      WHERE p.order_id = o.order_id
                  ) THEN 'ошибка'

                  ELSE 'ожидает'
              END
          )::order_pay_status
    ) THEN
        RAISE EXCEPTION
            'Статус оплаты заказа не соответствует попыткам оплаты';
    END IF;

    RETURN NULL;
END;
$$;