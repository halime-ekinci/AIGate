# AIGate — Faz 1 Gereksinimler, Kabul Kriterleri ve İzlenebilirlik Matrisi (RTM)

**Doküman Sahibi:** Halime Ekinci — Teknik İş Analisti (Technical Business Analyst)  
**Kapsam:** Faz 1 (Temel Ağ Geçidi, Fail-Closed PII Maskeleme, Rezervasyon/Kesinleştirme Bütçe Kontrolü, Kural Tabanlı Yönlendirme, En Fazla 3 Denemelik Yeniden Deneme ve Merkezi İzlenebilirlik)  
**Durum:** Faz 1 Dokümantasyon Tamamlama

---

## 1. Fonksiyonel Gereksinimler ve İş Kuralları

| Gereksinim ID | Alan | Gereksinim Tanımı | Kritik İş Kuralı |
| :--- | :--- | :--- | :--- |
| **REQ-F1-01** | İstek ve İz Kimliği | İstemciden gelen her istek `request_id`, `department_id`, `user_id`, `use_case`, `prompt` ve `max_tokens` ile karşılanır. | Her istek için tekil `request_id` üretilir ve tüm adımlarda taşınır (`req-20261210-001` örneği). |
| **REQ-F1-02** | PII Maskeleme | İstek dış LLM'e gitmeden önce hassas kişisel veriler tespit edilip maskelenir. | **Fail-Closed:** PII maskeleme başarısız olursa `PII_MASKING_FAILED` (HTTP `422`) döner, dış sağlayıcı çağrılmaz. |
| **REQ-F1-03** | Ön Bütçe Kontrolü | Tahmini işlem maliyeti ile departmanın anlık kullanılabilir bütçesi karşılaştırılır. | Kullanılabilir bütçe tahmini maliyetten küçükse rezervasyon açılmadan `INSUFFICIENT_BUDGET` (HTTP `402`) döner. |
| **REQ-F1-04** | Bütçe Rezervasyonu | Yeterli bütçe varsa tahmini tutar geçici olarak rezerve edilir (`RESERVED`). | İşlem başarılı olursa gerçek maliyet kesinleştirilir (`SETTLED`) ve fazla rezervasyon iade edilir (`refunded_amount`). |
| **REQ-F1-05** | Kural Tabanlı Yönlendirme | Faz 1'de hedef model ve sağlayıcı tanımlı kurallara göre seçilir. | Faz 1'de dinamik/otomatik failover yoktur; kurala göre seçilen hedef sağlayıcı/model kullanılır. |
| **REQ-F1-06** | Yeniden Deneme ve İade | Dış çağrı zaman aşımı veya erişim hatasında en fazla 3 deneme yapılır. | 3 deneme başarısızsa bütçe rezervasyonu serbest bırakılır (`RELEASED`, `budget_reservation_released: true`) ve `PROVIDER_UNREACHABLE` (HTTP `502`) veya `PROVIDER_TIMEOUT` (HTTP `504`) döner. |
| **REQ-F1-07** | İzlenebilirlik (`request_traces`) | Tüm isteklerin adım, süre, maliyet ve hata bilgisi `request_id` ile loglanır. | Ham prompt içeriği hiçbir koşulda loglanmaz; maskeli/güvenli iz kaydı tutulur. |

---

## 2. Kabul ve Test Senaryoları

| Senaryo ID | Senaryo Adı | Ön Koşul / Girdi | Beklenen Sonuç |
| :--- | :--- | :--- | :--- |
| **TC-F1-01** | Başarılı Uçtan Uca Akış (`req-20261210-001`) | PII maskeleme başarılı, kullanılabilir bütçe >= tahmini maliyet (ör. `15.00`), LLM yanıt verir. | Rezervasyon açılır (`RESERVED`), çağrı tamamlanır, gerçek maliyet (ör. `12.40`) kesinleşir (`SETTLED`), fark (`2.60`) iade edilir, HTTP `200` ve `status: "success"` döner, `request_traces` yazılır. |
| **TC-F1-02** | Yetersiz Bütçe (`req-20261210-002`) | Kullanılabilir bütçe (ör. `10.00`) < tahmini maliyet (ör. `15.00`). | Rezervasyon oluşturulmaz (`reservation_created: false`), dış LLM çağrılmaz, HTTP `402` ve `INSUFFICIENT_BUDGET` hata zarfı döner, `request_traces` kaydedilir. |
| **TC-F1-03** | PII Maskeleme Hatası (`req-20261210-003`) | PII servisi hata verir veya maskeleme tamamlanamaz. | Fail-closed kuralı çalışır (`fail_closed: true`), dış LLM çağrılmaz (`external_provider_called: false`), HTTP `422` ve `PII_MASKING_FAILED` hata zarfı döner, `request_traces` kaydedilir. |
| **TC-F1-04** | Sağlayıcı Erişim Hatası (`req-20261210-004`) | Dış sağlayıcıya erişilemez (3 deneme başarısız). | Rezervasyon 3 deneme sonunda serbest bırakılır (`budget_reservation_released: true`), HTTP `502` ve `PROVIDER_UNREACHABLE` hata zarfı döner, `request_traces` kaydedilir. |
| **TC-F1-05** | Sağlayıcı Zaman Aşımı (`req-20261210-005`) | Dış sağlayıcı zaman aşımına uğrar (3 deneme başarısız). | 3 deneme sonunda bütçe rezervasyonu serbest bırakılır (`budget_reservation_released: true`), HTTP `504` ve `PROVIDER_TIMEOUT` hata zarfı döner, `request_traces` kaydedilir. |

---

## 3. Gereksinim İzlenebilirlik Matrisi (RTM)

| Gereksinim ID | Analiz ve Mimari (`01-...`) | Süreç ve Sıralama (`02-...`) | API / JSON Kontrat (`03-...`) | Veritabanı (`05-...`) | Test Senaryosu |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **REQ-F1-01** | `AIGate_Teknik_Dokuman.md` | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `request.json`, `response_success.json` | `01_Create_Tables_And_Indexes.sql` (`request_traces`), `02_Seed_Initial_Data.sql` | TC-F1-01 |
| **REQ-F1-02** | `AIGate_Teknik_Dokuman.md` (Fail-Closed) | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `error_pii_masking_failed.json` | `01_Create_Tables_And_Indexes.sql` (`request_traces.pii_masked`), `02_Seed_Initial_Data.sql` (`req-20261210-003`) | TC-F1-03 |
| **REQ-F1-03** | `AIGate_Teknik_Dokuman.md` (Bütçe Kontrolü) | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `error_insufficient_budget.json` | `01_Create_Tables_And_Indexes.sql` (`departments.available_budget`) | TC-F1-02 |
| **REQ-F1-04** | `AIGate_Teknik_Dokuman.md` (Reserve, Settle & Refund) | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio`, `AIGate_Veritabani_Semasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `response_success.json` | `01_Create_Tables_And_Indexes.sql` (`budget_reservations`), `02_Seed_Initial_Data.sql` | TC-F1-01 |
| **REQ-F1-05** | `AIGate_Teknik_Dokuman.md` (Kural Yönlendirme) | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `request.json`, `response_success.json` | `01_Create_Tables_And_Indexes.sql` (`policy_versions.routing_model`), `02_Seed_Initial_Data.sql` | TC-F1-01 |
| **REQ-F1-06** | `AIGate_Teknik_Dokuman.md` (Max 3 Retry & İade) | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `error_provider_unreachable.json`, `error_provider_timeout.json` | `01_Create_Tables_And_Indexes.sql` (`request_traces.attempt_count`, `budget_reservations`), `02_Seed_Initial_Data.sql` (`req-20261210-005`) | TC-F1-04, TC-F1-05 |
| **REQ-F1-07** | `AIGate_Teknik_Dokuman.md` (`request_traces`) | `AIGate_Faz1_Uctan_Uca_Akis.drawio`, `AIGate_Faz1_Siralamasi.drawio`, `AIGate_Veritabani_Semasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, Tüm JSON Kontratları | `01_Create_Tables_And_Indexes.sql` (`request_traces`), `02_Seed_Initial_Data.sql` | TC-F1-01..TC-F1-05 |