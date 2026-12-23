CREATE OR REPLACE PROCEDURE insert_test_data(value INT)
LANGUAGE plpgsql
SET sorokin_food.generating TO 'on'
SET search_path TO sorokin_food, exts, pg_catalog
AS $$
DECLARE
    v_now TIMESTAMP := LOCALTIMESTAMP;
    v_start TIMESTAMP := GREATEST(
        DATE_TRUNC('month', CURRENT_DATE - INTERVAL '5 months'),
        LOCALTIMESTAMP - INTERVAL '180 days'
    );
    v_month DATE := DATE_TRUNC('month', CURRENT_DATE)::DATE;
    alphabet CONSTANT TEXT := 'абвгдеёжзийклмнопрстуфхцчшщъыьэюя';

    v_addresses UUID[] := ARRAY[]::UUID[];
    v_clients UUID[] := ARRAY[]::UUID[];
    v_couriers UUID[] := ARRAY[]::UUID[];
    v_active INT[] := ARRAY[]::INT[];
    v_hires DATE[] := ARRAY[]::DATE[];
    v_dismissals DATE[] := ARRAY[]::DATE[];
    v_categories UUID[] := ARRAY[]::UUID[];
    v_restaurants UUID[] := ARRAY[]::UUID[];
    v_products UUID[] := ARRAY[]::UUID[];

    v_courier_statuses courier_status[] := enum_range(NULL::courier_status);
    v_restaurant_statuses restaurant_status[] := enum_range(NULL::restaurant_status);
    v_dish_statuses dish_status[] := enum_range(NULL::dish_status);
    v_order_statuses order_status[] := enum_range(NULL::order_status);
    v_open_statuses order_status[];
    v_payment_types payment_type[] := enum_range(NULL::payment_type);
    v_payment_statuses payment_status[] := enum_range(NULL::payment_status);
    v_failed_statuses payment_status[];
    v_entity_types entity_type[] := enum_range(NULL::entity_type);
    v_review_types entity_type[];

    v_menu UUID[];
    v_prices NUMERIC[];
    v_menu_statuses dish_status[];
    v_order_ids UUID[];
    v_created_times TIMESTAMP[];
    v_totals NUMERIC[];
    v_paid BOOLEAN[];
    v_payment_states payment_status[];
    v_payment_targets INT[];
    v_payment_state payment_status;
    v_id UUID;
    v_restaurant_id UUID;
    v_client_id UUID;
    v_order_id UUID;
    v_courier_status courier_status;
    v_restaurant_status restaurant_status;
    v_dish_status dish_status;
    v_status order_status;
    v_kind entity_type;
    v_kind_swap entity_type;
    v_hire DATE;
    v_dismissal DATE;
    v_created TIMESTAMP;
    v_delivery TIMESTAMP;
    v_latest TIMESTAMP;
    v_client_idx INT;
    v_courier_idx INT;
    v_offset INT;
    v_count INT;
    v_positions INT[];
    v_quantities NUMERIC[];
    v_amount NUMERIC;
    v_total NUMERIC;
    v_extra NUMERIC;
    v_price NUMERIC;
    v_swap INT;
    v_idx INT;
    v_target UUID;
    v_target_idx INT;
    v_attempt_count INT;
BEGIN
    IF value IS NULL OR value <= 0 THEN
        RAISE EXCEPTION 'value должно быть положительным целым числом';
    END IF;

    SELECT ARRAY_AGG(s) INTO v_open_statuses
    FROM UNNEST(v_order_statuses) AS t(s) WHERE s <> 'доставлен';
    SELECT ARRAY_AGG(s) INTO v_failed_statuses
    FROM UNNEST(v_payment_statuses) AS t(s) WHERE s <> 'успех';

    FOR i IN 1..value * 5 LOOP
        LOOP
            INSERT INTO address (street, house_number, apartment_office)
            VALUES (
                SUBSTRING(REPEAT(alphabet, 6), 1 + FLOOR(RANDOM()*33)::INT, 1 + FLOOR(RANDOM()*150)::INT),
                LEFT(REPEAT(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT, 20), 1 + FLOOR(RANDOM()*20)::INT),
                CASE WHEN RANDOM() < 0.25 THEN NULL ELSE
                    LEFT(REPEAT(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT, 20), 1 + FLOOR(RANDOM()*20)::INT)
                END
            )
            ON CONFLICT DO NOTHING
            RETURNING address_id INTO v_id;
            EXIT WHEN FOUND;
        END LOOP;
        v_addresses := ARRAY_APPEND(v_addresses, v_id);
    END LOOP;

    FOR i IN 1..value LOOP
        LOOP
            INSERT INTO client (login, password, phone_number)
            VALUES (
                LEFT(REPEAT(MD5(RANDOM()::TEXT), 2), 1 + FLOOR(RANDOM()*50)::INT),
                MD5(RANDOM()::TEXT),
                '+7' || LPAD(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT, 10, '0')
            )
            ON CONFLICT DO NOTHING
            RETURNING client_id INTO v_id;
            EXIT WHEN FOUND;
        END LOOP;
        v_clients := ARRAY_APPEND(v_clients, v_id);

        INSERT INTO product_category (product_category_name)
        VALUES (LEFT(REPEAT(MD5(RANDOM()::TEXT), 8), 1 + FLOOR(RANDOM()*255)::INT))
        RETURNING product_category_id INTO v_id;
        v_categories := ARRAY_APPEND(v_categories, v_id);

        v_courier_status := v_courier_statuses[1 + FLOOR(RANDOM()*CARDINALITY(v_courier_statuses))::INT];
        WHILE i = 1 AND v_courier_status = 'уволен' LOOP
            v_courier_status := v_courier_statuses[1 + FLOOR(RANDOM()*CARDINALITY(v_courier_statuses))::INT];
        END LOOP;
        v_hire := v_start::DATE + FLOOR(RANDOM()*25)::INT;
        v_dismissal := CASE WHEN v_courier_status = 'уволен' THEN
            v_month + FLOOR(RANDOM()*(CURRENT_DATE-v_month+1))::INT END;

        INSERT INTO courier (
            last_name, first_name, middle_name, phone_number,
            status, hire_date, dismissal_date, coefficient
        )
        VALUES (
            SUBSTRING(REPEAT(alphabet, 3), 1 + FLOOR(RANDOM()*33)::INT, 1 + FLOOR(RANDOM()*50)::INT),
            SUBSTRING(REPEAT(alphabet, 3), 1 + FLOOR(RANDOM()*33)::INT, 1 + FLOOR(RANDOM()*50)::INT),
            SUBSTRING(REPEAT(alphabet, 3), 1 + FLOOR(RANDOM()*33)::INT, 1 + FLOOR(RANDOM()*50)::INT),
            '+7' || LPAD(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT, 10, '0'),
            v_courier_status, v_hire, v_dismissal, 0.1
        )
        RETURNING courier_id INTO v_id;
        v_couriers := ARRAY_APPEND(v_couriers, v_id);
        v_hires := ARRAY_APPEND(v_hires, v_hire);
        v_dismissals := ARRAY_APPEND(v_dismissals, v_dismissal);
        IF v_courier_status <> 'уволен' THEN
            v_active := ARRAY_APPEND(v_active, i);
        END IF;
    END LOOP;

    INSERT INTO client_address (client_id, address_id)
    SELECT v_clients[c], v_addresses[value + (c-1)*4 + a]
    FROM generate_series(1,value) AS cl(c)
    CROSS JOIN generate_series(1,4) AS ad(a);

    v_offset := FLOOR(RANDOM()*value)::INT;
    FOR r IN 1..value LOOP
        v_restaurant_status := v_restaurant_statuses[1 + FLOOR(RANDOM()*CARDINALITY(v_restaurant_statuses))::INT];
        INSERT INTO restaurant (
            restaurant_name, address_id, description, work_start, work_end,
            inn, ogrn, checking_account, rating, status
        )
        VALUES (
            LEFT(REPEAT(MD5(RANDOM()::TEXT), 2), 1 + FLOOR(RANDOM()*50)::INT),
            v_addresses[r],
            LEFT(REPEAT(MD5(RANDOM()::TEXT), 16), 1 + FLOOR(RANDOM()*512)::INT),
            TIME '08:00' + RANDOM()*INTERVAL '4 hours',
            TIME '18:00' + RANDOM()*INTERVAL '6 hours',
            CASE WHEN RANDOM()<0.5 THEN LPAD(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT,10,'0')
                 ELSE LPAD(FLOOR(RANDOM()*1000000000000)::BIGINT::TEXT,12,'0') END,
            CASE WHEN RANDOM()<0.5 THEN LPAD(FLOOR(RANDOM()*10000000000000)::BIGINT::TEXT,13,'0')
                 ELSE LPAD(FLOOR(RANDOM()*1000000000000000)::BIGINT::TEXT,15,'0') END,
            LPAD(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT,10,'0')
              || LPAD(FLOOR(RANDOM()*10000000000)::BIGINT::TEXT,10,'0'),
            NULL, v_restaurant_status
        )
        RETURNING restaurant_id INTO v_restaurant_id;
        v_restaurants := ARRAY_APPEND(v_restaurants, v_restaurant_id);

        v_menu := ARRAY[]::UUID[];
        v_prices := ARRAY[]::NUMERIC[];
        v_menu_statuses := ARRAY[]::dish_status[];
        FOR j IN 1..5 LOOP
            v_price := (1 + FLOOR(RANDOM()*999900))::NUMERIC / 100;
            v_dish_status := v_dish_statuses[1 + FLOOR(RANDOM()*CARDINALITY(v_dish_statuses))::INT];
            IF j=1 AND v_restaurant_status='активен' THEN
                v_dish_status := v_dish_statuses[ARRAY_POSITION(v_dish_statuses, 'доступно'::dish_status)];
            END IF;
            INSERT INTO product (
                product_name, product_category_id, restaurant_id, price, photo_url,
                rating, status, description
            )
            VALUES (
                LEFT(REPEAT(MD5(RANDOM()::TEXT), 8), 1 + FLOOR(RANDOM()*255)::INT),
                v_categories[1 + FLOOR(RANDOM()*value)::INT],
                v_restaurant_id, v_price,
                CASE WHEN RANDOM()<0.5 THEN NULL ELSE 'https://cdn.foodexpress.ru/img/' || MD5(RANDOM()::TEXT) || '.jpg' END,
                NULL, v_dish_status,
                LEFT(REPEAT(MD5(RANDOM()::TEXT), 16), 1 + FLOOR(RANDOM()*512)::INT)
            )
            RETURNING product_id INTO v_id;
            v_menu := ARRAY_APPEND(v_menu, v_id);
            v_prices := ARRAY_APPEND(v_prices, v_price);
            v_menu_statuses := ARRAY_APPEND(v_menu_statuses, v_dish_status);
            v_products := ARRAY_APPEND(v_products, v_id);
        END LOOP;

        v_order_ids := ARRAY[]::UUID[];
        v_created_times := ARRAY[]::TIMESTAMP[];
        v_totals := ARRAY[]::NUMERIC[];
        v_paid := ARRAY[FALSE,FALSE,FALSE,FALSE,FALSE];
        v_payment_targets := ARRAY[]::INT[];
        v_payment_states := ARRAY[]::payment_status[];

        FOR n IN 1..5 LOOP
            v_client_idx := 1 + ((r-1+n-1+v_offset) % value);
            v_client_id := v_clients[v_client_idx];

            IF n<=2 THEN
                v_status := v_order_statuses[ARRAY_POSITION(v_order_statuses,'доставлен'::order_status)];
            ELSIF n=3 THEN
                v_status := v_open_statuses[1 + FLOOR(RANDOM()*CARDINALITY(v_open_statuses))::INT];
            ELSE
                v_status := v_order_statuses[1 + FLOOR(RANDOM()*CARDINALITY(v_order_statuses))::INT];
            END IF;

            IF v_restaurant_status='неактивен' AND v_status IN ('создан','готовится','в_доставке') THEN
                v_status := v_order_statuses[ARRAY_POSITION(v_order_statuses,'отменён'::order_status)];
            END IF;

            IF v_status IN ('создан','готовится','в_доставке') THEN
                v_courier_idx := v_active[1 + FLOOR(RANDOM()*CARDINALITY(v_active))::INT];
                SELECT ARRAY_AGG(k) INTO v_positions FROM generate_series(1,5) AS g(k)
                WHERE v_menu_statuses[k]='доступно';
            ELSE
                v_courier_idx := 1 + FLOOR(RANDOM()*value)::INT;
                v_positions := ARRAY[1,2,3,4,5];
            END IF;
            v_latest := LEAST(v_now, COALESCE(v_dismissals[v_courier_idx]::TIMESTAMP + INTERVAL '1 day',v_now))
                        - INTERVAL '2 hours';
            v_created := GREATEST(v_start,v_hires[v_courier_idx]::TIMESTAMP)
                + RANDOM() * (v_latest - GREATEST(v_start,v_hires[v_courier_idx]::TIMESTAMP));
            v_delivery := CASE WHEN v_status='доставлен'
                THEN v_created+(30+FLOOR(RANDOM()*31)::INT)*INTERVAL '1 minute' END;

            FOR j IN REVERSE CARDINALITY(v_positions)..2 LOOP
                v_idx := 1+FLOOR(RANDOM()*j)::INT;
                v_swap := v_positions[j];
                v_positions[j] := v_positions[v_idx];
                v_positions[v_idx] := v_swap;
            END LOOP;
            v_count := 1+FLOOR(RANDOM()*CARDINALITY(v_positions))::INT;
            v_quantities := ARRAY[]::NUMERIC[];
            v_amount := 0;
            FOR j IN 1..v_count LOOP
                v_quantities := ARRAY_APPEND(v_quantities, (1+FLOOR(RANDOM()*8)::INT)/2.0);
                v_amount := v_amount+v_prices[v_positions[j]]*v_quantities[j];
            END LOOP;
            IF v_amount<909.10 THEN
                v_extra := CEIL((909.10-v_amount)/v_prices[v_positions[1]]);
                v_quantities[1] := v_quantities[1]+v_extra;
                v_amount := v_amount+v_prices[v_positions[1]]*v_extra;
            END IF;

            INSERT INTO orders (
                courier_id, client_id, address_id, restaurant_id, order_timestamp,
                delivery_timestamp, order_amount, status, pay_status, description
            )
            VALUES (
                v_couriers[v_courier_idx], v_client_id,
                v_addresses[value+(v_client_idx-1)*4+((n-1)%4)+1],
                v_restaurant_id, v_created, v_delivery, ROUND(v_amount,2),
                v_status, 'ожидает',
                LEFT(REPEAT(MD5(RANDOM()::TEXT),16),1+FLOOR(RANDOM()*512)::INT)
            )
            RETURNING order_id,total_amount INTO v_order_id,v_total;
            v_order_ids := ARRAY_APPEND(v_order_ids,v_order_id);
            v_created_times := ARRAY_APPEND(v_created_times,v_created);
            v_totals := ARRAY_APPEND(v_totals,v_total);

            INSERT INTO order_structure (order_id, product_id, quantity)
            SELECT v_order_id, v_menu[v_positions[k]], v_quantities[k]
            FROM generate_series(1,v_count) AS g(k);

            IF v_status='доставлен' THEN
                v_payment_targets := ARRAY_APPEND(v_payment_targets,n);
                v_payment_states := ARRAY_APPEND(v_payment_states,
                    v_payment_statuses[ARRAY_POSITION(v_payment_statuses,'успех'::payment_status)]);
                v_paid[n] := TRUE;
            END IF;

            IF n<=2 THEN
                v_review_types := v_entity_types;
                FOR j IN REVERSE CARDINALITY(v_review_types)..2 LOOP
                    v_idx := 1+FLOOR(RANDOM()*j)::INT;
                    v_kind_swap := v_review_types[j];
                    v_review_types[j] := v_review_types[v_idx];
                    v_review_types[v_idx] := v_kind_swap;
                END LOOP;
                FOR j IN 1..(CASE WHEN n=1 THEN 3 ELSE 2 END) LOOP
                    v_kind := v_review_types[j];
                    CASE v_kind
                        WHEN 'блюдо' THEN v_target := v_menu[v_positions[1+FLOOR(RANDOM()*v_count)::INT]];
                        WHEN 'ресторан' THEN v_target := v_restaurant_id;
                        WHEN 'заказ' THEN v_target := v_order_id;
                    END CASE;
                    INSERT INTO review (client_id, order_id, review_timestamp, entity_type,
                                        entity_id, description, photo_url, rating)
                    VALUES (
                        v_client_id,v_order_id,v_delivery+RANDOM()*(v_now-v_delivery),v_kind,v_target,
                        LEFT(REPEAT(MD5(RANDOM()::TEXT),16),1+FLOOR(RANDOM()*512)::INT),
                        CASE WHEN RANDOM()<0.5 THEN NULL ELSE 'https://cdn.foodexpress.ru/img/' || MD5(RANDOM()::TEXT) || '.jpg' END,
                        1+FLOOR(RANDOM()*5)::INT
                    );
                END LOOP;
            END IF;
        END LOOP;

        v_attempt_count := CARDINALITY(v_payment_targets);
        FOR j IN 1..(5-v_attempt_count) LOOP
            v_target_idx := 1 + FLOOR(RANDOM()*5)::INT;
            IF j=1 OR v_paid[v_target_idx] THEN
                v_payment_state := v_failed_statuses[1+FLOOR(RANDOM()*CARDINALITY(v_failed_statuses))::INT];
            ELSE
                v_payment_state := v_payment_statuses[1+FLOOR(RANDOM()*CARDINALITY(v_payment_statuses))::INT];
            END IF;
            IF v_payment_state='успех' THEN v_paid[v_target_idx] := TRUE; END IF;
            v_payment_targets := ARRAY_APPEND(v_payment_targets,v_target_idx);
            v_payment_states := ARRAY_APPEND(v_payment_states,v_payment_state);
        END LOOP;

        FOR j IN 1..5 LOOP
            v_target_idx := v_payment_targets[j];
            v_payment_state := v_payment_states[j];
            LOOP
                INSERT INTO payment (order_id,payment_type,amount,status,transaction_id,transaction_timestamp)
                VALUES (
                    v_order_ids[v_target_idx],
                    v_payment_types[1+FLOOR(RANDOM()*CARDINALITY(v_payment_types))::INT],
                    v_totals[v_target_idx],v_payment_state,
                    LEFT(REPEAT(MD5(RANDOM()::TEXT),8),1+FLOOR(RANDOM()*255)::INT),
                    v_created_times[v_target_idx] + CASE WHEN v_payment_state='успех'
                        THEN INTERVAL '10 minutes' ELSE RANDOM()*INTERVAL '9 minutes' END
                )
                ON CONFLICT (transaction_id) DO NOTHING
                RETURNING payment_id INTO v_id;
                EXIT WHEN FOUND;
            END LOOP;
        END LOOP;

        UPDATE orders o
        SET pay_status = (
            SELECT CASE WHEN BOOL_OR(p.status='успех') THEN 'оплачен'
                        WHEN BOOL_OR(p.status='в_обработке') OR COUNT(*)=0 THEN 'ожидает'
                        ELSE 'ошибка' END::order_pay_status
            FROM payment p WHERE p.order_id=o.order_id
        )
        WHERE o.order_id=ANY(v_order_ids);
    END LOOP;

    UPDATE product p SET rating = a.rating
    FROM (
        SELECT entity_id,ROUND(AVG(rating),2) AS rating
        FROM review WHERE entity_type='блюдо' AND entity_id=ANY(v_products)
        GROUP BY entity_id
    ) a WHERE p.product_id=a.entity_id;
    UPDATE restaurant r SET rating = a.rating
    FROM (
        SELECT entity_id,ROUND(AVG(rating),2) AS rating
        FROM review WHERE entity_type='ресторан' AND entity_id=ANY(v_restaurants)
        GROUP BY entity_id
    ) a WHERE r.restaurant_id=a.entity_id;

    WITH months AS (
        SELECT m::DATE AS month_start
        FROM generate_series(
            DATE_TRUNC('month', CURRENT_DATE - INTERVAL '5 months'),
            DATE_TRUNC('month', CURRENT_DATE),
            INTERVAL '1 month'
        ) AS g(m)
    ),
    order_stats AS (
        SELECT courier_id,
               DATE_TRUNC('month', order_timestamp)::DATE AS month_start,
               COUNT(*) AS deliveries,
               SUM(commission) AS commission_sum
        FROM orders
        WHERE status = 'доставлен'
          AND courier_id = ANY(v_couriers)
        GROUP BY courier_id, DATE_TRUNC('month', order_timestamp)::DATE
    ),
    monthly AS (
        SELECT c.courier_id, m.month_start,
               COALESCE(s.deliveries, 0) AS deliveries,
               COALESCE(s.commission_sum, 0) AS commission_sum
        FROM UNNEST(v_couriers) AS c(courier_id)
        CROSS JOIN months m
        LEFT JOIN order_stats s ON s.courier_id = c.courier_id
                               AND s.month_start = m.month_start
    ),
    history AS (
        SELECT *,
               LAG(deliveries, 1, 0::BIGINT) OVER (
                   PARTITION BY courier_id ORDER BY month_start
               ) AS previous_deliveries
        FROM monthly
    ),
    calculated AS MATERIALIZED (
        SELECT *,
               CASE
                   WHEN previous_deliveries <= 150 THEN 0.1
                   WHEN previous_deliveries <= 250 THEN 0.2
                   WHEN previous_deliveries <= 500 THEN 0.3
                   ELSE 0.5
               END AS coefficient_used,
               CASE
                   WHEN deliveries <= 150 THEN 0.1
                   WHEN deliveries <= 250 THEN 0.2
                   WHEN deliveries <= 500 THEN 0.3
                   ELSE 0.5
               END AS next_coefficient
        FROM history
    ),
    payments_created AS (
        INSERT INTO courier_pay (year, month, courier_id, amount, coefficient_used)
        SELECT EXTRACT(YEAR FROM month_start)::INT,
               EXTRACT(MONTH FROM month_start)::INT,
               courier_id, ROUND(commission_sum * coefficient_used, 2), coefficient_used
        FROM calculated
        RETURNING courier_id, year, month
    )
    UPDATE courier c
    SET coefficient = CASE WHEN c.status = 'уволен' THEN s.coefficient_used ELSE s.next_coefficient END
    FROM calculated s
    JOIN payments_created p ON p.courier_id = s.courier_id
                           AND p.year = EXTRACT(YEAR FROM s.month_start)
                           AND p.month = EXTRACT(MONTH FROM s.month_start)
    WHERE c.courier_id = s.courier_id
      AND s.month_start = DATE_TRUNC('month', CURRENT_DATE)::DATE;
END;
$$;
