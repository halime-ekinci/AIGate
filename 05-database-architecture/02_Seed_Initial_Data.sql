-- AIGate Baslangic Verileri (Seed Data - SQL Server / T-SQL)
-- Kapsam: Faz 1 (Butce Rezervasyon/Kesinlestirme/Iade, Merkezi Izlenebilirlik)
-- Kapsam: Faz 2 (40/60 Hibrit Yonetisim, Politika Versiyonlama, Tavsiye Motoru)

INSERT INTO departments (department_id, department_name, monthly_budget_limit, available_budget, soft_alert_threshold_pct)
VALUES
    ('DEPT-IK-01', 'Insan Kaynaklari', 5000.0000, 4250.0000, 80),
    ('DEPT-URUN-02', 'Urun ve Teknoloji', 12000.0000, 10800.0000, 80),
    ('DEPT-GUV-03', 'Bilgi Guvenligi ve Uyum', 4000.0000, 3900.0000, 85);

INSERT INTO policies (policy_id, department_id, template_name, hard_guardrails_locked, owner_role, active_version_id)
VALUES
    ('POL-IK-01', 'DEPT-IK-01', 'Standart Kurumsal', 1, 'FIN_MGR', 'PV-IK-001'),
    ('POL-URUN-02', 'DEPT-URUN-02', 'Maliyet Odakli', 1, 'FIN_MGR', 'PV-URUN-001'),
    ('POL-GUV-03', 'DEPT-GUV-03', 'Yuksek Guvenlik', 1, 'SEC_ADMIN', 'PV-GUV-001');

INSERT INTO policy_versions (policy_version_id, policy_id, target_use_case, routing_model, simulated_cost_delta_pct, approved_by_role)
VALUES
    ('PV-IK-001', 'POL-IK-01', 'document_summary', 'gpt-4o-mini', 0.00, 'FIN_MGR'),
    ('PV-URUN-001', 'POL-URUN-02', 'code_review', 'gpt-4o-mini', -18.50, 'FIN_MGR'),
    ('PV-GUV-001', 'POL-GUV-03', 'policy_audit', 'gpt-4o', 12.00, 'SEC_ADMIN');

-- Not: request_traces icinde ham prompt verisi yoktur; yalnizca sayisal token metrikleri tutulur.
-- budget_reservations FK bagimliligi nedeniyle trace kayitlari rezervasyonlardan once eklenir.
INSERT INTO request_traces (request_id, department_id, policy_version_id, user_id, use_case, provider_model, pii_masked, prompt_tokens, completion_tokens, attempt_count, status, error_code, latency_ms)
VALUES
    ('req-20261210-001', 'DEPT-IK-01', 'PV-IK-001', 'USR-1042', 'document_summary', 'gpt-4o-mini', 1, 38, 22, 1, 'SUCCESS', NULL, 640),
    ('req-20261210-002', 'DEPT-URUN-02', 'PV-URUN-001', 'USR-219', 'code_review', 'gpt-4o-mini', 1, 510, 180, 2, 'SUCCESS', NULL, 910),
    ('req-20261210-003', 'DEPT-IK-01', 'PV-IK-001', 'USR-1042', 'document_summary', 'gpt-4o-mini', 0, 0, 0, 1, 'ERROR', 'PII_MASKING_FAILED', 24),
    ('req-20261210-005', 'DEPT-IK-01', 'PV-IK-001', 'USR-1042', 'document_summary', 'gpt-4o-mini', 1, 420, 0, 3, 'ERROR', 'PROVIDER_TIMEOUT', 30180);

INSERT INTO budget_reservations (reservation_id, department_id, request_id, reserved_amount, settled_amount, refunded_amount, status)
VALUES
    ('res-20261210-001', 'DEPT-IK-01', 'req-20261210-001', 2.5000, 1.8500, 0.6500, 'SETTLED'),
    ('res-20261210-002', 'DEPT-URUN-02', 'req-20261210-002', 4.0000, 3.4000, 0.6000, 'SETTLED'),
    ('res-20261210-005', 'DEPT-IK-01', 'req-20261210-005', 15.0000, 0.0000, 15.0000, 'RELEASED');

INSERT INTO advisory_recommendations (recommendation_id, department_id, category, target_role, projected_savings_pct, status)
VALUES
    ('adv-20261210-001', 'DEPT-IK-01', 'COST_AND_MODEL_OPTIMIZATION', 'FIN_MGR', 42.00, 'PENDING'),
    ('adv-20261210-002', 'DEPT-URUN-02', 'CROSS_DEPT_QUOTA_BALANCING', 'FIN_MGR', 15.00, 'PENDING');