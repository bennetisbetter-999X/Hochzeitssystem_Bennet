-- Erst im richtigen ESX-Schema ausführen. Neue Items werden ergänzt.
-- Bei bestehenden Items werden nur die drei Anzeigenamen aktualisiert.
INSERT INTO items (name, label, weight, rare, can_remove) VALUES
('rw_ring_silver', 'Eheringe (Silber)', 1, 0, 1),
('rw_ring_gold', 'Eheringe (Gold)', 1, 0, 1),
('rw_ring_rose', 'Eheringe (Rosé)', 1, 0, 1)
ON DUPLICATE KEY UPDATE label = VALUES(label);
