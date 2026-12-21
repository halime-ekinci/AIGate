-- AIGate Iliskisel Veritabani Semasi (SQL Server / T-SQL)
-- Kapsam: Faz 1 (Butce Rezervasyon/Kesinlestirme/Iade, Merkezi Izlenebilirlik)
-- Kapsam: Faz 2 (40/60 Hibrit Yonetisim, Politika Versiyonlama, Tavsiye Motoru)

CREATE TABLE departments (
    department_id VARCHAR(50) PRIMARY KEY,
    department_name VARCHAR(120) NOT NULL,
    monthly_budget_limit DECIMAL(18, 4) NOT NULL,
    available_budget DECIMAL(18, 4) NOT NULL,
    soft_alert_threshold_pct INT NOT NULL DEFAULT 80,
    created_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_departments_budget_nonneg CHECK (monthly_budget_limit >= 0 AND available_budget >= 0),
    CONSTRAINT CK_departments_threshold_range CHECK (soft_alert_threshold_pct BETWEEN 1 AND 100)
);

CREATE TABLE policies (
    policy_id VARCHAR(50) PRIMARY KEY,
    department_id VARCHAR(50) NOT NULL,
    template_name VARCHAR(80) NOT NULL,
    hard_guardrails_locked BIT NOT NULL DEFAULT 1,
    owner_role VARCHAR(40) NOT NULL, -- SEC_ADMIN veya FIN_MGR
    active_version_id VARCHAR(50) NULL,
    updated_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_policies_departments FOREIGN KEY (department_id)
        REFERENCES departments(department_id),
    CONSTRAINT CK_policies_hard_guardrails_locked CHECK (hard_guardrails_locked = 1),
    CONSTRAINT CK_policies_owner_role CHECK (owner_role IN ('SEC_ADMIN', 'FIN_MGR'))
);

CREATE TABLE policy_versions (
    policy_version_id VARCHAR(50) PRIMARY KEY,
    policy_id VARCHAR(50) NOT NULL,
    target_use_case VARCHAR(80) NOT NULL,
    routing_model VARCHAR(100) NOT NULL,
    simulated_cost_delta_pct DECIMAL(6, 2) NOT NULL DEFAULT 0.00,
    approved_by_role VARCHAR(40) NOT NULL, -- SEC_ADMIN veya FIN_MGR
    created_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_policy_versions_policies FOREIGN KEY (policy_id)
        REFERENCES policies(policy_id),
    CONSTRAINT CK_policy_versions_approved_by_role CHECK (approved_by_role IN ('SEC_ADMIN', 'FIN_MGR'))
);

-- Gizlilik Kurali: Ham prompt icerigi bu tabloda kesinlikle tutulmaz.
-- Sadece sayisal token metrikleri (prompt_tokens, completion_tokens) saklanir.
CREATE TABLE request_traces (
    request_id VARCHAR(64) PRIMARY KEY,
    department_id VARCHAR(50) NOT NULL,
    policy_version_id VARCHAR(50) NULL,
    user_id VARCHAR(64) NOT NULL,
    use_case VARCHAR(80) NOT NULL,
    provider_model VARCHAR(100) NOT NULL,
    pii_masked BIT NOT NULL DEFAULT 0,
    prompt_tokens INT NOT NULL DEFAULT 0,
    completion_tokens INT NOT NULL DEFAULT 0,
    attempt_count INT NOT NULL DEFAULT 1,
    status VARCHAR(20) NOT NULL, -- SUCCESS veya ERROR
    error_code VARCHAR(60) NULL,
    latency_ms INT NOT NULL DEFAULT 0,
    created_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_request_traces_departments FOREIGN KEY (department_id)
        REFERENCES departments(department_id),
    CONSTRAINT FK_request_traces_policy_versions FOREIGN KEY (policy_version_id)
        REFERENCES policy_versions(policy_version_id),
    CONSTRAINT CK_request_traces_tokens_nonneg CHECK (prompt_tokens >= 0 AND completion_tokens >= 0),
    CONSTRAINT CK_request_traces_attempt_count CHECK (attempt_count BETWEEN 1 AND 3),
    CONSTRAINT CK_request_traces_status CHECK (status IN ('SUCCESS', 'ERROR')),
    CONSTRAINT CK_request_traces_latency_nonneg CHECK (latency_ms >= 0)
);

CREATE TABLE budget_reservations (
    reservation_id VARCHAR(64) PRIMARY KEY,
    department_id VARCHAR(50) NOT NULL,
    request_id VARCHAR(64) NOT NULL UNIQUE,
    reserved_amount DECIMAL(18, 4) NOT NULL,
    settled_amount DECIMAL(18, 4) NOT NULL DEFAULT 0.0000,
    refunded_amount DECIMAL(18, 4) NOT NULL DEFAULT 0.0000,
    status VARCHAR(20) NOT NULL, -- RESERVED, SETTLED, RELEASED
    updated_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_budget_reservations_departments FOREIGN KEY (department_id)
        REFERENCES departments(department_id),
    CONSTRAINT FK_budget_reservations_traces FOREIGN KEY (request_id)
        REFERENCES request_traces(request_id),
    CONSTRAINT CK_budget_reservations_amounts_nonneg CHECK (
        reserved_amount >= 0 AND settled_amount >= 0 AND refunded_amount >= 0
    ),
    CONSTRAINT CK_budget_reservations_status CHECK (status IN ('RESERVED', 'SETTLED', 'RELEASED'))
);

CREATE TABLE advisory_recommendations (
    recommendation_id VARCHAR(64) PRIMARY KEY,
    department_id VARCHAR(50) NOT NULL,
    category VARCHAR(60) NOT NULL,
    target_role VARCHAR(40) NOT NULL, -- SEC_ADMIN veya FIN_MGR
    projected_savings_pct DECIMAL(6, 2) NOT NULL DEFAULT 0.00,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING', -- PENDING, APPLIED, DISMISSED
    created_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_advisory_recommendations_departments FOREIGN KEY (department_id)
        REFERENCES departments(department_id),
    CONSTRAINT CK_advisory_recommendations_target_role CHECK (target_role IN ('SEC_ADMIN', 'FIN_MGR')),
    CONSTRAINT CK_advisory_recommendations_status CHECK (status IN ('PENDING', 'APPLIED', 'DISMISSED'))
);

CREATE INDEX IX_request_traces_dept_created ON request_traces (department_id, created_at DESC);
CREATE INDEX IX_budget_reservations_status ON budget_reservations (status);
CREATE INDEX IX_advisory_recommendations_dept_status ON advisory_recommendations (department_id, status);