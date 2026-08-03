# GoodbyeDPI-Turkey-Tray

Türkiye için DPI atlatma aracı **GoodbyeDPI**'ın Türkiye uyarlamasına, sistem tepsisinden (saat yanı) tek tıkla **aç/kapat** yapabilen küçük bir arayüz eklenmiş halidir.

> **Bu bir fork'tur.** Kodun ve `.cmd` dosyalarının tamamı orijinal projelere aittir. Bu depoya benim eklediğim tek şey `gdpi-tray.ps1` ve `GoodbyeDPI Tray.vbs` dosyalarıdır (tepsi arayüzü). Diğer her şey aşağıdaki projelerden olduğu gibi alınmıştır.

## Kaynak / Teşekkür

- **GoodbyeDPI** — asıl proje, [ValdikSS/GoodbyeDPI](https://github.com/ValdikSS/GoodbyeDPI)
- **Türkiye uyarlaması** — [cagritaskn/GoodbyeDPI-Turkey](https://github.com/cagritaskn/GoodbyeDPI-Turkey)

Lisans: **Apache 2.0**. Orijinal lisans ve bildirim dosyaları `licenses/` klasöründe olduğu gibi korunmuştur.

---

## Bu fork'a eklenen: Tepsi (Tray) arayüzü

Orijinal projede GoodbyeDPI'ı açıp kapatmak için `.cmd` dosyalarını elle çalıştırmak gerekiyordu. Bu fork, GoodbyeDPI **Windows servisi olarak kuruluysa** onu saatinin yanındaki bir ikondan yönetmeni sağlar.

### Kullanım

1. Önce GoodbyeDPI'ı servis olarak kur: `service_install_dnsredir_turkey.cmd` dosyasına **sağ tık → Yönetici olarak çalıştır**. (Bu adım orijinal projeden, bir kez yapılır.)
2. Ardından **`GoodbyeDPI Tray.vbs`** dosyasına çift tıkla. Saatinin yanında bir ikon çıkar.

İkona **sağ tıkla**:

- **Durum** satırı — açık mı kapalı mı gösterir
- **Aç / Kapat** — servisi başlatır veya durdurur (Windows yönetici onayı ister)
- **Profil (ayar) seç** — farklı GoodbyeDPI ayarları arasında geçiş yapar (aşağıya bakın)
- **Windows ile birlikte başlat** — işaretlersen her açılışta tepsi ikonu hazır gelir
- **Çıkış** — sadece tepsi arayüzünü kapatır (GoodbyeDPI'ı değil)

İkona **çift tıklamak** da doğrudan aç/kapat yapar.

İkon renkleri: 🟢 açık · 🔴 kapalı · 🟡 geçiş anı · ⚪ servis kurulu değil.

### Profil (ayar) seçme

Her internet servis sağlayıcısı (ISS) farklı bir DPI yöntemi kullandığından, tek bir ayar herkeste çalışmaz. Sağ tık menüsündeki **Profil (ayar) seç** alt menüsü, `turkey_dnsredir*.cmd` dosyalarındaki 7 farklı ayarı sunar:

| # | Profil | Argümanlar |
|---|--------|-----------|
| 1 | Varsayılan | `-5 --set-ttl 5` + Yandex DNS |
| 2 | Sadece TTL 3 | `--set-ttl 3` |
| 3 | Basit | `-5` |
| 4 | TTL 3 + DNS | `--set-ttl 3` + Yandex DNS |
| 5 | (-5) + DNS | `-5` + Yandex DNS |
| 6 | (-9) + DNS | `-9` + Yandex DNS |
| 7 | Agresif | `-9` |

Bir profile tıklayınca arayüz servisi durdurur, siler ve seçilen ayarla yeniden kurup başlatır — hepsi **tek yönetici (UAC) onayıyla**. Aktif profil menüde işaretli (✓) görünür. Servis hiç kurulu değilse bir profil seçmek onu kurar. Hangisinin işe yaradığını bulmak için sırayla deneyebilirsiniz (örn. `1 → 3 → 7 → 5 → 6`).

### Notlar

- Tepsi arayüzü GoodbyeDPI'ı **Windows servisi** olarak yönetir. Servis kurulu değilse **Profil (ayar) seç** menüsünden bir profil seçerek kurabilirsiniz.
- Aç/kapat işlemi Windows servisi başlatıp durdurduğu için her seferinde yönetici (UAC) onayı çıkar. Bu normaldir.
- Arayüz ek bir program kurmaz; Windows'un yerleşik PowerShell'ini kullanır.

---

## Orijinal kullanım (arayüzsüz)

Tepsi arayüzünü kullanmak istemezsen orijinal yöntemler aynen geçerlidir. Ayrıntılı Türkçe anlatım için **`README-BENİ OKU.txt`** dosyasına bak. Kısaca:

- **Servis olarak (önerilen):** `service_install_dnsredir_turkey.cmd` → yönetici olarak çalıştır. Her açılışta otomatik çalışır.
- **Tek seferlik:** `turkey_dnsredir.cmd` → yönetici olarak çalıştır. Pencere kapanınca durur.
- **Kaldırmak için:** `service_remove.cmd` → yönetici olarak çalıştır.

> **Kaspersky uyarısı:** Kaspersky antivirüs GoodbyeDPI'ın çalışmasını engeller. Ayrıntı `README-BENİ OKU.txt` içinde.
