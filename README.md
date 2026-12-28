# OpenVAC

> Languages: **English** | [Bahasa Indonesia](README.id.md)

OpenVAC is an open-source virtual audio cable driver for Windows 10/11 (x64).
It creates four independent cables — **Alpha**, **Beta**, **Charlie** and
**Delta**. Audio played to a cable's playback endpoint is routed to that same
cable's recording endpoint, and nowhere else.

The driver is based on [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT) and does not contain or redistribute another closed-source virtual audio cable driver binaries.

## Endpoints

After installation and a restart, each cable provides:

| Cable | Playback endpoint | Recording endpoint |
| --- | --- | --- |
| Alpha | `Speakers (VAC Alpha)` | `Microphone (VAC Alpha)` |
| Beta | `Speakers (VAC Beta)` | `Microphone (VAC Beta)` |
| Charlie | `Speakers (VAC Charlie)` | `Microphone (VAC Charlie)` |
| Delta | `Speakers (VAC Delta)` | `Microphone (VAC Delta)` |

Each device is root-enumerated (`Root\OpenVACAlpha`, `Root\OpenVACBeta`,
`Root\OpenVACCharlie`, `Root\OpenVACDelta`) and uses KMDF 1.15 with PortCls
WaveRT.

## Audio path

- 16-bit stereo PCM at 44.1 kHz or 48 kHz.
- The capture side converts sample rate automatically when the two endpoints
  of a cable run at different rates (for example a 48 kHz render stream into
  a 44.1 kHz capture stream).
- Every cable has its own ring buffer. Playback on one cable never appears on
  another cable's recording endpoint.

## Testing status

Verified in a Windows 11 x64 virtual machine with test signing enabled:

- All four driver services start and all four MEDIA device nodes report `OK`.
- All four loopback paths transmit a 1 kHz test tone at the expected level.
- All twelve cross-cable checks (Alpha/Beta/Charlie/Delta render to every
  other cable's capture) are silent.

`OpenVACLoopbackTest.exe` in the distribution package runs these checks and
prints `OVERALL: PASS` when they succeed.

ARM64 packages are described in the INF and the build script has an `arm64`
target, but ARM64 binaries have not been built or tested yet.

## Signing and Secure Boot

The packages produced by the default local build are **development/test
packages**:

- Each `.sys` has an embedded signature and each `.cat` is signed with a
  self-signed certificate (`CN=OpenVAC Local Test Signing`, thumbprint
  `1B60A4543083FA35B325F26A27D8977C95CF2771`).
- The installer trusts that certificate in `LocalMachine\Root` and
  `LocalMachine\TrustedPublisher` so Windows accepts the catalog.
- The test machine must have test signing enabled (or otherwise be configured
  to allow test-signed drivers). This is not suitable for ordinary end-user
  machines with Secure Boot enabled.

For public distribution with Secure Boot enabled, the driver must be submitted
to Microsoft for attestation/WHQL signing. Do not distribute a self-signed
build as a production driver.

Only test in a virtual machine or a dedicated test machine. Do not install
test-signed drivers on a daily-use host.

## Install

1. Extract `OpenVAC_Alpha_Beta_Charlie_Delta.zip`.
2. Run `Install-All.cmd` and approve the UAC prompt.
   - `Install-Alpha.cmd`, `Install-Beta.cmd`, `Install-Charlie.cmd` and
     `Install-Delta.cmd` install a single cable.
3. Restart Windows.
4. Open Sound settings (or `mmsys.cpl`) and confirm the endpoints listed in the
   table above.
5. Optional: run `OpenVACLoopbackTest.exe` from an elevated command prompt to
   verify loopback and cable isolation.

Uninstall with `Uninstall-All.cmd` (or the per-cable script) and restart
Windows. Use `Uninstall-All-RemoveTrust.cmd` to also remove the local test
signing certificate from the machine's Root and TrustedPublisher stores.

The installer accepts these PowerShell options when run directly:

```powershell
.\Install-OpenVAC.ps1 -Name All
.\Install-OpenVAC.ps1 -Name Alpha
.\Install-OpenVAC.ps1 -Name All -Uninstall
.\Install-OpenVAC.ps1 -Name All -Uninstall -RemoveTrust
```

## Build

`tools\build.ps1` compiles all four driver variants, stamps the generated
INFs, validates them with `InfVerif` and `Inf2Cat`, signs the binaries when a
PFX is supplied, compiles the C# helper tools and creates
`dist\OpenVAC_Alpha_Beta_Charlie_Delta.zip`.

### Toolchain

The script expects a portable toolchain under `-ToolRoot` (default:
`..\_work\tools` relative to the repository):

```text
llvm\bin\clang-cl.exe                     LLVM/clang-cl compiler
msvc_bin\link.exe and msvc_bin\*.dll      MSVC linker (the kernel loader rejects
                                          lld-link 23.1.7 driver images with
                                          STATUS_CONFLICTING_ADDRESSES / error 487)
msvc\include\vcruntime.h                  MSVC CRT headers
wdk_full\c\                               WDK 10.0.26100.0 headers, libs and tools
sdk_cpp\c\                                Windows SDK 10.0.26100.0 headers and libs
sdk\bin\10.0.26100.0\x64\signtool.exe     Signing tool (when signing)
```

The C# helpers are compiled with the .NET Framework 4.x `csc.exe` included
with Windows.

### Example

```powershell
$pwd = Get-Content '..\_work\openvac_signing.pwd' -Raw
.\tools\build.ps1 `
    -Cables Alpha,Beta,Charlie,Delta `
    -Architectures x64 `
    -SignPfx '..\_work\openvac_signing.pfx' `
    -SignPassword $pwd.Trim() `
    -CertFile '..\_work\openvac_signing.cer'
```

To build unsigned packages for Microsoft attestation/WHQL signing, omit the
signing parameters:

```powershell
.\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64
```

Do not commit `.pfx` files or passwords. `OpenVAC_LocalSigning.cer` in the
distribution package is the public certificate only.

## Project layout

```text
src\                         Driver source (C++/KMDF/PortCls)
packaging\                   INF template, installer scripts, device helper source
packaging\src\               OpenVACDeviceTool.cs
tools\build.ps1              Build, validate, sign and package script
tools\src\OpenVACLoopbackTest.cs
LICENSE                      MIT license (retains AudioMirror notice)
THIRD-PARTY-NOTICE.md        Upstream and third-party attribution
README.id.md                 Indonesian README
dist\                        Generated packages (ignored by git)
```

## License

MIT. See `LICENSE` and `THIRD-PARTY-NOTICE.md`.
