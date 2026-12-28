# OpenVAC

> Bahasa lain: [English](README.md) | **Bahasa Indonesia**

OpenVAC adalah driver *virtual audio cable* open-source untuk Windows 10/11
(x64). Driver ini membuat empat kabel independen — **Alpha**, **Beta**,
**Charlie**, dan **Delta**. Audio yang diputar ke endpoint *playback* sebuah
kabel diteruskan ke endpoint *recording* kabel yang sama, dan tidak pernah
muncul di kabel lain.

Driver ini berbasis [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT) dan tidak memuat atau mendistribusikan ulang binary *virtual audio cable* lain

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
menggunakan KMDF 1.15 dengan PortCls WaveRT.

## Jalur audio

- PCM stereo 16-bit pada 44,1 kHz atau 48 kHz.
- Sisi *capture* mengonversi *sample rate* secara otomatis bila kedua endpoint
  dalam satu kabel berjalan pada *rate* berbeda (misalnya stream render 48 kHz
  ke stream capture 44,1 kHz).
- Setiap kabel memiliki *ring buffer* sendiri. Pemutaran di satu kabel tidak
  pernah muncul di endpoint *recording* kabel lain.

## Status pengujian

Terverifikasi di mesin virtual Windows 11 x64 dengan *test signing* aktif:

- Keempat layanan driver berjalan dan keempat node perangkat MEDIA melaporkan
  `OK`.
- Keempat jalur *loopback* mengirimkan nada uji 1 kHz pada level yang
  diharapkan.
- Kedua belas pengecekan antar-kabel (*render* Alpha/Beta/Charlie/Delta ke
  *capture* kabel lain) hening.

`OpenVACLoopbackTest.exe` di paket distribusi menjalankan pengecekan tersebut
dan mencetak `OVERALL: PASS` bila semuanya berhasil.

Paket ARM64 dijelaskan di INF dan skrip build memiliki target `arm64`, tetapi
binary ARM64 belum dibangun maupun diuji.

## Penandatanganan dan Secure Boot

Paket hasil build lokal default adalah **paket pengembangan/pengujian**:

- Setiap `.sys` memiliki tanda tangan tertanam dan setiap `.cat` ditandatangani
  dengan sertifikat *self-signed* (`CN=OpenVAC Local Test Signing`,
  *thumbprint* `1B60A4543083FA35B325F26A27D8977C95CF2771`).
- Installer memercayai sertifikat tersebut di `LocalMachine\Root` dan
  `LocalMachine\TrustedPublisher` agar Windows menerima katalog.
- Mesin uji harus memiliki *test signing* aktif (atau dikonfigurasi untuk
  mengizinkan driver *test-signed*). Ini tidak cocok untuk mesin pengguna biasa
  dengan Secure Boot aktif.

Untuk distribusi publik dengan Secure Boot aktif, driver harus dikirim ke
Microsoft untuk *attestation/WHQL signing*. Jangan mendistribusikan build
*self-signed* sebagai driver produksi.

Uji hanya di mesin virtual atau mesin uji khusus. Jangan memasang driver
*test-signed* di host yang dipakai sehari-hari.

## Instalasi

1. Ekstrak `OpenVAC_Alpha_Beta_Charlie_Delta.zip`.
2. Jalankan `Install-All.cmd` dan setujui prompt UAC.
   - `Install-Alpha.cmd`, `Install-Beta.cmd`, `Install-Charlie.cmd`, dan
     `Install-Delta.cmd` memasang satu kabel saja.
3. Restart Windows.
4. Buka pengaturan Suara (atau `mmsys.cpl`) dan pastikan endpoint sesuai tabel
   di atas.
5. Opsional: jalankan `OpenVACLoopbackTest.exe` dari *command prompt* dengan
   hak administrator untuk memverifikasi *loopback* dan isolasi kabel.

Hapus pemasangan dengan `Uninstall-All.cmd` (atau skrip per kabel), lalu
restart Windows. Gunakan `Uninstall-All-RemoveTrust.cmd` untuk juga menghapus
sertifikat *test signing* lokal dari penyimpanan *Root* dan *TrustedPublisher*
mesin.

Installer menerima opsi PowerShell berikut bila dijalankan langsung:

```powershell
.\Install-OpenVAC.ps1 -Name All
.\Install-OpenVAC.ps1 -Name Alpha
.\Install-OpenVAC.ps1 -Name All -Uninstall
.\Install-OpenVAC.ps1 -Name All -Uninstall -RemoveTrust
```

## Build

`tools\build.ps1` mengompilasi keempat varian driver, mengisi INF yang
dihasilkan, memvalidasinya dengan `InfVerif` dan `Inf2Cat`, menandatangani
binary bila PFX diberikan, mengompilasi tool bantu C#, dan membuat
`dist\OpenVAC_Alpha_Beta_Charlie_Delta.zip`.

### Toolchain

Skrip mengharapkan *toolchain* portabel di bawah `-ToolRoot` (default:
`..\_work\tools` relatif terhadap repositori):

```text
llvm\bin\clang-cl.exe                     kompiler LLVM/clang-cl
msvc_bin\link.exe dan msvc_bin\*.dll      linker MSVC (kernel loader menolak
                                          image driver hasil lld-link 23.1.7
                                          dengan STATUS_CONFLICTING_ADDRESSES /
                                          error 487)
msvc\include\vcruntime.h                  header CRT MSVC
wdk_full\c\                               header, lib, dan tool WDK 10.0.26100.0
sdk_cpp\c\                                header dan lib Windows SDK 10.0.26100.0
sdk\bin\10.0.26100.0\x64\signtool.exe     tool signing (saat menandatangani)
```

Tool bantu C# dikompilasi dengan `csc.exe` .NET Framework 4.x bawaan Windows.

### Contoh

```powershell
$pwd = Get-Content '..\_work\openvac_signing.pwd' -Raw
.\tools\build.ps1 `
    -Cables Alpha,Beta,Charlie,Delta `
    -Architectures x64 `
    -SignPfx '..\_work\openvac_signing.pfx' `
    -SignPassword $pwd.Trim() `
    -CertFile '..\_work\openvac_signing.cer'
```

Untuk build paket *unsigned* guna *attestation/WHQL signing* Microsoft,
hilangkan parameter *signing*:

```powershell
.\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64
```

Jangan *commit* file `.pfx` atau password. `OpenVAC_LocalSigning.cer` di paket
distribusi hanyalah sertifikat publik.

## Struktur proyek

```text
src\                         Sumber driver (C++/KMDF/PortCls)
packaging\                   Template INF, skrip installer, sumber device helper
packaging\src\               OpenVACDeviceTool.cs
tools\build.ps1              Skrip build, validasi, signing, dan packaging
tools\src\OpenVACLoopbackTest.cs
LICENSE                      Lisensi MIT (tetap memuat notice AudioMirror)
THIRD-PARTY-NOTICE.md        Atribusi upstream dan pihak ketiga
README.md                    README bahasa Inggris
README.id.md                 README bahasa Indonesia (file ini)
dist\                        Paket hasil build (diabaikan oleh git)
```

## Lisensi

MIT. Lihat `LICENSE` dan `THIRD-PARTY-NOTICE.md`.
