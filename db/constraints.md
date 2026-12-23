Схема: `sorokin_food`.

Таблица заказов названа `orders` вместо `order`, так как `ORDER` является ключевым словом PostgreSQL (BR-13.1).

## Enum-типы

| Тип | Значения | BR |
|---|---|---|
| `restaurant_status` | `активен`, `неактивен` | BR-4.3 |
| `dish_status` | `доступно`, `нет_в_наличии`, `архив` | BR-5.5 |
| `courier_status` | `свободен`, `занят`, `на_доставке`, `уволен` | BR-6.2 |
| `order_status` | `создан`, `готовится`, `в_доставке`, `доставлен`, `отменён` | BR-7.7 |
| `order_pay_status` | `ожидает`, `оплачен`, `ошибка` | BR-7.9 |
| `payment_status` | `успех`, `ошибка`, `в_обработке` | BR-8.2 |
| `payment_type` | `карта`, `наличные`, `безнал` | BR-8.2 |
| `entity_type` | `блюдо`, `ресторан`, `заказ` | BR-9.1 |

## Ловушки

### 1. Таблица `payment`

В `payment` добавлены `payment_type`, `amount`, `status`, `transaction_id`, `transaction_timestamp` — BR-8.2. Они нужны для хранения типа, суммы, результата, идентификатора и времени каждой попытки оплаты.

Тип оплаты хранится в `payment`, а не в `orders`, так как у одного заказа могут быть попытки оплаты разными способами (BR-8.6).

`transaction_id` имеет тип `VARCHAR(255)` и ограничение `UNIQUE`, поскольку является уникальным внешним идентификатором транзакции (BR-8.3).

Составной FK `(order_id, amount)` → `orders(order_id, total_amount)` обеспечивает равенство суммы оплаты итоговой сумме заказа (BR-8.4).

Для `payment` создан уникальный индекс с условием `WHERE status = 'успех'`. Он допускает несколько попыток оплаты заказа, но не более одной успешной (BR-8.1).

Агрегированный статус оплаты пересчитывается функцией `payment_change()`:

- `оплачен` — есть успешная попытка;
- `ожидает` — нет попыток или есть попытки в обработке при отсутствии успешных;
- `ошибка` — все попытки завершились ошибкой.

Это соответствует BR-8.7.

### 2. Адрес доставки

В `orders` используется составной FK `(client_id, address_id)` → `client_address(client_id, address_id)` — BR-7.4. Он разрешает доставку только по адресу, привязанному к клиенту заказа.

В `restaurant` используется `address_id NOT NULL UNIQUE`, поскольку каждый ресторан имеет один адрес, который не может принадлежать другому ресторану (BR-3.3).

### 3. Блюда одного ресторана

Функция `validate_order_item()` проверяет, что `product.restaurant_id` совпадает с `orders.restaurant_id` для каждого блюда в `order_structure` (BR-7.3).

Функция `validate_restaurant_change()` проверяет сохранение этой связи при изменении ресторана заказа или блюда.

### 4. Состав и сумма заказа

В `order_structure` используется составной PK `(order_id, product_id)`, исключающий повторное добавление одного блюда в заказ (BR-7.16).

`quantity` хранит положительное количество блюда и допускает дробные значения (BR-7.15).

`order_amount` хранит стоимость блюд на момент оформления заказа. Комиссия и итоговая сумма рассчитываются автоматически (BR-7.10).

В `insert_test_data()` сумма заказа рассчитывается по ценам и количеству сгенерированных позиций.

### 5. Отзывы

В `review` используются `entity_type` и `entity_id`, так как отзыв может относиться к блюду, ресторану или заказу (BR-9.1). Обычный FK на `entity_id` не используется, поскольку поле может ссылаться на разные таблицы.

Автор хранится в `review.client_id`. Составной FK `(order_id, client_id)` → `orders(order_id, client_id)` обеспечивает соответствие автора клиенту заказа (BR-9.2).

Функция `validate_review_target()` проверяет принадлежность блюда или ресторана заказу.

Для отзыва на заказ используется ограничение `CHECK`, проверяющее совпадение `entity_id` и `order_id`.

## CHECK-ограничения

| Таблица | Столбец | Условие | BR | Обоснование |
|---|---|---|---|---|
| `client` | `password` | `password ~ '^[0-9a-f]{32}$'` | BR-2.3 | Пароль соответствует формату MD5. |
| `restaurant` | `work_start`, `work_end` | `work_end > work_start` | BR-4.4 | Ресторан закрывается позже, чем открывается. |
| `restaurant` | `rating` | `rating BETWEEN 0 AND 5` | BR-4.2 | Рейтинг от 0 до 5. |
| `product` | `price` | `price BETWEEN 0 AND 9999` | BR-5.3, BR-11.6 | Цена неотрицательна и не превышает 9999 рублей. |
| `product` | `rating` | `rating BETWEEN 0 AND 5` | BR-5.4 | Рейтинг от 0 до 5. |
| `courier` | `coefficient` | `coefficient BETWEEN 0.1 AND 0.5` | BR-6.4 | Коэффициент от 0.1 до 0.5. |
| `courier` | `status`, `dismissal_date` | `status <> 'уволен' OR dismissal_date IS NOT NULL` | BR-6.3 | У уволенного курьера должна быть дата увольнения. |
| `courier` | `hire_date`, `dismissal_date` | `dismissal_date >= hire_date` | BR-6.1 | Дата увольнения не может быть раньше найма. |
| `courier_pay` | `month` | `month BETWEEN 1 AND 12` | BR-10.2 | Зарплата рассчитывается по календарным месяцам. |
| `courier_pay` | `amount` | `amount >= 0 AND amount <> 'NaN'::NUMERIC` | BR-10.4 | Зарплата является неотрицательным числом. |
| `courier_pay` | `coefficient_used` | `coefficient_used BETWEEN 0.1 AND 0.5` | BR-6.4, BR-10.2 | Сохраняется допустимый коэффициент расчёта. |
| `orders` | `delivery_timestamp`, `order_timestamp` | `delivery_timestamp >= order_timestamp` | BR-7.13 | Доставка не может завершиться раньше создания заказа. |
| `orders` | `status`, `delivery_timestamp` | `status <> 'доставлен' OR delivery_timestamp IS NOT NULL` | BR-7.12 | У доставленного заказа должно быть время доставки. |
| `orders` | `status`, `courier_id` | `status NOT IN ('в_доставке', 'доставлен') OR courier_id IS NOT NULL` | BR-7.5 | При доставке должен быть назначен курьер. |
| `orders` | `order_amount` | `order_amount <> 'NaN'::NUMERIC` | BR-7.10 | Стоимость заказа должна быть числом. |
| `orders` | `total_amount` | `total_amount >= 1000` | BR-7.11 | Общая сумма заказа не менее 1000 рублей. |
| `order_structure` | `quantity` | `quantity > 0 AND quantity < 'Infinity'::NUMERIC` | BR-7.15 | Количество положительное, конечное, в том числе дробное. |
| `review` | `rating` | `rating BETWEEN 1 AND 5` | BR-9.4 | Оценка в отзыве от 1 до 5. |
| `review` | `entity_type`, `entity_id`, `order_id` | `entity_type <> 'заказ' OR entity_id = order_id` | BR-9.2 | Отзыв на заказ относится к указанному заказу. |

## UNIQUE-ограничения

| Таблица | Столбцы | BR | Обоснование |
|---|---|---|---|
| `address` | `(street, house_number, apartment_office) NULLS NOT DISTINCT` | BR-3.2–3.4 | Один физический адрес хранится один раз. |
| `client` | `login` | BR-2.2 | Логин клиента уникален. |
| `client` | `phone_number` | BR-2.2 | Телефон клиента уникален. |
| `restaurant` | `address_id` | BR-3.3 | Два ресторана не могут иметь один адрес. |
| `orders` | `(order_id, client_id)` | BR-9.2 | Необходимо для составного FK автора отзыва. |
| `orders` | `(order_id, total_amount)` | BR-8.4 | Необходимо для составного FK суммы оплаты. |
| `payment` | `transaction_id` | BR-8.3 | Идентификатор транзакции уникален. |
| `payment` | `order_id WHERE status = 'успех'` | BR-8.1 | У заказа не может быть двух успешных оплат. |
| `review` | `(order_id, entity_id, entity_type)` | BR-9.5 | На один объект в рамках заказа можно оставить один отзыв. |
| `client_address` | `(client_id, address_id)` — PK | BR-2.5 | Один адрес нельзя дважды привязать к клиенту. |
| `order_structure` | `(order_id, product_id)` — PK | BR-7.16 | Блюдо не может повторяться в одном заказе. |
| `courier_pay` | `(year, month, courier_id)` — PK | BR-10.3 | Одна запись о зарплате курьера за месяц. |

## FK-ограничения

| Таблица | Столбцы | → Таблица | BR | Обоснование |
|---|---|---|---|---|
| `client_address` | `client_id` | `client(client_id)` | BR-2.4 | Адрес привязан к существующему клиенту. |
| `client_address` | `address_id` | `address(address_id)` | BR-2.4 | Клиенту привязывается существующий адрес. |
| `restaurant` | `address_id` | `address(address_id)` | BR-3.3 | Ресторан ссылается на существующий адрес. |
| `product` | `product_category_id` | `product_category(product_category_id)` | BR-5.1 | Блюдо принадлежит существующей категории. |
| `product` | `restaurant_id` | `restaurant(restaurant_id)` | BR-5.1 | Блюдо принадлежит существующему ресторану. |
| `courier_pay` | `courier_id` | `courier(courier_id)` | BR-10.2 | Выплата относится к существующему курьеру. |
| `orders` | `courier_id` | `courier(courier_id)` | BR-7.5 | При назначении курьера указывается существующий курьер. |
| `orders` | `client_id` | `client(client_id)` | BR-7.1 | Заказ оформляет существующий клиент. |
| `orders` | `address_id` | `address(address_id)` | BR-7.4 | Адрес доставки существует. |
| `orders` | `restaurant_id` | `restaurant(restaurant_id)` | BR-7.2 | Заказ относится к существующему ресторану. |
| `orders` | `(client_id, address_id)` | `client_address(client_id, address_id)` | BR-7.4 | Адрес доставки принадлежит клиенту заказа. |
| `payment` | `(order_id, amount)` | `orders(order_id, total_amount)` | BR-8.1, BR-8.4 | Оплата относится к существующему заказу и соответствует его итоговой сумме. |
| `order_structure` | `order_id` | `orders(order_id)` | BR-7.14 | Позиция относится к существующему заказу. |
| `order_structure` | `product_id` | `product(product_id)` | BR-7.14 | В позиции указано существующее блюдо. |
| `review` | `client_id` | `client(client_id)` | BR-9.2 | Автором отзыва является существующий клиент. |
| `review` | `(order_id, client_id)` | `orders(order_id, client_id)` | BR-9.2 | Автор отзыва совпадает с клиентом заказа. |

## NOT NULL

| Таблица | Столбцы | BR | Обоснование |
|---|---|---|---|
| `address` | `street`, `house_number` | BR-3.1 | Для адреса нужны улица и номер дома. |
| `client` | `login`, `password`, `phone_number` | BR-2.1 | Эти данные нужны для регистрации. |
| `client_address` | `client_id`, `address_id` | BR-2.4 | Связь содержит клиента и адрес. |
| `restaurant` | `restaurant_name`, `address_id`, `description`, `inn`, `ogrn`, `checking_account` | BR-3.3, BR-4.1, BR-4.5 | Основные данные ресторана обязательны. |
| `restaurant` | `work_start`, `work_end`, `status` | BR-4.3, BR-4.4 | Нужны график работы и статус. |
| `product_category` | `product_category_name` | BR-5.7 | Название категории обязательно. |
| `product` | `product_name`, `price`, `product_category_id`, `restaurant_id`, `description`, `status` | BR-5.1, BR-5.2 | Основные данные блюда обязательны. |
| `courier` | `last_name`, `first_name`, `middle_name`, `phone_number`, `status`, `hire_date`, `coefficient` | BR-6.1 | Основные данные курьера обязательны. |
| `courier_pay` | `year`, `month`, `courier_id`, `amount`, `coefficient_used` | BR-10.2 | Обязательные данные выплаты. |
| `orders` | `client_id`, `address_id`, `restaurant_id`, `order_timestamp`, `order_amount`, `commission`, `total_amount`, `status`, `pay_status`, `description` | BR-7.1–7.10, BR-11.3 | Основные данные заказа обязательны. |
| `order_structure` | `order_id`, `product_id`, `quantity` | BR-7.14, BR-7.15 | Позиция содержит заказ, блюдо и количество. |
| `payment` | `order_id`, `payment_type`, `amount`, `status`, `transaction_id`, `transaction_timestamp` | BR-8.1, BR-8.2 | Обязательные данные каждой попытки оплаты. |
| `review` | `client_id`, `order_id`, `review_timestamp`, `entity_id`, `entity_type`, `description`, `rating` | BR-9.1–9.4 | Отзыв содержит автора, заказ, объект, дату, текст и оценку. |

## NULL

| Таблица | Столбец | BR | Почему NULL |
|---|---|---|---|
| `address` | `apartment_office` | BR-3.2 | Квартира или офис есть не у каждого адреса. |
| `courier` | `dismissal_date` | BR-6.3 | У работающего курьера нет даты увольнения. |
| `orders` | `courier_id` | BR-7.5 | При оформлении заказа курьер ещё может быть не назначен. |
| `orders` | `delivery_timestamp` | BR-7.12 | Доставка ещё может быть не завершена. |
| `product` | `photo_url` | BR-5.6 | Фотография необязательна. |
| `review` | `photo_url` | BR-9.3 | Фото к отзыву необязательно. |
| `product` | `rating` | BR-9.7 | Без отзывов рейтинг равен `NULL`. |
| `restaurant` | `rating` | BR-9.7 | Без отзывов рейтинг равен `NULL`. |

## DEFAULT и GENERATED

| Таблица | Столбец | Что | Обоснование |
|---|---|---|---|
| `address`, `client`, `restaurant`, `courier`, `product_category`, `product`, `orders`, `payment`, `review` | Соответствующий `*_id` | `DEFAULT exts.uuid_generate_v4()` | BR-11.1: UUID создаются на сервере. |
| `courier` | `coefficient` | `DEFAULT 0.1` | BR-6.5: начальный коэффициент курьера — 0.1. |
| `orders` | `pay_status` | `DEFAULT 'ожидает'` | BR-8.7: заказ ожидает оплаты. |
| `orders` | `commission` | `GENERATED ALWAYS AS (ROUND(order_amount * 0.10, 2)) STORED` | BR-1.4, BR-7.10: комиссия составляет 10% от суммы заказа. |
| `orders` | `total_amount` | `GENERATED ALWAYS AS (order_amount + ROUND(order_amount * 0.10, 2)) STORED` | BR-1.5, BR-7.10: общая сумма включает стоимость блюд и комиссию. |

## Нормализация (3НФ)

Схема разделена на отдельные сущности: клиенты, адреса, рестораны, курьеры, категории блюд, блюда, заказы, оплаты и отзывы.

В таблицах связей используются составные первичные ключи. Связь клиентов с адресами реализована по модели M:N через `client_address`, связь заказов с блюдами — через `order_structure`.

Связь ресторана с адресом реализована через внешний ключ с ограничениями `NOT NULL` и `UNIQUE`.

Составной атрибут ФИО курьера разделён на фамилию, имя и отчество (`last_name`, `first_name`, `middle_name`). Реквизиты ресторана разделены на `inn`, `ogrn` и `checking_account`.

Сумма платежа хранится в `payment.amount` по BR-8.2. Автор отзыва хранится в `review.client_id` согласно ERD и BR-9.2.

Зависимости `order_id → amount` и `order_id → client_id` контролируются составными внешними ключами. Отдельные таблицы с отношением 1:1 для этих атрибутов не используются.

`orders.commission` и `orders.total_amount` рассчитываются через `GENERATED`, поэтому вручную их изменить нельзя (BR-7.10).

Рейтинги `product` и `restaurant` хранятся как агрегированные значения и автоматически пересчитываются функцией `rating_change()` (BR-9.6, BR-9.7).

## Выбор параметров (BR-11.6)

| Атрибут | Тип | Обоснование |
|---|---|---|
| `product.price` | `NUMERIC(6,2)` | Четыре целых и два дробных разряда. Цена ограничена 9999 рублями. |
| `orders.order_amount` | `NUMERIC(12,2)` | Десять целых и два дробных разряда. |
| `orders.commission` | `NUMERIC(12,2)` | Денежная сумма комиссии. |
| `orders.total_amount` | `NUMERIC(13,2)` | Дополнительный разряд для суммы с комиссией. |
| `payment.amount` | `NUMERIC(13,2)` | Соответствует типу общей суммы заказа. |
| `courier_pay.amount` | `NUMERIC(18,2)` | Выплата рассчитывается по нескольким заказам. |
| `order_structure.quantity` | `NUMERIC` | Допускает дробные значения. |
| `rating` | `NUMERIC(3,2)` | Рейтинг с точностью до двух дробных разрядов. |
| `coefficient`, `coefficient_used` | `NUMERIC(1,1)` | Коэффициент от 0.1 до 0.5. |
| `phone_number` | `VARCHAR(12)` | Символ `+`, код `7` и десять цифр. |
| `password` | `VARCHAR(32)` | Длина MD5-хэша. |
| `transaction_id` | `VARCHAR(255)` | Внешний идентификатор финансовой транзакции. |

## Триггеры

| Функция | BR | Назначение |
|---|---|---|
| `rating_change()` | BR-9.6, BR-9.7 | Пересчитывает рейтинг блюда или ресторана при добавлении, изменении или удалении отзыва. |
| `payment_change()` | BR-8.7 | Пересчитывает агрегированный статус оплаты при изменении попыток оплаты. |
| `validate_review_target()` | BR-9.2 | Проверяет принадлежность объекта отзыва заказу. |
| `validate_order_item()` | BR-7.3, BR-9.2 | Проверяет ресторан блюда и запрещает удаление или перенос позиции, на которую оставлен отзыв. |
| `validate_restaurant_change()` | BR-7.3, BR-9.2 | Проверяет согласованность позиций и отзывов при изменении ресторана заказа или блюда. |

Дополнительные триггеры используются для проверки межтабличных связей, которые невозможно выразить обычным ограничением `CHECK`.

При изменении отзыва рейтинг одного объекта пересчитывается один раз. При смене объекта пересчитываются рейтинги старого и нового объектов.


При вызове `insert_test_data()` параметр `sorokin_food.generating` позволяет пропустить автоматический пересчёт рейтингов и статусов оплаты, поскольку генератор рассчитывает их самостоятельно согласно разделу 10 `samples/all_examples.sql`.