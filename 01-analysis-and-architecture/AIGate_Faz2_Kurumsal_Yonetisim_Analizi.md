# AIGate — Faz 2 Kurumsal Yönetişim ve Akıllı Tavsiye Katmanı Analizi

| Doküman Bilgisi | Detay |
| :--- | :--- |
| **Proje Adı** | AIGate — Kurumsal Çoklu LLM Akıllı Yönlendirme, Bütçe ve Güvenlik Ağ Geçidi |
| **Hazırlayan & Rol** | Halime Ekinci — Teknik İş Analisti (Technical Business Analyst) |
| **Proje Takvimi** | 4 Aralık 2026 – 20 Aralık 2026 *(Genel Proje Takvimi: 1 Ekim – 30 Kasım 2026 Faz 1 Çekirdek \| 1 Aralık – 3 Aralık 2026 Faz 1 Eksik Giderme)* |
| **Mevcut Sürüm** | v1.1 (Faz 2 Kurumsal Yönetişim, Etki Simülasyonu ve Tavsiye Analizi) |
| **Kapsam Özeti** | 40/60 Hibrit Yönetişim Mimarisi, Rol Bazlı Politika Delegasyonu (`SEC_ADMIN` / `FIN_MGR`), "Ne Olur?" Politika Etki Simülasyonu (`POST /v1/policies/simulate`) ve Proaktif Tavsiye Motoru (`GET /v1/advisory/recommendations`) |
| **Ön Koşul** | 1 Ekim – 30 Kasım 2026 döneminde geliştirilen ve 1 Aralık – 3 Aralık 2026 aralığında eksikleri giderilerek doğrulanan Faz 1 Çekirdek Ağ Geçidi, Fail-Closed PII, Rezervasyon/Kesinleştirme/İade Bütçe Kontrolü ve `request_traces` İzlenebilirlik Altyapısı |

---

## 1. Ürün Stratejisi: 40/60 Hibrit Yönetişim Dengesi

Kurumsal B2B müşterilerde tam esneklik ürün karmaşıklığına ve güvenlik zafiyetine, tam katılık ise kurumsal adaptasyon kaybına yol açar. AIGate Faz 2, bu ikilemi **%40 Değiştirilemez Güvenlik/Finans Çekirdeği (Hard Guardrails)** ve **%60 Rol Bazlı Esnek Karar Destek Alanı (Soft Guardrails & Advisory)** mimarisiyle çözer.

### 1.1. Değiştirilemez Çekirdek (%40 — Hard Guardrails)
Veritabanı katmanında `policies.hard_guardrails_locked = 1` kısıtıyla korunan ve müşteri yöneticileri (`SEC_ADMIN` veya `FIN_MGR`) tarafından hiçbir koşulda devre dışı bırakılamayan sistem garantileridir:
- **Fail-Closed PII Koruması:** Hassas veri maskeleme servisi çalışmazsa veya hata verirse istek hiçbir koşulda dış LLM sağlayıcısına iletilmez; `PII_MASKING_FAILED` hatasıyla durdurulur.
- **Atomik Bütçe Tutarlılığı:** Kullanılabilir bütçe (`available_budget`) tahmini maliyetten küçükse rezervasyon açılmadan `INSUFFICIENT_BUDGET` döner. Yeterli bütçede her istek için ön rezervasyon (`RESERVED`) açılır; işlem başarılı tamamlandığında gerçek maliyet kesinleştirilip (`SETTLED`) fark iade edilir, 3 deneme sonunda başarısız olursa rezervasyon serbest bırakılır (`RELEASED`).
- **Gizlilik Odaklı İzlenebilirlik:** Ham prompt içerikleri `request_traces` tablosuna ve sistem loglarına kesinlikle yazılmaz; tüm işlemler tekil `request_id` üzerinden izlenir.
- **Kural İhlali Engeli:** Yönetici bu %40'lık çekirdek kurallardan birini kapatmaya veya gevşetmeye çalışırsa sistem değişikliği etki simülasyonuna dahi almadan doğrudan reddeder.

### 1.2. Esnek Karar Destek Alanı (%60 — Soft Guardrails & Advisory)
Kurumun kendi operasyonel ihtiyaçlarına göre özelleştirebildiği, her kural değişikliğinde etki önizlemesi ve açık onay (`requires_explicit_confirmation: true`) gerektiren alandır:
- **Hazır Politika Şablonları (Out-of-the-Box):** Müşteri departmanları sıfır konfigürasyonla **Standart Kurumsal**, **Yüksek Güvenlik** veya **Maliyet Odaklı** şablonlarıyla sisteme başlar (`policies.template_name`).
- **Rol Bazlı Yetki Ayrımı (Delegation):** Tek admin darboğazını ve yetki çakışmasını önlemek için politika yönetimi iki resmi role ayrılır:
  - **`SEC_ADMIN` (Bilgi Güvenliği Yöneticisi):** Özel PII desenleri, maskeleme kuralları ve yüksek güvenlik gerektiren kullanım senaryolarının (`use_case`) güvenlik politikalarını yönetir.
  - **`FIN_MGR` (Finans / Departman Yöneticisi):** Departman aylık bütçe limitleri (`monthly_budget_limit`), yumuşak uyarı eşikleri (`soft_alert_threshold_pct`, varsayılan `%80`) ve kullanım senaryosu bazlı model tercihlerini (`routing_model`) yönetir.

---

## 2. "Ne Olur?" Politika Etki Simülasyonu (`POST /v1/policies/simulate`)

Yönetici (`SEC_ADMIN` veya `FIN_MGR`) %60'lık esnek alanda bir kuralı değiştirmek istediğinde AIGate değişikliği doğrudan canlıya almaz. Önce ilgili departmanın son 30 günlük `request_traces` ve `budget_reservations` verilerini analiz ederek **etki simülasyonu** üretir:

1. **Maliyet ve Bütçe Tükenme Etkisi:** Hedef model (`target_model`) veya kural değişikliğinin aylık maliyet değişim yüzdesini (`estimated_monthly_cost_change_pct`, ör. `+%35.0`) ve mevcut departman bütçesinin ayın kaçıncı gününde tükeneceğini (`estimated_budget_exhaustion_day`, ör. `18. gün`) hesaplar.
2. **Gecikme (Latency) Etkisi:** Hedef model değişiminin ortalama yanıt süresine (`estimated_avg_latency_ms`, ör. `1820 ms`) etkisini öngörür.
3. **Çekirdek Koruma ve Onay Kontrolü:** Değişikliğin %40 sabit çekirdeği bozmadığını (`hard_guardrails_intact: true`) doğrular ve yöneticiye uyarı notuyla (`advisory_note`) birlikte etki kartı sunar (`requires_explicit_confirmation: true`).
4. **Açık Onay veya İptal Kararı:**
   - **Yönetici Onaylarsa:** Yeni politika versiyonu `policy_versions` tablosuna (`policy_version_id`, `target_use_case`, `routing_model`, `simulated_cost_delta_pct`, `approved_by_role`) kaydedilir ve `policies.active_version_id` güncellenerek aktif hale getirilir.
   - **Yönetici İptal Ederse:** Politika değişikliği uygulanmaz; mevcut güvenli politika versiyonu korunur.

---

## 3. Proaktif Tavsiye Motoru (`GET /v1/advisory/recommendations`)

AIGate, yöneticilerin kural değiştirmesini beklemeden sistemdeki `request_traces` ve `departments` verilerindeki kullanım örüntülerini sürekli analiz eder; `advisory_recommendations` tablosunda (`PENDING`, `APPLIED`, `DISMISSED` durumlarıyla) eyleme dönüştürülebilir optimizasyon kartları üretir:

1. **Model ve Maliyet Optimizasyonu (`COST_AND_MODEL_OPTIMIZATION`):** Düşük karmaşıklıklı ve kısa token uzunluklu görevlerde (ör. `document_summary`) yüksek maliyetli model (`gpt-4o`) kullanılıyorsa daha ekonomik modele (`gpt-4o-mini`) geçiş önerisi, tahmini aylık tasarruf yüzdesi (`projected_savings_pct`, ör. `%42.0`) ve gecikme iyileşmesi (`latency_improvement_ms`) sunar.
2. **Departmanlar Arası Kota Dengeleme (`CROSS_DEPT_QUOTA_BALANCING`):** Bütçesi tükenmek üzere olan departmanlar ile atıl kullanılabilir bütçesi (`available_budget`) bulunan departmanlar arasında geçici kota dengeleme önerisi üretir.
3. **Yumuşak Uyarı Eşikleri (Soft Thresholds):** Departman bütçe tüketimi tanımlı yumuşak uyarı eşiğine (`soft_alert_threshold_pct`, ör. `%80`) ulaştığında sistemi doğrudan kilitlemek yerine ilgili `FIN_MGR` rolüne hız kontrolü ve model düşürme tavsiyesi iletir. *(Not: İstek anında kullanılabilir bütçe tahmini maliyetin altına düşerse Faz 1'deki %40 çekirdek kuralı gereği `INSUFFICIENT_BUDGET` koruması devreye girer.)*

---

## 4. Veri Modeli ve API Kontrat Eşleşmesi (Faz 2)

Faz 2 iş kuralları aşağıdaki veritabanı dosyaları (`01_Create_Tables_And_Indexes.sql`, `02_Seed_Initial_Data.sql`) ve API sözleşmesi (`01-AIGate-OpenAPI-Spec.yaml`) ile birebir eşleşir:

| Bileşen | İlgili Tablo / Uç Nokta | Temel Alanlar ve İş Kuralı Karşılığı |
| :--- | :--- | :--- |
| **40/60 Politika ve Şablon Yönetimi** | `policies` | `policy_id`, `department_id`, `template_name` (*Standart Kurumsal* / *Yüksek Güvenlik* / *Maliyet Odaklı*), `hard_guardrails_locked` (`1`), `owner_role` (`SEC_ADMIN` / `FIN_MGR`), `active_version_id` |
| **Politika Versiyon ve Onay Kaydı** | `policy_versions` | `policy_version_id`, `policy_id`, `target_use_case`, `routing_model`, `simulated_cost_delta_pct`, `approved_by_role` (`SEC_ADMIN` / `FIN_MGR`) |
| **"Ne Olur?" Etki Simülasyonu** | `POST /v1/policies/simulate` | Girdi: `department_id`, `role_actor` (`SEC_ADMIN` / `FIN_MGR`), `target_use_case`, `target_model` → Çıktı: `simulation_id`, `department_id`, `role_actor`, `proposed_change`, `impact_preview`, `requires_explicit_confirmation` (veya kural/yetki ihlalinde `403`) |
| **Proaktif Tavsiye Motoru** | `advisory_recommendations` & `GET /v1/advisory/recommendations` | `recommendation_id`, `department_id`, `category`, `target_role` (`SEC_ADMIN` / `FIN_MGR`), `projected_savings_pct`, `observation`, `recommendation_summary`, `projected_impact`, `one_click_action_available`, `status` (`PENDING` / `APPLIED` / `DISMISSED`) |

---

## 5. Gelecek İterasyon ve Yol Haritası Notu (v2.0 Backlog)

- **Departman Bazlı Kontrollü Anlamsal Önbellekleme (Semantic Caching):** Mevcut v1.1 mimarisinde veri gizliliği ve kullanıcılar arası bağlam sızıntısını önlemek amacıyla prompt/yanıt önbelleklemesi kapsam dışında tutulmuştur. Gelecek v2.0 iterasyonunda, aynı departman içinde tekrar eden sorgularda token maliyetini düşürmek amacıyla; yalnızca PII maskelemeden geçmiş, SEC_ADMIN ve FIN_MGR onaylı genel kullanım senaryolarında çalışan ve belirli bir geçerlilik süresine (TTL) sahip departman izole anlamsal önbellekleme katmanının eklenmesi planlanmaktadır.