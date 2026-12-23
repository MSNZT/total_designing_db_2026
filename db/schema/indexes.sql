CREATE UNIQUE INDEX idx_payment_success_status ON payment (order_id) 
WHERE status = 'успех';

CREATE INDEX idx_review_entity ON review (entity_type, entity_id);

CREATE INDEX idx_payment_order ON payment (order_id);
