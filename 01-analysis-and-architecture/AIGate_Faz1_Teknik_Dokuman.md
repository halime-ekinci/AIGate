# AIGate — Teknik İş Analizi ve Sistem Mimarisi Dokümanı (Faz 1)

| Doküman Bilgisi | Detay |
| :--- | :--- |
| **Proje Adı** | AIGate — Kurumsal Çoklu LLM Akıllı Yönlendirme, Bütçe ve Güvenlik Ağ Geçidi |
| **Hazırlayan & Rol** | Halime Ekinci — Teknik İş Analisti (Technical Business Analyst) |
| **Proje Takvimi** | 1 Ekim 2026 – 30 Kasım 2026 (Faz 1 Çekirdek) \| 1 Aralık 2026 – 3 Aralık 2026 (Faz 1 Eksik Giderme & Stabilizasyon) \| 4 Aralık 2026 – 20 Aralık 2026 (Faz 2) |
| **Mevcut Sürüm** | v1.1 (Faz 1 Çekirdek Kapsam — Uçtan Uca Tutarlı Analiz Paketi) |
| **Kapsam Özeti** | Fail-Closed PII Maskeleme, Rezervasyon/Kesinleştirme/İade (Reserve, Settle & Refund) Bütçe Kontrolü, Kural Tabanlı Yönlendirme, En Fazla 3 Denemelik Retry ve Uçtan Uca `request_id` İzlenebilirliği |

### Doküman Revizyon ve İlerleme Günlüğü

| Sürüm | Tarih | Hazırlayan | Yapılan Çalışma ve Kapsam Değişikliği |
| :--- | :--- | :--- | :--- |
| **v0.1** | 1 Ekim 2026 | Halime Ekinci | Faz 1 kapsamının açılışı, temel problemlerin ayrıştırılması ve Faz 1 / Faz 2 sınırlarının belirlenmesi. |
| **v0.2** | 18 Ekim 2026 | Halime Ekinci | İyi/kötü senaryolar, temel iş kuralları, sistem aktörleri ve SWOT analizinin oluşturulması. |
| **v0.3** | 8 Kasım 2026 | Halime Ekinci | Rezervasyon, kesinleştirme ve iade bütçe politikası, uçtan uca akış ve en fazla 3 denemelik retry kurallarının netleştirilmesi. |
| **v0.4** | 25 Kasım 2026 | Halime Ekinci | Tek tip JSON istek/yanıt zarfları ve net ayrılmış hata kodlarının (`INSUFFICIENT_BUDGET`, `PII_MASKING_FAILED`, `PROVIDER_UNREACHABLE`, `PROVIDER_TIMEOUT`) tanımlanması. |
| **v0.5** | 30 Kasım 2026 | Halime Ekinci | Faz 1 çekirdek veri modeli (`departments`, `budget_reservations`, `request_traces`), güvenlik/izlenebilirlik kuralları ve kabul kriterlerinin tamamlanması. |
| **v0.6** | 3 Aralık 2026 | Halime Ekinci | 1–3 Aralık Faz 1 stabilizasyon dönemi kapsamında eksikliklerin giderilmesi, senaryo doğrulamaları ve Faz 2 geçiş hazırlığının tamamlanması. |
| **v1.0** | 12 Aralık 2026 | Halime Ekinci | Faz 2 geçişi kapsamında kurumsal doküman yapısının standartlaştırılması ve Faz 1–Faz 2 takvim kırılımlarının hizalanması. |
| **v1.1** | 20 Aralık 2026 | Halime Ekinci | Faz 2 tamamlanırken ortak API/JSON kontratları, test senaryosu kimlikleri (`req-20261210-001`..`005`), rol kodları (`SEC_ADMIN`, `FIN_MGR`) ve SQL şemasıyla birebir son hizalama. |
---

## 1. Proje Kimliği, Çözdüğü Problem ve Değer Önerisi

### 1.1. Temel Problemler ve Faz 1 Kapsam Yaklaşımı

Faz 1 kapsamında **AIGate**, aşağıdaki dört temel çekirdek problemi ele alır:
- **Veri Güvenliği ve Gizlilik (PII Maskeleme):** Dış LLM sağlayıcılarına istek gitmeden önce hassas kişisel/kurumsal verilerin tespit edilip maskelenmesi; maskeleme başarısız olursa sistemin *fail-closed* davranarak dış çağrıyı engellemesi.
- **Bütçe ve Kota Kontrolü:** Departman bazlı bütçe sınırlarının denetlenmesi; kullanılabilir bütçe tahmini maliyetten küçükse rezervasyon açılmaması, bütçe yeterliyse tahmini tutarın rezerve edilmesi ve işlem sonucunda kesinleştirme/iade (settle/refund) uygulanması.
- **Model Yönlendirme:** İsteğin kullanım senaryosuna (`use_case`) ve tanımlı kurallara göre hedef sağlayıcı ve modelin seçilmesi; Faz 1'de kural tabanlı yönlendirme uygulanması, dinamik yönlendirme ve otomatik failover'ın Faz 2'de ele alınması.
- **Loglama ve İzlenebilirlik:** Her isteğin tekil takip kimliğiyle (`request_id`) izlenmesi; adım sonuçlarının, deneme sayısının, maliyetin ve hataların `request_traces` tablosunda kayıt altına alınması (ham prompt verisi kesinlikle loglanmaz).

---

## 2. Temel Senaryolar ve İş Kuralları (Faz 1)

### 2.1. İyi Senaryo (Happy Path)
- İstek geçerli kimlik/yetki bilgisiyle `AIGate` üzerinden alınır ve tekil `request_id` (ör. `req-20261210-001`) doğrulanır/taşınır.
- Girdi metninde tanımlı hassas veri (PII) taranır ve dış sağlayıcıya iletilmeden önce maskelenir (`pii_masked: true`).
- Tahmini maliyet hesaplanır ve departmanın anlık kullanılabilir bütçesi (`available_budget`) ile kıyaslanır; limit yeterliyse tahmini tutar rezerve edilir (`budget_reservations` kaydı `RESERVED` olarak açılır).
- Faz 1 yönlendirme kuralına göre hedef sağlayıcı ve model seçilir (ör. `gpt-4o-mini`), maskelenmiş prompt dış LLM sağlayıcısına gönderilir ve yanıt alınır.
- Gerçekleşen maliyet kesinleştirilir (`settled_amount`), fazla rezerve edilen tutar iade edilir (`refunded_amount`), rezervasyon durumu `SETTLED` olarak güncellenir, tüm adımlar `request_id` ile `request_traces` kaydına işlenir ve standart başarılı yanıt döndürülür.

### 2.2. Kötü Senaryolar (Edge Cases ve Hata Durumları)
- **Hassas Veri Maskeleme Hatası (`PII_MASKING_FAILED`):** PII tarama/maskeleme adımı güvenle tamamlanamazsa dış modele istek gönderilmez; bütçe rezervasyonu açılmaz, istek reddedilir ve hata `request_traces` tablosuna kaydedilir.
- **Bütçe / Kota Aşımı (`INSUFFICIENT_BUDGET`):** Kullanılabilir bütçe tahmini maliyetten küçükse (örnek senaryoda kullanılabilir bütçe `10.00` iken tahmini maliyet `15.00` ise) rezervasyon açılmadan istek reddedilir ve `request_traces` tablosuna kaydedilir.
- **Sağlayıcı Erişim Hatası (`PROVIDER_UNREACHABLE`):** Dış LLM sağlayıcısına erişilemezse en fazla `3` deneme yapılır; 3. deneme sonunda da başarısızsa açık bütçe rezervasyonu serbest bırakılır (`budget_reservation_released: true`, status `RELEASED`) ve standart hata zarfı döndürülür.
- **Sağlayıcı Zaman Aşımı (`PROVIDER_TIMEOUT`):** Dış LLM sağlayıcısı tanımlı zaman aşımı süresi içinde yanıt vermezse en fazla `3` deneme yapılır; 3. deneme sonunda da zaman aşımı sürerse açık bütçe rezervasyonu serbest bırakılır (`budget_reservation_released: true`, status `RELEASED`) ve standart hata zarfı döndürülür.
- **İzlenebilirlik Kaybı:** Başarılı veya hatalı her istekte `request_id` bazlı kayıt üretilmesi zorunludur; ham prompt metni hiçbir koşulda kaydedilmez.

### 2.3. Temel İş Kuralları (Faz 1)
- **Maskeleme Önceliği (Fail-Closed):** Dış LLM çağrısı, PII kontrol ve maskeleme adımından hatasız geçmeden başlatılamaz.
- **Kota ve Rezervasyon Denetimi:** Kullanılabilir bütçe tahmini maliyetin altındaysa rezervasyon açılmaz ve `INSUFFICIENT_BUDGET` döner. Bütçe yeterliyse tahmini tutar rezerve edilir; işlem başarılı olursa gerçek maliyet kesinleşip fark iade edilir, 3 denemede başarısız olursa rezervasyon serbest bırakılır.
- **Kontrollü Yeniden Deneme (Max 3 Retry):** Dış sağlayıcı erişim hatası veya zaman aşımında en fazla `3` deneme yapılır.
- **İzlenebilirlik Zorunluluğu:** Her istek tekil `request_id` taşır; karar, deneme sayısı, gecikme ve hata adımları `request_traces` tablosunda tutulur. Ham prompt loglanmaz.
- **Faz Sınırı:** Dinamik yönlendirme, otomatik failover, 40/60 hibrit yönetişim, etki simülasyonu ve proaktif tavsiye motoru Faz 2 kapsamındadır.

---

## 3. Sistem Aktörleri ve Sorumlulukları (Faz 1)

- **İstemci Uygulama / Çağrıcı (Client):** Geçerli kimlik/yetki bilgisiyle `AIGate` üzerinden LLM isteği gönderir; standart başarılı yanıtı veya standart hata zarfını alır.
- **AIGate Çekirdek (Gateway):** Gelen istek için `request_id` taşır/doğrular; fail-closed PII maskeleme ve bütçe rezervasyon/kesinleştirme/iade süreçlerini yönetir, Faz 1 kuralına göre hedef modeli seçer, en fazla 3 denemelik retry ve hata yönetimini uygular, süreci `request_traces` kaydına işler.
- **Dış LLM Sağlayıcısı (LLM Provider):** `AIGate` tarafından yönlendirilen maskelenmiş isteği işler; model yanıtını, erişim hatasını veya zaman aşımı durumunu döner.
- **Yönetici / Operasyon (`SEC_ADMIN` / `FIN_MGR` / Ops):** Departman bütçelerini, uyarı eşiklerini, politikaları ve yönlendirme kurallarını yönetir; `request_traces` ve hata kayıtlarını denetler.

---

## 4. Stratejik Değerlendirme, SWOT Analizi ve Fazlama Kararları

Projenin **1 Ekim 2026 – 30 Kasım 2026** Faz 1 çekirdek geliştirme, **1 Aralık 2026 – 3 Aralık 2026** Faz 1 eksik giderme/stabilizasyon ve **4 Aralık 2026 – 20 Aralık 2026** Faz 2 takvimi içerisinde test edilebilir ve tutarlı bir mimari olarak ele alınabilmesi için kararlar **İş Değeri, Geliştirme Maliyeti, Dış Bağımlılık ve Operasyonel Risk** kriterlerine göre şekillendirilmiştir.

### 4.1. SWOT Analizi (AIGate Kurumsal Konumlandırma)

- **Güçlü Yönler (Strengths):**
  - Hassas verilerin (PII) dış LLM sağlayıcılarına ulaşmadan *fail-closed* ağ geçidi katmanında temizlenmesi.
  - Rezervasyon, kesinleştirme ve iade akışıyla departman bütçelerinin korunması.
  - Tekil `request_id` ve standart JSON hata zarfıyla uçtan uca izlenebilirlik.
- **Zayıf Yönler (Weaknesses):**
  - Her istekte yapılan PII taraması ve bütçe kontrolünün uçtan uca yanıt süresine (`latency_ms`) ek yük getirmesi.
  - Faz 1'de kural tabanlı yönlendirme kullanılması nedeniyle anlık sağlayıcı kesintilerinde otomatik failover bulunmaması.
- **Fırsatlar (Opportunities):**
  - Kurum içi farklı uygulamaların dağınık LLM çağrılarını tek merkezde toplayarak denetim ve maliyet yönetimi sağlaması.
  - Faz 2'deki 40/60 hibrit yönetişim, "Ne Olur?" etki simülasyonu ve proaktif tavsiye motoruyla kurumsal karar desteğine genişleyebilmesi.
- **Tehditler (Threats):**
  - Dış LLM sağlayıcılarındaki API kesintileri, hız sınırları ve zaman aşımları.
  - Eşzamanlı isteklerde bütçe bakiyesinin tutarsız güncellenmesi (race condition) veya PII desenlerinin atlatılmaya çalışılması.

### 4.2. Faz 1 vs. Faz 2 Karar Matrisi ve Bütçe Politikası

- **Faz 1 Çekirdek Kapsamı (1 Ekim 2026 – 30 Kasım 2026):**
  - Kimlik/yetki doğrulama ve tekil `request_id` taşıma.
  - *Fail-closed* PII tespit ve maskeleme (`PII_MASKING_FAILED`).
  - Ön bütçe kontrolü ve **Rezervasyon, Kesinleştirme ve İade (Reserve, Settle & Refund)** mekanizması: Kullanılabilir bütçe tahmini maliyeti karşılamıyorsa rezervasyon açılmadan doğrudan `INSUFFICIENT_BUDGET` döner. Bakiye yeterliyse tahmini tutar rezerve edilir; işlem başarılıysa gerçekleşen maliyet kesinleştirilir ve fazla tutar iade edilir; 3 denemede başarısız olursa rezervasyon serbest bırakılır.
  - Kural tabanlı model yönlendirme ve dış sağlayıcı erişim/zaman aşımı hatalarında en fazla **3 denemelik retry**.
  - `request_traces` üzerinden izlenebilirlik (ham prompt kaydı olmadan).
- **Faz 1 Eksik Giderme ve Stabilizasyon (1 Aralık 2026 – 3 Aralık 2026):**
  - Faz 1 uçtan uca senaryo doğrulamaları, tespit edilen analiz/kural eksikliklerinin giderilmesi ve Faz 2 geçiş hazırlığı.
- **Faz 2 Genişleme Kapsamı (4 Aralık 2026 – 20 Aralık 2026):**
  - 40/60 hibrit yönetişim (%40 değiştirilemez çekirdek, %60 rol bazlı esnek alan: `SEC_ADMIN` ve `FIN_MGR`), hazır politika şablonları, "Ne Olur?" etki simülasyonu ve proaktif tavsiye motoru.

---

## 5. Uçtan Uca İstek Akışı, Retry ve Hata Yönetimi (Faz 1)

### 5.1. Standart İstek İşleme Sırası (İyi Senaryo Akışı)
1. **İstek Alımı ve `request_id`:** İstemciden `request_id`, `department_id`, `user_id`, `use_case`, `prompt` ve `max_tokens` ile gelen istek doğrulanır.
2. **PII Tespit ve Maskeleme (Fail-Closed):** İstek metnindeki hassas veriler maskelenir; maskeleme hatasında dış sağlayıcı çağrılmadan `PII_MASKING_FAILED` döner.
3. **Ön Bütçe Kontrolü ve Rezervasyon:** Tahmini maliyet ile departmanın kullanılabilir bütçesi karşılaştırılır; yetersizse rezervasyon açılmadan `INSUFFICIENT_BUDGET` döner, yeterliyse tahmini tutar rezerve edilir.
4. **Kural Tabanlı Yönlendirme ve Sağlayıcı Çağrısı:** Faz 1 kuralına göre hedef model seçilir ve maskelenmiş prompt dış LLM sağlayıcısına gönderilir (gerektiğinde en fazla 3 denemeye kadar retry uygulanır).
5. **Kesinleştirme / İade ve İzlenebilirlik:** Sağlayıcı yanıtı alındığında gerçek maliyet kesinleştirilir, fazla rezervasyon iade edilir, standart başarılı yanıt döner ve tüm adımlar `request_id` ile `request_traces` kaydına işlenir.

### 5.2. Retry, Zaman Aşımı ve Hata Davranışı (Kötü Senaryo Kuralları)
- **Kontrollü Retry ve Zaman Aşımı Sınırı (10 sn / En Fazla 3 Deneme):** Dış LLM sağlayıcısına gönderilen her bir tekil istek için zaman aşımı süresi **10 saniye (`10000 ms`)** olarak uygulanır. Sağlayıcıya erişim hatası (`PROVIDER_UNREACHABLE`) veya 10 saniyelik zaman aşımı (`PROVIDER_TIMEOUT`) oluştuğunda geçici dalgalanmaları tolere etmek için en fazla **3 deneme** (1 ilk istek + 2 tekrar deneme) yapılır; 3 denemenin tamamı zaman aşımına uğradığında toplam bekleme süresi yaklaşık **30 saniye** ile sınırlandırılır ve işlem hatayla sonlandırılır.
- **Rezervasyonun Serbest Bırakılması:** 3 deneme sonunda erişim hatası veya zaman aşımı oluşursa açılmış bütçe rezervasyonu serbest bırakılır (`budget_reservation_released: true`, status `RELEASED`).
- **Standart Hata Zarfı:** Tüm hata durumları `request_id`, `status: "error"` ve `error: {code, message, retryable, details}` yapısıyla standart biçimde döner ve `request_traces` tablosuna kaydedilir.

---

## 6. Standart API ve JSON Kontratları (Faz 1)

> **Not:** Aşağıdaki JSON blokları API ve Postman doğrulama senaryoları için örnek kontrat değerlerini gösterir; veritabanı başlangıç verileri (`02_Seed_Initial_Data.sql`) farklı başlangıç seed satırları içerir.

### 6.1. İstek Gövdesi (`POST /v1/gateway/completions`)
```json
{
  "request_id": "req-20261210-001",
  "department_id": "DEPT-IK-01",
  "user_id": "USR-1042",
  "use_case": "document_summary",
  "prompt": "Müşteri Ahmet Yılmaz (Tel: 0555 123 45 67) ile yapılan görüşme notunu özetle.",
  "max_tokens": 500
}
```

### 6.2. Başarılı Yanıt Zarfı (200 OK — req-20261210-001)
```json
{
  "request_id": "req-20261210-001",
  "status": "success",
  "department_id": "DEPT-IK-01",
  "user_id": "USR-1042",
  "model_used": "gpt-4o-mini",
  "pii_masked": true,
  "output": "Görüşme notunun özeti: Müşteri ile yapılan görüşmede talep ve sonraki adımlar netleştirilmiştir.",
  "usage": {
    "prompt_tokens": 38,
    "completion_tokens": 22,
    "total_tokens": 60,
    "estimated_cost": 15.00,
    "settled_cost": 12.40,
    "refunded_amount": 2.60
  },
  "latency_ms": 640
}
```

### 6.3. Standart Hata Zarfı Örnekleri
Senaryo A — Yetersiz Bütçe (402 / INSUFFICIENT_BUDGET — req-20261210-002)
```json
{
  "request_id": "req-20261210-002",
  "status": "error",
  "error": {
    "code": "INSUFFICIENT_BUDGET",
    "message": "Kullanılabilir bütçe tahmini işlem maliyetini karşılamıyor.",
    "retryable": false,
    "details": {
      "department_id": "DEPT-IK-01",
      "available_budget": 10.00,
      "estimated_cost": 15.00,
      "reservation_created": false
    }
  },
  "latency_ms": 18
}
```

Senaryo B — PII Maskeleme Hatası (422 / PII_MASKING_FAILED — req-20261210-003)
```json
{
  "request_id": "req-20261210-003",
  "status": "error",
  "error": {
    "code": "PII_MASKING_FAILED",
    "message": "Hassas veri maskeleme işlemi tamamlanamadığı için istek fail-closed kuralıyla durduruldu.",
    "retryable": false,
    "details": {
      "department_id": "DEPT-IK-01",
      "external_provider_called": false,
      "fail_closed": true
    }
  },
  "latency_ms": 24
}
```

Senaryo C — Sağlayıcı Erişim Hatası (502 / PROVIDER_UNREACHABLE — req-20261210-004)
```json
{
  "request_id": "req-20261210-004",
  "status": "error",
  "error": {
    "code": "PROVIDER_UNREACHABLE",
    "message": "Hedef LLM sağlayıcısına 3 deneme sonunda erişilemedi; bütçe rezervasyonu serbest bırakıldı.",
    "retryable": true,
    "details": {
      "department_id": "DEPT-IK-01",
      "provider": "openai",
      "model": "gpt-4o-mini",
      "attempts_made": 3,
      "budget_reservation_released": true,
      "released_amount": 15.00
    }
  },
  "latency_ms": 3120
}
```

Senaryo D — Sağlayıcı Zaman Aşımı (504 / PROVIDER_TIMEOUT — req-20261210-005)
```json
{
  "request_id": "req-20261210-005",
  "status": "error",
  "error": {
    "code": "PROVIDER_TIMEOUT",
    "message": "Hedef LLM sağlayıcısından belirlenen süre içinde yanıt alınamadı; bütçe rezervasyonu serbest bırakıldı.",
    "retryable": true,
    "details": {
      "department_id": "DEPT-IK-01",
      "provider": "openai",
      "model": "gpt-4o-mini",
      "timeout_ms": 10000,
      "attempts_made": 3,
      "budget_reservation_released": true,
      "released_amount": 15.00
    }
  },
  "latency_ms": 30180
}
```

## 7. Veri Modeli ve Temel Tablolar (Faz 1 & Faz 2 Bütünleşik)

Faz 1 ve Faz 2 gereksinimlerini uçtan uca desteklemek, bütçe rezervasyon/kesinleştirme/iade yaşam döngüsünü tutarlı yönetmek, politika versiyonlarını izlemek ve her isteği tekil `request_id` üzerinden denetlemek için ilişkisel veri modeli altı temel tablo üzerine kurulur. Amaç; eşzamanlı işlemlerde veri tutarsızlığını önlemek, hata/red nedenlerini netleştirmek ve ham prompt verisini veritabanına yazmamaktır.

### 7.1. `departments` (Departman Bütçe ve Eşik Tablosu)
Departman bazlı aylık bütçe limitini, anlık kullanılabilir bakiyeyi ve yumuşak uyarı eşik yüzdesini tutar.
- **Temel Alanlar:** `department_id` (PK), `department_name`, `monthly_budget_limit`, `available_budget`, `soft_alert_threshold_pct` (varsayılan `80`), `created_at`.
- **Çalışma Kuralı:** İstek gelmeden önce tahmini maliyet ile `available_budget` karşılaştırılır. Kullanılabilir bütçe tahmini maliyetten küçükse (örnek senaryoda 10.00 < 15.00) rezervasyon açılmadan doğrudan `INSUFFICIENT_BUDGET` döner. Bütçe yeterliyse ilgili tutar için rezervasyon kaydı oluşturulur ve işlem sonucuna göre kesinleştirme, iade veya serbest bırakma uygulanır.
- **Eşzamanlılık Notu:** Aynı departmandan gelen eşzamanlı isteklerde bakiyenin tutarsız güncellenmesini önlemek için bakiye ve rezervasyon işlemleri atomik/kilitli (`transaction` / satır kilidi) yürütülür.

### 7.2. `policies` ve `policy_versions` (40/60 Yönetişim ve Politika Versiyon Tabloları)
Departman politikalarının şablon bilgisini, değiştirilemez çekirdek kilidini (`hard_guardrails_locked = 1`), rol sahipliğini (`SEC_ADMIN` / `FIN_MGR`) ve onaylanan sürüm geçmişini tutar.
- **Temel Alanlar (`policies`):** `policy_id` (PK), `department_id` (FK), `template_name`, `hard_guardrails_locked` (`1`), `owner_role` (`SEC_ADMIN` / `FIN_MGR`), `active_version_id`, `updated_at`.
- **Temel Alanlar (`policy_versions`):** `policy_version_id` (PK), `policy_id` (FK), `target_use_case`, `routing_model`, `simulated_cost_delta_pct`, `approved_by_role` (`SEC_ADMIN` / `FIN_MGR`), `created_at`.
- **Çalışma Kuralı:** Faz 1'de tanımlı kurallara göre hedef model seçilir; Faz 2'de etki simülasyonu sonrasında onaylanan değişiklikler yeni politika versiyonu olarak kayıt altına alınır ve `%40` sabit güvenlik/finans çekirdeği (`hard_guardrails_locked = 1`) devre dışı bırakılamaz.

### 7.3. `budget_reservations` (Bütçe Rezervasyon, Kesinleştirme ve İade Tablosu)
Her `request_id` için ayrılan ön rezervasyon tutarını, gerçekleşen kesinleşmiş tutarı (`settled_amount`), iade edilen farkı (`refunded_amount`) ve rezervasyon durumunu (`RESERVED`, `SETTLED`, `RELEASED`) izler.
- **Temel Alanlar:** `reservation_id` (PK), `department_id` (FK), `request_id` (FK, UNIQUE), `reserved_amount`, `settled_amount`, `refunded_amount`, `status` (`RESERVED` / `SETTLED` / `RELEASED`), `updated_at`.
- **Çalışma Kuralı:** PII maskeleme başarısız olursa (`PII_MASKING_FAILED`) rezervasyon açılmadan istek reddedilir. Bütçe kontrolü geçtiğinde kayıt `RESERVED` olarak açılır; çağrı başarılı tamamlanırsa gerçekleşen maliyet `settled_amount` olarak kesinleştirilir ve fazla tutar `refunded_amount` olarak iade edilip durum `SETTLED` yapılır. Dış sağlayıcı çağrısı sonrasında 3 denemelik retry sonunda `PROVIDER_UNREACHABLE` veya `PROVIDER_TIMEOUT` oluşursa açık rezervasyon serbest bırakılır (`RELEASED`, `budget_reservation_released: true`).

### 7.4. `request_traces` ve `advisory_recommendations` (İzlenebilirlik ve Tavsiye Tabloları)
`AIGate` üzerinden geçen isteklerin tekil `request_id` ile uçtan uca iz kaydını ve Faz 2 proaktif optimizasyon önerilerini tutar.
- **Temel Alanlar (`request_traces`):** `request_id` (PK), `department_id` (FK), `policy_version_id` (FK, nullable), `user_id`, `use_case`, `provider_model`, `pii_masked` (`0`/`1`), `prompt_tokens`, `completion_tokens`, `attempt_count` (`1..3`), `status` (`SUCCESS` / `ERROR`), `error_code`, `latency_ms`, `created_at`.
- **Temel Alanlar (`advisory_recommendations`):** `recommendation_id` (PK), `department_id` (FK), `category`, `target_role` (`SEC_ADMIN` / `FIN_MGR`), `projected_savings_pct`, `status` (`PENDING` / `APPLIED` / `DISMISSED`), `created_at`.
- **Çalışma Kuralı:** Başarılı veya hatalı tüm istekler `request_id` ile `request_traces` tablosuna işlenir; **ham prompt içeriği hiçbir koşulda loglanmaz** (yalnızca sayısal token metrikleri tutulur). Geçmiş iz verileri üzerinden üretilen maliyet düşürme ve kota dengeleme önerileri `advisory_recommendations` tablosunda izlenir.

---

## 8. Güvenlik, İzlenebilirlik ve Operasyonel Kontroller (Faz 1)

### 8.1. Kimlik Doğrulama ve Anahtar İzolasyonu
- Dış LLM sağlayıcılarına ait gerçek API anahtarları istemci uygulamalara dağıtılmaz; yalnızca `AIGate` sunucu katmanında güvenli ortam değişkenleri veya gizli anahtar deposunda tutulur.
- İstemci uygulamalar `AIGate` uç noktalarına yalnızca kendilerine tanımlanmış yetkili erişim mekanizmalarıyla bağlanır; geçersiz veya yetkisiz istekler dış sağlayıcıya yönlendirilmeden ağ geçidi katmanında standart hata zarfıyla (`status: "error"`) reddedilir.

### 8.2. Veri Gizliliği ve Log Güvenliği
- **Fail-Closed Maskeleme Güvencesi:** PII tarama ve maskeleme mekanizması çalışmadığında veya beklenmeyen hata verdiğinde istek dış sağlayıcıya iletilmez ve `PII_MASKING_FAILED` hatası döner.
- **Ham Prompt Kayıt Yasağı:** Dış modele gitmesi engellenen veya maskelenen hassas verilerin içeride birikmesini önlemek amacıyla `request_traces` ve sistem loglarına ham prompt metni kesinlikle yazılmaz; yalnızca `request_id`, `department_id`, `user_id`, `use_case`, `provider_model`, `pii_masked`, `attempt_count`, `status`, `error_code`, `latency_ms` ve `policy_version_id` gibi izlenebilirlik alanları tutulur.

### 8.3. İzlenebilirlik (Observability) ve Operasyonel Takip
- İstemciye dönen yanıt zarfındaki `request_id` ile sistem loglarındaki, `request_traces` tablosundaki ve `budget_reservations` tablosundaki kayıtlar birebir eşleşir.
- Her istek için toplam yanıt süresi (`latency_ms`), dış sağlayıcıya yapılan deneme sayısı (`attempt_count`, en fazla `3`), bütçe rezervasyonunun durumu (`RESERVED`, `SETTLED`, `RELEASED`) ve standart hata kodları (`INSUFFICIENT_BUDGET`, `PII_MASKING_FAILED`, `PROVIDER_UNREACHABLE`, `PROVIDER_TIMEOUT`) tutarlı biçimde izlenir.

---

## 9. Faz 1 Yol Haritası, Kabul Kriterleri ve Faz 2 Geçişi

### 9.1. Çalışma Takvimi ve Aşamalı İlerleme
- **Aşama 1 — Problem, Senaryo ve Kontrat Tasarımı (1 Ekim 2026 – 31 Ekim 2026):** Temel problemlerin ayrıştırılması, iyi/kötü senaryoların ve iş kurallarının belirlenmesi, tek tip JSON istek/yanıt ve hata zarfı kontratlarının (`req-20261210-001`..`005`) netleştirilmesi.
- **Aşama 2 — Veri Modeli ve Çekirdek Akış Kurgusu (1 Kasım 2026 – 30 Kasım 2026):** İlişkisel veri modeli tablolarının kurgulanması; fail-closed PII, rezervasyon/kesinleştirme/iade bütçe akışı ve en fazla 3 denemelik retry kurallarının bağlanması.
- **Aşama 3 — Faz 1 Eksik Giderme ve Stabilizasyon (1 Aralık 2026 – 3 Aralık 2026):** Yetersiz bakiye (`INSUFFICIENT_BUDGET`), fail-closed PII hatası (`PII_MASKING_FAILED`), 3 deneme sonunda erişim/zaman aşımı hataları (`PROVIDER_UNREACHABLE`, `PROVIDER_TIMEOUT`) ve başarılı akışın uçtan uca doğrulanması; tespit edilen analiz ve kontrat eksikliklerinin giderilerek Faz 2'ye hazır hale getirilmesi.
- **Aşama 4 — Faz 2 Kurumsal Yönetişim ve Tavsiye Katmanı (4 Aralık 2026 – 20 Aralık 2026):** 40/60 hibrit yönetişim, rol bazlı politika delegasyonu (`SEC_ADMIN` / `FIN_MGR`), "Ne Olur?" politika etki simülasyonu ve proaktif tavsiye motoru analizinin tamamlanması.

### 9.2. Faz 1 Kabul Kriterleri
- **PII Güvenliği:** Hassas veri maskeleme adımı tamamlanmadan veya hata verdiğinde dış LLM çağrısı yapılmamalı ve `PII_MASKING_FAILED` dönmelidir.
- **Bütçe ve Rezervasyon Tutarlılığı:** Kullanılabilir bütçe tahmini maliyeti karşılamadığında (örnek senaryoda 10.00 kullanılabilir bütçe varken 15.00 tahmini maliyetli istekte) rezervasyon açılmadan `INSUFFICIENT_BUDGET` dönmelidir; bütçe yeterliyse rezervasyon açılmalı, başarılı çağrıda kesinleştirme (`SETTLED`) ve iade (`refunded_amount`) yapılmalı, 3 denemelik retry sonunda başarısızlıkta rezervasyon serbest bırakılmalıdır (`RELEASED`, `budget_reservation_released: true`).
- **Kontrollü Retry Sınırı:** Dış LLM sağlayıcısına erişim hatasında (`PROVIDER_UNREACHABLE`) veya zaman aşımında (`PROVIDER_TIMEOUT`) en fazla `3` deneme yapılmalı, 3. deneme sonunda ilgili hata zarfı üretilmeli ve varsa bütçe rezervasyonu serbest bırakılmalıdır.
- **Uçtan Uca İzlenebilirlik:** Her istek tekil bir `request_id` taşımalı; yanıt zarfı, `request_traces` ve `budget_reservations` kayıtları tutarlı biçimde izlenebilmeli ve ham prompt hiçbir koşulda loglanmamalıdır.

### 9.3. Faz 2 Geçiş Notu
Faz 1'in kararlı ve test edilebilir şekilde tamamlanmasının ardından **Faz 2**'de; **%40 değiştirilemez güvenlik/finans çekirdeği ve %60 esnek konfigürasyon alanından oluşan 40/60 Hibrit Yönetişim**, **`SEC_ADMIN` ve `FIN_MGR` rol bazlı yetki ayrımı**, değişiklik öncesi geçmiş `request_traces` verilerine dayanan **"Ne Olur?" Politika Etki Simülasyonu** ve **Proaktif Tavsiye Motoru** devreye alınacaktır.