# AIGate — Enterprise Multi-LLM Routing, PII Governance & Budget Gateway

![Version](https://img.shields.io/badge/version-v1.1%20%7C%20Phase%201%20%26%202-2563EB?style=flat-square)
![OpenAPI](https://img.shields.io/badge/OpenAPI-3.0.3-16A34A?style=flat-square)
![Database](https://img.shields.io/badge/SQL%20Server-T--SQL-CC2927?style=flat-square)
![Architecture](https://img.shields.io/badge/Role-Technical%20Business%20Analysis-6D28D9?style=flat-square)

AIGate, kurumsal ortamlarda birden fazla LLM saglayicisina yapilan cagrilari fail-closed PII maskeleme, atomik butce kontrolu (Reserve / Settle / Refund), kontrollu retry (max 3 deneme / 10s timeout) ve uctan uca request_id izlenebilirligi sinirlari icinde yoneten bir AI Gateway Teknik Is Analizi ve Sistem Mimarisi paketidir.

> Gizlilik ve Tasarim Prensibi: Ham prompt metinleri hicbir kosulda veritabanina veya sistem loglarina yazilmaz. Maliyet ve model optimizasyonu onerileri yalnizca sayisal token metrikleri (prompt_tokens, completion_tokens) uzerinden uretilir.

## Cozdugu Temel Problemler

* Veri Guvenligi (Fail-Closed PII Masking): Dis LLM saglayicilarina cikmadan once hassas veriler taranip maskelenir. Maskeleme basarisiz olursa cagri PII_MASKING_FAILED (422) ile durdurulur; dis saglayici kesinlikle cagrilmaz ve butce rezervasyonu acilmaz.
* Butce ve Kota Koruma (Reserve / Settle / Refund): Eszamanli isteklerde bakiye tutarsizligini onlemek icin departman butcesi atomik olarak kontrol edilir. Yetersiz bakiyede INSUFFICIENT_BUDGET (402) doner; basarili islemde gerceklesen maliyet kesinlestirilir (SETTLED) ve fazla tutar iade edilir.
* Hata Toleransi ve Kontrollu Retry: Dis saglayici erisim hatasi (502 PROVIDER_UNREACHABLE) veya zaman asiminda (504 PROVIDER_TIMEOUT, tekil istek limiti 10.000 ms) en fazla 3 deneme yapilir; 3. denemede de hata surerse acik rezervasyon serbest birakilir (RELEASED).
* Kurumsal Yonetisim ve Optimizasyon (Faz 2): %40 degistirilemez guvenlik/finans cekirdegi (hard_guardrails_locked = 1) ve %60 rol bazli esnek politika alani (SEC_ADMIN / FIN_MGR), gecmis iz verilerine dayali "Ne Olur?" etki simulasyonu ve proaktif tavsiye motoru.

## Sistem Mimarisi ve Istek Yasam Dongusu

[Client App] -> POST /v1/gateway/completions (request_id)
     |
     v
[AIGate Gateway]
  1. Auth & request_id Dogrulama
  2. Fail-Closed PII Maskeleme -> Hata: 422 PII_MASKING_FAILED
  3. On Butce Kontrolu & Rezervasyon -> Yetersiz: 402 INSUFFICIENT_BUDGET
  4. Kural Tabanli Model Yonlendirme
  5. Dis LLM Cagrisi (10s Timeout / Max 3 Retry)
       - Basarili: Kesinlestir & Iade (SETTLED) -> 200 OK
       - 3 Deneme Hatasi: Rezervasyonu Birak (RELEASED) -> 502 / 504
     |
     v
[SQL Server: request_traces & budget_reservations] (Ham prompt yok)

## Depo Yapisi

| Klasor | Icerik |
| :--- | :--- |
| 01-analysis-and-architecture/ | Faz 1 ve Faz 2 Teknik Is Analizi, SWOT, is kurallari, kabul kriterleri ve revizyon gunlugu |
| 02-process-and-sequence-diagrams/ | BPMN 2.0 uctan uca surec akislari ve hata/retry sira (sequence) diyagramlari |
| 03-api-and-json-contracts/ | OpenAPI 3.0.3 sozlesmesi, standart JSON istek/yanit zarflari ve Postman test koleksiyonu |
| 04-requirements-and-traceability/ | Gereksinim listeleri ve RTM (Requirements Traceability Matrix) |
| 05-database-architecture/ | SQL Server T-SQL semasi (01_Create_Tables_And_Indexes.sql), seed verileri (02_Seed_Initial_Data.sql) ve draw.io ER diyagrami |

## Standart API Uc Noktalari

| Metot | Uc Nokta | Aciklama |
| :--- | :--- | :--- |
| POST | /v1/gateway/completions | Fail-closed PII, butce rezervasyon/kesinlestirme/iade ve retry kurallariyla LLM istegini isler |
| POST | /v1/policies/simulate | Gecmis request_traces verilerine dayali "Ne Olur?" politika etki simulasyonu calistirir |
| GET | /v1/advisory/recommendations | Departman bazli maliyet ve model optimizasyonu tavsiyelerini (PENDING / APPLIED / DISMISSED) listeler |

## Veri Modeli Ozeti (SQL Server)

| Tablo | Sorumluluk |
| :--- | :--- |
| departments | Departman aylik butce limiti, anlik kullanilabilir bakiye ve uyari esigi |
| policies & policy_versions | 40/60 hibrit yonetisim, degistirilemez cekirdek kilidi ve surum onay gecmisi |
| budget_reservations | request_id bazli rezerve, kesinlesen (settled_amount) ve iade edilen (refunded_amount) tutarlar |
| request_traces | Ham prompt olmadan uctan uca iz kaydi (pii_masked, prompt_tokens, completion_tokens, attempt_count, latency_ms) |
| advisory_recommendations | Rol hedefli (SEC_ADMIN / FIN_MGR) proaktif tasarruf ve optimizasyon onerileri |

## Dogrulama Senaryolari (Postman)

| Senaryo Kodu | Request ID | HTTP | Beklenen Davranis |
| :--- | :--- | :---: | :--- |
| Happy Path | req-20261210-001 | 200 | PII maskelenir, butce kesinlesir (12.40), fark iade edilir (2.60) |
| Yetersiz Butce | req-20261210-002 | 402 | Rezervasyon acilmaz, INSUFFICIENT_BUDGET doner |
| PII Maskeleme Hatasi | req-20261210-003 | 422 | Dis saglayici cagrilmaz (fail_closed: true), PII_MASKING_FAILED doner |
| Saglayici Erisim Hatasi | req-20261210-004 | 502 | 3 retry sonrasi 15.00 rezervasyon serbest birakilir (RELEASED) |
| Saglayici Zaman Asimi | req-20261210-005 | 504 | 10s x 3 retry sonrasi 15.00 rezervasyon serbest birakilir (RELEASED) |

## Proje Takvimi

* 1 Ekim 2026 - 30 Kasim 2026: Faz 1 Cekirdek Kapsam (Analiz, kontratlar, veri modeli, retry ve butce kurgusu)
* 1 Aralik 2026 - 3 Aralik 2026: Faz 1 Eksik Giderme ve Stabilizasyon
* 4 Aralik 2026 - 20 Aralik 2026: Faz 2 Kurumsal Yonetisim, Simulasyon ve Tavsiye Katmani
