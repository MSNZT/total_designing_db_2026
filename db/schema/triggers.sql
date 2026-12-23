CREATE TRIGGER trg_rating_change
AFTER INSERT OR UPDATE OF entity_id, entity_type, rating OR DELETE ON review
FOR EACH ROW
WHEN (current_setting('sorokin_food.generating', TRUE) IS DISTINCT FROM 'on')
EXECUTE FUNCTION rating_change();

CREATE TRIGGER trg_payment_change
AFTER INSERT OR UPDATE OF order_id, status OR DELETE ON payment
FOR EACH ROW
WHEN (current_setting('sorokin_food.generating', TRUE) IS DISTINCT FROM 'on')
EXECUTE FUNCTION payment_change();

CREATE TRIGGER trg_validate_review_target
BEFORE INSERT OR UPDATE OF order_id, entity_id, entity_type ON review
FOR EACH ROW EXECUTE FUNCTION validate_review_target();

CREATE TRIGGER trg_validate_order_item
BEFORE INSERT OR UPDATE OF order_id, product_id OR DELETE ON order_structure
FOR EACH ROW EXECUTE FUNCTION validate_order_item();

CREATE TRIGGER trg_validate_order_restaurant
BEFORE UPDATE OF restaurant_id ON orders
FOR EACH ROW EXECUTE FUNCTION validate_restaurant_change();

CREATE TRIGGER trg_validate_product_restaurant
BEFORE UPDATE OF restaurant_id ON product
FOR EACH ROW EXECUTE FUNCTION validate_restaurant_change();
