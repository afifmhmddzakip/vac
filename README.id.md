# OpenVAC

![OpenVAC — empat kabel audio virtual independen untuk Windows 10/11](docs/assets/openvac-banner.png)

> Bahasa lain: [English](README.md) | **Bahasa Indonesia**

[![Lisensi: MIT](https://img.shields.io/badge/lisensi-MIT-22C55E?style=flat-square)](LICENSE)
[![Platform: Windows 10/11 x64](https://img.shields.io/badge/platform-Windows%2010%2F11%20x64-0078D6?style=flat-square)](#endpoint)
[![Tanda tangan driver: build dev test-signed](https://img.shields.io/badge/tanda%20tangan%20driver-test--signed%20dev%20build-F59E0B?style=flat-square)](docs/SIGNING.md)
[![Tes: 16/16 PASS](https://img.shields.io/badge/tes-16%2F16%20PASS-22C55E?style=flat-square)](#status-pengujian)

**OpenVAC** adalah driver *virtual audio cable* open-source untuk Windows
10/11 (x64). Driver ini membuat empat kabel independen — **Alpha**, **Beta**,
**Charlie**, dan **Delta**. Audio yang diputar ke endpoint *playback* sebuah
kabel diteruskan ke endpoint *recording* kabel yang sama, dan tidak pernah
muncul di kabel lain.

Driver ini berbasis [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT) dan tidak memuat atau mendistribusikan ulang binary dari driver *virtual
audio cable* closed-source lainnya.

> [!WARNING]
> **Rilis v1.0 adalah build pengembangan bertanda tangan tes (*test-signed*).**
> Driver ini tidak akan dimuat di mesin dengan Secure Boot aktif. Lihat
> [Penandatanganan dan Secure Boot](#penandatanganan-dan-secure-boot) dan
> [docs/SIGNING.md](docs/SIGNING.md) untuk jalur attestation/WHQL Microsoft
> yang diperlukan pengguna Secure Boot.

## Kenapa OpenVAC?

- **Empat kabel independen** — Alpha, Beta, Charlie, dan Delta; masing-masing
  punya endpoint `Speakers (VAC <Kabel>)` dan `Microphone (VAC <Kabel>)`.
- **Isolasi penuh** — setiap kabel punya instance driver dan *ring buffer*
  sendiri; pemutaran di satu kabel tidak pernah masuk ke endpoint *recording*
  kabel lain.
- **Konversi sample rate otomatis** — PCM stereo 16-bit pada 44,1 kHz atau
  48 kHz; bila stream *render* dan *capture* satu kabel memakai rate berbeda,
  sisi *capture* melakukan resampling otomatis.
- **Open source (MIT)** — seluruh sumber driver, installer, dan tes ada di
  repositori ini. Tidak ada binary *virtual audio cable* closed-source lain di
  dalamnya.
- **Stack audio Windows modern** — perangkat *root-enumerated* KMDF 1.15
  dengan PortCls WaveRT, satu paket driver per kabel.
- **Instalasi dan verifikasi berbasis skrip** — installer/uninstaller
  PowerShell/cmd, device helper, dan `OpenVACLoopbackTest.exe` untuk mengecek
  *loopback* dan isolasi antar-kabel secara otomatis.
- **Dokumentasi Inggris dan Indonesia** — [README.md](README.md) dan
  [README.id.md](README.id.md).

## Endpoint

Setelah instalasi dan restart, setiap kabel menyediakan:

| Kabel | Endpoint playback | Endpoint recording |
| --- | --- | --- |
| Alpha | `Speakers (VAC Alpha)` | `Microphone (VAC Alpha)` |
| Beta | `Speakers (VAC Beta)` | `Microphone (VAC Beta)` |
| Charlie | `Speakers (VAC Charlie)` | `Microphone (VAC Charlie)` |
| Delta | `Speakers (VAC Delta)` | `Microphone (VAC Delta)` |

Setiap perangkat bersifat *root-enumerated* (`Root\OpenVACAlpha`,
`Root\OpenVACBeta`, `Root\OpenVACCharlie`, `Root\OpenVACDelta`) dan
menggunakan KMDF 1.15 dengan PortCls WaveRT. Keempat layanan driver bernama
`OpenVACAlpha`, `OpenVACBeta`, `OpenVACCharlie`, dan `OpenVACDelta`.

## Mulai cepat

1. Ekstrak `OpenVAC_Alpha_Beta_Charlie_Delta.zip` di **mesin uji atau VM**
   Windows 10/11 x64 dengan Secure Boot nonaktif dan *test signing* aktif.
2. Jalankan `Install-All.cmd` dan setujui prompt UAC.
   - `Install-Alpha.cmd`, `Install-Beta.cmd`, `Install-Charlie.cmd`, dan
     `Install-Delta.cmd` memasang satu kabel saja.
3. Restart Windows.
4. Buka pengaturan Suara (atau `mmsys.cpl`) dan pastikan endpoint sesuai tabel
   di atas.
5. Opsional: jalankan `OpenVACLoopbackTest.exe` dari *command prompt* dengan
   hak administrator untuk memverifikasi *loopback* dan isolasi kabel. Setup
   yang sehat akan mencetak `OVERALL: PASS`.

Hapus pemasangan dengan `Uninstall-All.cmd` (atau skrip per kabel), lalu
restart Windows. Gunakan `Uninstall-All-RemoveTrust.cmd` untuk juga menghapus
sertifikat *test signing* lokal dari penyimpanan *Root* dan *TrustedPublisher*
mesin.

Installer juga menerima opsi PowerShell berikut bila dijalankan langsung:

```powershell
.\Install-OpenVAC.ps1 -Name All
.\Install-OpenVAC.ps1 -Name Alpha
.\Install-OpenVAC.ps1 -Name All -Uninstall
.\Install-OpenVAC.ps1 -Name All -Uninstall -RemoveTrust
```

Lihat [docs/INSTALL.md](docs/INSTALL.md) untuk mengaktifkan *test signing*,
perintah verifikasi, troubleshooting, dan pembersihan.

## Status pengujian

Terverifikasi di mesin virtual Windows 11 x64 dengan *test signing* aktif:

- Keempat layanan driver berjalan dan keempat node perangkat MEDIA melaporkan
  `OK` dengan problem code `0`.
- Keempat jalur *loopback* (Alpha, Beta, Charlie, Delta — *render* ke
  *capture* kabel yang sama) lulus: 4/4 mengirim nada uji 1 kHz pada level yang
  diharapkan.
- Kedua belas pengecekan antar-kabel (*render* tiap kabel ke *capture* kabel
  lain) lulus: 12/12 hening.
- Uninstall bersih dengan `-RemoveTrust` dan reinstall ulang sudah
  terverifikasi.

`OpenVACLoopbackTest.exe` di paket distribusi menjalankan 16 pengecekan
tersebut dan mencetak `OVERALL: PASS` bila semuanya berhasil. Hasil dari paket
saat ini: `maxToneAmp=13088.2`, `maxRms=9254.7`, `buffers=14` untuk tiap tes
*loopback*; ke-12 tes *crosstalk* terukur `maxToneAmp=0.0`.

Paket ARM64 dijelaskan di INF dan skrip build memiliki target `arm64`, tetapi
binary ARM64 belum dibangun maupun diuji.

## Penandatanganan dan Secure Boot

| Build | Penanda tangan | Secure Boot ON | Catatan |
| --- | --- | --- | --- |
| Rilis GitHub v1.0 | `CN=OpenVAC Local Test Signing` (*self-signed*) | **Tidak** — Device Manager Code 52 / error 577 | Perlu Secure Boot nonaktif + *test signing*; hanya VM/mesin uji khusus |
| Build bertanda tangan Microsoft (belum tersedia) | Microsoft Windows Hardware Compatibility Publisher (attestation atau WHQL) | **Ya** | Memerlukan sertifikat EV *code signing* berbayar dan akun Partner Center Hardware Developer Program |

Cara kerja paket *test-signed* saat ini:

- Setiap `.sys` memiliki tanda tangan tertanam dan setiap `.cat` ditandatangani
  dengan sertifikat *self-signed* `CN=OpenVAC Local Test Signing`, *thumbprint*
  `1B60A4543083FA35B325F26A27D8977C95CF2771`.
- Installer memercayai sertifikat tersebut di `LocalMachine\Root` dan
  `LocalMachine\TrustedPublisher` agar Windows menerima katalog di mesin uji.
- Mesin uji harus memiliki *test signing* aktif (dan dalam praktiknya Secure
  Boot nonaktif). Ini tidak cocok untuk mesin pengguna biasa dengan Secure
  Boot aktif.

Rilis publik saat ini hanya *test-signed*; proyek belum menyediakan build
bertanda tangan Microsoft. Untuk distribusi ke mesin Secure Boot, driver harus
ditandatangani Microsoft lewat Partner Center (*attestation signing* untuk
pengujian/pre-release, atau sertifikasi WHCP/HLK untuk produksi), yang
memerlukan sertifikat EV *code signing* berbayar dan akun Hardware Developer
Program. [docs/SIGNING.md](docs/SIGNING.md) menjelaskan proses tersebut
sebagai referensi teknis. Uji hanya di mesin virtual atau mesin uji khusus;
jangan memasang driver *test-signed* di host yang dipakai sehari-hari.

## FAQ

### Apakah OpenVAC bisa dipakai dengan Secure Boot aktif?

Tidak untuk rilis *test-signed* v1.0. Windows menolak driver kernel-nya di
mesin Secure Boot (Device Manager Code 52 atau error 577 /
`STATUS_INVALID_IMAGE_HASH`), sehingga layanan tidak berjalan dan endpoint VAC
tidak muncul. Hanya memercayai `OpenVAC_LocalSigning.cer` tidak cukup. Pengguna
Secure Boot memerlukan build bertanda tangan Microsoft (attestation/WHQL);
proyek belum menyediakannya saat ini. Lihat [docs/SIGNING.md](docs/SIGNING.md).

### Apakah OpenVAC repackaging VB-CABLE?

Bukan. OpenVAC dibangun dari [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT) dengan perubahan sumber untuk empat varian kabel, konfigurasi per kabel,
*ring buffer* dengan resampling, installer baru, dan tes *loopback*. Tidak ada
binary VB-CABLE atau binary *virtual audio cable* closed-source lain di
dalamnya, dan paket legacy berbasis VB-CABLE bukan bagian dari repositori ini
maupun rilisnya.

### Apa bedanya OpenVAC dengan VB-CABLE, VoiceMeeter, atau Virtual Audio Cable?

VB-CABLE, VoiceMeeter, dan Virtual Audio Cable adalah produk proprietary
tertutup dari vendornya masing-masing (VB-CABLE dan VoiceMeeter adalah
freeware/donationware dari VB-Audio; Virtual Audio Cable adalah produk
komersial dari Muzychenko). OpenVAC adalah proyek driver berlisensi MIT yang
fokus pada empat kabel *loopback* independen sederhana; belum ada GUI mixer
atau dukungan ASIO. Cek daftar fitur terbaru tiap vendor untuk kemampuan
mereka.

### Berapa jumlah kabel dan format audio yang didukung?

Empat kabel independen (Alpha, Beta, Charlie, Delta), PCM stereo 16-bit pada
44,1 kHz atau 48 kHz. Bila stream *render* dan *capture* satu kabel
menegosiasikan rate berbeda, sisi *capture* melakukan resampling otomatis.

### Apakah OpenVAC mendukung ARM64?

Paket ARM64 dideklarasikan di template INF dan skrip build punya target
`arm64`, tetapi binary ARM64 belum dibangun maupun diuji. Rilis v1.0 hanya
berisi binary x64.

### Kenapa muncul tulisan "Test Mode" di Windows?

Karena *test signing* aktif di mesin uji, yang diperlukan untuk paket
*test-signed* v1.0. Setelah menghapus OpenVAC, jalankan
`bcdedit /set testsigning off`, aktifkan kembali Secure Boot bila sebelumnya
dimatikan, lalu restart.

### Apakah perlu GUI control panel?

Tidak. OpenVAC berupa driver dengan installer/uninstaller berbasis skrip dan
alat verifikasi. Endpoint diatur lewat pengaturan Suara Windows standar dan
API audio yang dipakai aplikasi Anda.

## Dokumentasi

- [docs/INSTALL.md](docs/INSTALL.md) — prasyarat mesin uji, instalasi,
  verifikasi, troubleshooting, dan uninstall.
- [docs/BUILDING.md](docs/BUILDING.md) — layout toolchain, varian build,
  validasi, parameter signing, dan packaging.
- [docs/SIGNING.md](docs/SIGNING.md) — status *test signing* saat ini dan cara
  mendapatkan tanda tangan Microsoft attestation/WHQL untuk pengguna Secure
  Boot.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — arsitektur driver, jalur
  audio, *ring buffer*, dan model isolasi.
- [CHANGELOG.md](CHANGELOG.md) — riwayat rilis.
- [CONTRIBUTING.md](CONTRIBUTING.md) — cara melaporkan issue dan berkontribusi.
- [SECURITY.md](SECURITY.md) — kebijakan keamanan dan pelaporan.
- [THIRD-PARTY-NOTICE.md](THIRD-PARTY-NOTICE.md) — atribusi pihak ketiga.

## Build

`tools\build.ps1` mengompilasi keempat varian driver, mengisi INF yang
dihasilkan, memvalidasinya dengan `InfVerif` dan `Inf2Cat`, menandatangani
binary bila PFX diberikan, mengompilasi tool bantu C#, dan membuat
`dist\OpenVAC_Alpha_Beta_Charlie_Delta.zip`.

```powershell
# Paket unsigned (untuk submission attestation/WHQL Microsoft)
.\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64

# Paket test-signed lokal
$pwd = Get-Content '..\_work\openvac_signing.pwd' -Raw
.\tools\build.ps1 `
    -Cables Alpha,Beta,Charlie,Delta `
    -Architectures x64 `
    -SignPfx '..\_work\openvac_signing.pfx' `
    -SignPassword $pwd.Trim() `
    -CertFile '..\_work\openvac_signing.cer'
```

Diperlukan layout *toolchain* portabel di bawah `-ToolRoot` (default
`..\_work\tools`): LLVM `clang-cl`, MSVC `link.exe` (kernel loader menolak
image driver `lld-link` 23.1.7 dengan `STATUS_CONFLICTING_ADDRESSES` / error
487), header CRT MSVC, WDK 10.0.26100.0, Windows SDK 10.0.26100.0, dan
`signtool.exe`. Tool bantu C# dikompilasi dengan `csc.exe` .NET Framework 4.x
bawaan Windows. Jangan *commit* file `.pfx` atau password;
`OpenVAC_LocalSigning.cer` di paket distribusi hanyalah sertifikat publik.

Lihat [docs/BUILDING.md](docs/BUILDING.md) untuk tabel toolchain lengkap, opsi
build, dan layout output. Untuk menyiapkan submission Partner Center (naikkan
versi, PDB, staging per kabel, dan CAB), jalankan:

```powershell
.\tools\make-submission.ps1 -Version 1.0.1.0
```

Tambahkan `-EvThumbprint <thumbprint>` untuk EV-sign CAB setelah sertifikat
*EV code-signing* tersedia; lihat [docs/SIGNING.md](docs/SIGNING.md).

## Struktur proyek

```text
.github\                     Template issue, PR, dan tautan issue
docs\                        Dokumentasi instalasi, build, signing, arsitektur
src\                         Sumber driver (C++/KMDF/PortCls)
packaging\                   Template INF, skrip installer, sumber device helper
packaging\src\               OpenVACDeviceTool.cs
tools\build.ps1              Skrip build, validasi, signing, dan packaging
tools\make-submission.ps1    Build PDB unsigned + bundle CAB untuk submission Microsoft
tools\src\OpenVACLoopbackTest.cs
LICENSE                      Lisensi MIT (tetap memuat notice AudioMirror)
THIRD-PARTY-NOTICE.md        Atribusi upstream dan pihak ketiga
CHANGELOG.md                 Riwayat rilis
CONTRIBUTING.md              Panduan kontribusi
SECURITY.md                  Kebijakan keamanan
README.md                    README bahasa Inggris
README.id.md                 README bahasa Indonesia
dist\                        Paket hasil build (diabaikan oleh git)
```

## Kontribusi

Kontribusi sangat diterima. Baca [CONTRIBUTING.md](CONTRIBUTING.md) terlebih
dahulu, dan laporkan masalah keamanan secara privat sesuai
[SECURITY.md](SECURITY.md). Semua pengujian driver wajib dilakukan di VM atau
mesin uji khusus.

## Lisensi

MIT. Lihat [LICENSE](LICENSE) dan [THIRD-PARTY-NOTICE.md](THIRD-PARTY-NOTICE.md).
