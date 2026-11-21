CREATE TRIGGER trg_order_structures_validate_restaurant
BEFORE INSERT OR UPDATE OF order_id, product_id ON order_structure
FOR EACH ROW
EXECUTE FUNCTION tf_order_structures_validate_restaurant();

CREATE TRIGGER trg_product_validate_restaurant
BEFORE UPDATE OF restaurant_id ON product
FOR EACH ROW
EXECUTE FUNCTION tf_product_validate_restaurant();

CREATE TRIGGER trg_order_validate_restaurant
BEFORE UPDATE OF restaurant_id ON orders
FOR EACH ROW
EXECUTE FUNCTION tf_order_validate_restaurant();

CREATE OR REPLACE TRIGGER trg_payments_update_order_pay_status
AFTER INSERT OR UPDATE OF status, order_id OR DELETE ON payment
FOR EACH ROW
EXECUTE FUNCTION tf_payment_update_order_pay_status();

CREATE OR REPLACE TRIGGER trg_rating_change
AFTER INSERT OR UPDATE OR DELETE ON review
FOR EACH ROW
EXECUTE FUNCTION rating_change();

CREATE TRIGGER trg_order_structure_snapshot_price
BEFORE INSERT OR UPDATE OF product_id
ON order_structure
FOR EACH ROW
EXECUTE FUNCTION tf_order_structure_snapshot_price();

CREATE CONSTRAINT TRIGGER trg_orders_validate_composition
AFTER INSERT OR UPDATE OF order_amount
ON orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_order_validate_composition();

CREATE CONSTRAINT TRIGGER trg_order_structure_validate_composition
AFTER INSERT OR UPDATE OR DELETE
ON order_structure
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_order_validate_composition();

CREATE CONSTRAINT TRIGGER trg_payment_validate_amount
AFTER INSERT OR UPDATE OR DELETE ON payment
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_payment_validate_amount();

CREATE CONSTRAINT TRIGGER trg_payment_amount_validate
AFTER INSERT OR UPDATE OR DELETE ON payment_amount
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_payment_validate_amount();

CREATE CONSTRAINT TRIGGER trg_orders_validate_amount
AFTER UPDATE OF order_amount ON orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_orders_validate_amount();

CREATE TRIGGER trg_reviews_validate_entity
BEFORE INSERT OR UPDATE OF order_id, entity_id, entity_type
ON review
FOR EACH ROW
EXECUTE FUNCTION tf_review_validate_entity();

CREATE CONSTRAINT TRIGGER trg_review_validate_author
AFTER INSERT OR UPDATE OR DELETE ON review
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_review_validate_author();

CREATE CONSTRAINT TRIGGER trg_review_author_validate
AFTER INSERT OR UPDATE OR DELETE ON review_author
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_review_validate_author();

CREATE CONSTRAINT TRIGGER trg_orders_validate_review_links
AFTER UPDATE OF client_id, restaurant_id ON orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_orders_validate_review_links();

CREATE CONSTRAINT TRIGGER trg_order_structure_validate_reviews
AFTER DELETE OR UPDATE OF order_id, product_id
ON order_structure
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_order_structure_validate_reviews();

CREATE CONSTRAINT TRIGGER trg_orders_validate_pay_status
AFTER INSERT OR UPDATE OF pay_status ON orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION tf_orders_validate_pay_status();