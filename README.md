# Rahat 🌿

**Windows için rahatlık paneli.** "Şu ayar neredeydi?", "İnternet neden gitti?", "Bilgisayar neden yavaşladı?" stresini tek bir küçük pencerede bitirir.

Ücretsiz, açık kaynak, kurulum gerektirmez, hiçbir veri toplamaz.

## Neler yapar?

**Temizlik ve Onarım**
- Geçici dosyaları temizler (1 günden eskiler; açık programlara dokunmaz)
- Geri dönüşüm kutusunu boşaltır (önce sorar)
- İnternet ve DNS durumunu test eder, sorun varsa ne yapacağını söyler
- DNS önbelleğini temizler
- Dosya uzantılarını ve gizli dosyaları tek tıkla gösterir/gizler
- Donan Dosya Gezgini'ni (görev çubuğu, masaüstü) yeniden başlatır
- RAM, disk ve açık kalma süresine bakıp akıllı öneriler verir

**Kısayollar:** Görev Yöneticisi, Windows Update, Başlangıç uygulamaları, Depolama, Ağ, Güç, Ses, Ekran, Aygıt Yöneticisi, Disk Yönetimi, Yazıcılar ve daha fazlası, tek yerde.

**Mola ve Nefes**
- 20-20-20 göz dinlendirme hatırlatıcısı (süreyi sen seçersin, sağ alttaki simgede sessizce çalışır)
- 1 dakikalık rehberli nefes egzersizi

## İndirme ve kullanma

1. [Releases](../../releases) sayfasından **Rahat.exe** dosyasını indir.
2. Çift tıkla. Bu kadar.

> **"Windows bilgisayarınızı korudu" uyarısı çıkarsa:** Rahat henüz dijital olarak imzalı değil, bu yüzden SmartScreen yeni programlarda uyarı gösterir. **Ek bilgi → Yine de çalıştır** de. Güvenmek istemezsen kaynak kod bu depoda, her satırı okunabilir.
>
> Bazı antivirüsler, bu tür paketlenmiş `.exe` dosyalarına yanlış alarm verebilir. Bu durumda **Rahat-betik.zip** dosyasını indirip içindeki `Baslat.bat` dosyasına çift tıkla; aynı program, paketlenmemiş hâliyle çalışır.

## Gizlilik ve güvenlik

- Hiçbir şey **kurmaz**, hiçbir veri **toplamaz veya göndermez**.
- Yalnızca **"İnternet bağlantısını test et"** düğmesine bastığında `1.1.1.1` ve `www.microsoft.com` adreslerine bağlanır.
- Yaptığı her işlem pencerenin altındaki kutuya yazılır.
- Kayıt defterine yalnızca kendi Dosya Gezgini ayar düğmelerinin değerini yazar (kullanıcı hesabına özel, `HKCU`).
- Silme işlemleri yalnızca Temp klasörü ve geri dönüşüm kutusuyla sınırlıdır; ikisi de açıkça yazılıdır.
- Yönetici izni **istemez**. DNS temizleme ve Windows Temp için isteğe bağlı olarak "Yönetici olarak yeniden başlat" düğmesi vardır.

## Kaynaktan çalıştırma

Gereksinimler: Windows 10 veya 11 (Windows PowerShell 5.1 hazır gelir).

```powershell
git clone https://github.com/sencernazlikol/rahat-windows.git
cd rahat-windows
.\Baslat.bat
```

## Kendi .exe dosyanı derleme

Depoda hazır bir GitHub Actions iş akışı var. Bir sürüm etiketi göndermen yeterli; `Rahat.exe` ve `Rahat-betik.zip` otomatik derlenip **Releases** sayfasına yüklenir:

```bash
git tag v1.0.0
git push origin v1.0.0
```

Elle derlemek istersen ([ps2exe](https://github.com/MScholtes/PS2EXE) ile):

```powershell
Install-Module ps2exe -Scope CurrentUser
Invoke-ps2exe src\Rahat.ps1 dist\Rahat.exe -noConsole -STA -DPIAware -title Rahat
```

## Klasör yapısı

```text
rahat-windows/
├── src/
│   └── Rahat.ps1          # programın tamamı
├── .github/
│   ├── workflows/
│   │   ├── ci.yml         # her push'ta sözdizimi denetimi
│   │   └── release.yml    # etiketle .exe derle ve yayınla
│   └── ISSUE_TEMPLATE/
├── Baslat.bat             # çift tıkla çalıştır
├── LICENSE
└── README.md
```

## Katkıda bulunma

Fikir, hata bildirimi ve pull request'ler çok değerli. Yeni bir düğme eklemek için `src/Rahat.ps1` içindeki `Add-ActionRow` satırlarına bakman yeterli; her işlem küçük bir fonksiyon.

Aklımdaki fikirler: İngilizce dil desteği, Windows açılışında otomatik başlatma seçeneği, karanlık tema.

## Lisans

[MIT](LICENSE)
