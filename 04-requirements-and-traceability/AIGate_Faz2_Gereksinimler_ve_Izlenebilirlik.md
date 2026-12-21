# AIGate — Faz 2 Gereksinimler, Kabul Kriterleri ve İzlenebilirlik Matrisi (RTM)

**Doküman Sahibi:** Halime Ekinci — Teknik İş Analisti (Technical Business Analyst)  
**Kapsam:** Faz 2 (40/60 Hibrit Yönetişim Dengesi, SEC_ADMIN / FIN_MGR Rol Bazlı Yetki Ayrımı, "Ne Olur?" Politika Etki Simülasyonu ve Proaktif Tavsiye Motoru)  
**Durum:** Faz 2 Dokümantasyon Tamamlama

---

## 1. Fonksiyonel Gereksinimler ve İş Kuralları

| Gereksinim ID | Alan | Gereksinim Tanımı | Kritik İş Kuralı |
| :--- | :--- | :--- | :--- |
| **REQ-F2-01** | 40/60 Hibrit Yönetişim | Sistem, hazır şablonlarla başlarken %40 sabit güvenlik/finans çekirdeğini korur ve %60 esnek konfigürasyon alanı sunar. | %40'lık çekirdek (`hard_guardrails_locked = 1`: fail-closed PII, rezervasyon/kesinleştirme/iade, ham prompt loglamama, `request_traces`) devre dışı bırakılamaz. |
| **REQ-F2-02** | Rol Bazlı Yetki Ayrımı | Politika düzenleme yetkisi rollere bölünür (`SEC_ADMIN`: bilgi güvenliği/PII/maskeleme; `FIN_MGR`: finans/departman yöneticisi, bütçe ve model tercihleri). | Tek admin darboğazını önlemek için her rol (`SEC_ADMIN` / `FIN_MGR`) yalnızca kendi sorumluluk kapsamındaki alanı değiştirir. |
| **REQ-F2-03** | "Ne Olur?" Etki Simülasyonu | %60'lık esnek alanda yapılan politika değişiklikleri canlıya alınmadan önce geçmiş `request_traces` verileriyle simüle edilir (`POST /v1/policies/simulate`). | Maliyet değişimi, tahmini bütçe tükenme günü, ortalama gecikme (`latency_ms`) ve güvenlik/risk etkisi önizleme olarak sunulur. |
| **REQ-F2-04** | Açık Onay ve Versiyonlama | Etki simülasyonu gösterildikten sonra değişiklik yönetici onayıyla uygulanır ve versiyon/denetim kaydı oluşturulur (`policy_versions`, `active_version_id`). | Onay verilmezse değişiklik iptal edilir ve mevcut politika versiyonu korunur. |
| **REQ-F2-05** | Proaktif Tavsiye Motoru | Sistem geçmiş kullanım ve maliyet örüntülerini analiz ederek aksiyon alınabilir tavsiyeler üretir (`GET /v1/advisory/recommendations`). | Model maliyet düşürme, departmanlar arası kota dengeleme ve %80 bütçe eşiğinde yumuşak uyarı/tavsiye kartları (`PENDING` / `APPLIED` / `DISMISSED`) üretilir. |

---

## 2. Kabul ve Test Senaryoları

| Senaryo ID | Senaryo Adı | Ön Koşul / Girdi | Beklenen Sonuç |
| :--- | :--- | :--- | :--- |
| **TC-F2-01** | %40 Çekirdek Kural İhlali Engeli | Yönetici (`SEC_ADMIN` / `FIN_MGR`), fail-closed PII maskeleme, bütçe koruması veya izlenebilirlik kuralını kapatmaya çalışır. | Sistem değişikliği reddeder, %40 sabit güvenlik/finans omurgası (`hard_guardrails_locked = 1`) bozulmadan korunur. |
| **TC-F2-02** | Politika Değişikliği Etki Simülasyonu (`sim-20261210-001`) | Departman/finans yöneticisi (`FIN_MGR`) `document_summary` için daha yüksek maliyetli modele (`gpt-4o`) geçiş talep eder. | Değişiklik hemen uygulanmaz; `policy_simulation_response.json` yapısına uygun maliyet, tükenme günü, gecikme ve `requires_explicit_confirmation: true` önizlemesi gösterilir. |
| **TC-F2-03** | Simülasyon Sonrası Onay ve İptal | Etki kartı gösterildikten sonra yönetici onaylar veya vazgeçer. | Onaylanırsa politika aktifleşir ve kayıt tutulur; vazgeçilirse değişiklik iptal edilir ve mevcut ayar kalır. |
| **TC-F2-04** | Proaktif Maliyet ve Kota Tavsiyesi (`adv-20261210-001`) | Son 30 günlük `request_traces` verisinde düşük karmaşıklıkta yüksek maliyetli model kullanımı veya %80 bütçe eşiği tespit edilir. | `advisory_recommendation.json` yapısına uygun (`status: "PENDING"`) tavsiye kartı oluşturulur ve uygulanabilir öneri sunulur. |

---

## 3. Gereksinim İzlenebilirlik Matrisi (RTM)

| Gereksinim ID | Analiz ve Mimari (`01-...`) | Süreç ve Akış (`02-...`) | API / JSON Kontrat (`03-...`) | Veritabanı (`05-...`) | Test Senaryosu |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **REQ-F2-01** | `AIGate_Faz2_Kurumsal_Yonetisim_Analizi.md` (Bölüm 1) | `AIGate_Faz2_Politika_ve_Tavsiye_Akisi.drawio`, `AIGate_Veritabani_Semasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `policy_simulation_response.json` | `01_Create_Tables_And_Indexes.sql` (`policies.hard_guardrails_locked`), `02_Seed_Initial_Data.sql` | TC-F2-01 |
| **REQ-F2-02** | `AIGate_Faz2_Kurumsal_Yonetisim_Analizi.md` (Bölüm 1.2) | `AIGate_Faz2_Politika_ve_Tavsiye_Akisi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `policy_simulation_response.json`, `advisory_recommendation.json` | `01_Create_Tables_And_Indexes.sql` (`policies.owner_role`, `policy_versions.approved_by_role`, `advisory_recommendations.target_role`) | TC-F2-02, TC-F2-03 |
| **REQ-F2-03** | `AIGate_Faz2_Kurumsal_Yonetisim_Analizi.md` (Bölüm 2) | `AIGate_Faz2_Politika_ve_Tavsiye_Akisi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `policy_simulation_response.json` | `01_Create_Tables_And_Indexes.sql` (`request_traces`, `budget_reservations`, `policy_versions.simulated_cost_delta_pct`) | TC-F2-02 |
| **REQ-F2-04** | `AIGate_Faz2_Kurumsal_Yonetisim_Analizi.md` (Bölüm 2) | `AIGate_Faz2_Politika_ve_Tavsiye_Akisi.drawio`, `AIGate_Veritabani_Semasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `policy_simulation_response.json` | `01_Create_Tables_And_Indexes.sql` (`policies.active_version_id`, `policy_versions`), `02_Seed_Initial_Data.sql` | TC-F2-03 |
| **REQ-F2-05** | `AIGate_Faz2_Kurumsal_Yonetisim_Analizi.md` (Bölüm 3) | `AIGate_Faz2_Politika_ve_Tavsiye_Akisi.drawio`, `AIGate_Veritabani_Semasi.drawio` | `01-AIGate-OpenAPI-Spec.yaml`, `02-AIGate-Postman-Collection.json`, `advisory_recommendation.json` | `01_Create_Tables_And_Indexes.sql` (`advisory_recommendations`, `departments.soft_alert_threshold_pct`), `02_Seed_Initial_Data.sql` | TC-F2-04 |