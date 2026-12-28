# OpenVAC

![OpenVAC — four independent virtual audio cables for Windows 10/11](docs/assets/openvac-banner.png)

> Languages: **English** | [Bahasa Indonesia](README.id.md)

[![License: MIT](https://img.shields.io/badge/license-MIT-22C55E?style=flat-square)](LICENSE)
[![Platform: Windows 10/11 x64](https://img.shields.io/badge/platform-Windows%2010%2F11%20x64-0078D6?style=flat-square)](#endpoints)
[![Driver signing: test-signed dev build](https://img.shields.io/badge/driver%20signing-test--signed%20dev%20build-F59E0B?style=flat-square)](docs/SIGNING.md)
[![Tests: 16/16 PASS](https://img.shields.io/badge/tests-16%2F16%20PASS-22C55E?style=flat-square)](#testing-status)

**OpenVAC** is an open-source virtual audio cable driver for Windows 10/11
(x64). It creates four independent cables — **Alpha**, **Beta**, **Charlie**
and **Delta**. Audio played to a cable's playback endpoint is routed to that
same cable's recording endpoint, and nowhere else.

The driver is based on [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT) and does not contain or redistribute binaries from other closed-source
virtual audio cable drivers.

> [!WARNING]
> **The v1.0 release is a test-signed development build.** It does not load on
> machines with Secure Boot enabled. See [Signing and Secure Boot](#signing-and-secure-boot)
> and [docs/SIGNING.md](docs/SIGNING.md) for the Microsoft attestation/WHQL
> path required for Secure Boot users.

## Why OpenVAC?

- **Four independent cables** — Alpha, Beta, Charlie and Delta, each with its
  own `Speakers (VAC <Cable>)` and `Microphone (VAC <Cable>)` endpoint.
- **True isolation** — every cable has a separate driver instance and ring
  buffer; playback on one cable never appears on another cable's recording
  endpoint.
- **Automatic sample-rate conversion** — 16-bit stereo PCM at 44.1 kHz or
  48 kHz; when the render and capture streams of a cable use different rates,
  the capture side resamples on the fly.
- **Open source (MIT)** — the full driver, installer and test source is in
  this repository. No closed-source virtual audio cable binaries are included.
- **Modern Windows audio stack** — root-enumerated KMDF 1.15 devices using
  PortCls WaveRT, one driver package per cable.
- **Scriptable install and verification** — PowerShell/cmd installer and
  uninstaller, device helper, and `OpenVACLoopbackTest.exe` to check loopback
  and cross-cable isolation automatically.
- **Documentation in English and Indonesian** — [README.md](README.md) and
  [README.id.md](README.id.md).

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
WaveRT. The four services are named `OpenVACAlpha`, `OpenVACBeta`,
`OpenVACCharlie` and `OpenVACDelta`.

## Quick start

1. Extract `OpenVAC_Alpha_Beta_Charlie_Delta.zip` on a Windows 10/11 x64
   **test machine or VM** with Secure Boot off and test signing enabled.
2. Run `Install-All.cmd` and approve the UAC prompt.
   - `Install-Alpha.cmd`, `Install-Beta.cmd`, `Install-Charlie.cmd` and
     `Install-Delta.cmd` install a single cable.
3. Restart Windows.
4. Open Sound settings (or `mmsys.cpl`) and confirm the endpoints listed in the
   table above.
5. Optional: run `OpenVACLoopbackTest.exe` from an elevated command prompt to
   verify loopback and cable isolation. A healthy setup prints
   `OVERALL: PASS`.

Uninstall with `Uninstall-All.cmd` (or the per-cable script) and restart
Windows. Use `Uninstall-All-RemoveTrust.cmd` to also remove the local test
signing certificate from the machine's Root and TrustedPublisher stores.

The installer also accepts PowerShell options when run directly:

```powershell
.\Install-OpenVAC.ps1 -Name All
.\Install-OpenVAC.ps1 -Name Alpha
.\Install-OpenVAC.ps1 -Name All -Uninstall
.\Install-OpenVAC.ps1 -Name All -Uninstall -RemoveTrust
```

See [docs/INSTALL.md](docs/INSTALL.md) for enabling test signing, verification
commands, troubleshooting, and cleanup.

## Testing status

Verified in a Windows 11 x64 virtual machine with test signing enabled:

- All four driver services run and all four MEDIA device nodes report `OK`
  with problem code `0`.
- All four loopback paths (Alpha, Beta, Charlie, Delta — render to the same
  cable's capture) pass: 4/4 transmit a 1 kHz test tone at the expected level.
- All twelve cross-cable checks (each cable's render to every other cable's
  capture) pass: 12/12 are silent.
- Clean uninstall with `-RemoveTrust` and a fresh reinstall were verified.

`OpenVACLoopbackTest.exe` in the distribution package runs these 16 checks and
prints `OVERALL: PASS` when they succeed. Results from the current package:
`maxToneAmp=13088.2`, `maxRms=9254.7`, `buffers=14` per loopback test; all 12
crosstalk tests measured `maxToneAmp=0.0`.

ARM64 packages are described in the INF and the build script has an `arm64`
target, but ARM64 binaries have not been built or tested yet.

## Signing and Secure Boot

| Build | Signer | Secure Boot ON | Notes |
| --- | --- | --- | --- |
| v1.0 GitHub release | `CN=OpenVAC Local Test Signing` (self-signed) | **No** — Device Manager Code 52 / error 577 | Needs Secure Boot off + test signing enabled; VM/dedicated test machine only |
| Microsoft-signed build (not currently offered) | Microsoft Windows Hardware Compatibility Publisher (attestation or WHQL) | **Yes** | Requires a paid EV code-signing certificate and a Partner Center Hardware Developer Program account |

How the current test-signed package works:

- Each `.sys` has an embedded signature and each `.cat` is signed with the
  self-signed certificate `CN=OpenVAC Local Test Signing`, thumbprint
  `1B60A4543083FA35B325F26A27D8977C95CF2771`.
- The installer trusts that certificate in `LocalMachine\Root` and
  `LocalMachine\TrustedPublisher` so Windows accepts the catalog on a test
  machine.
- The test machine must have test signing enabled (and, in practice, Secure
  Boot disabled). This is not suitable for ordinary end-user machines with
  Secure Boot enabled.

Public releases are test-signed only; the project does not currently offer a
Microsoft-signed build. For distribution to Secure Boot machines the driver
would have to be signed by Microsoft through Partner Center (attestation
signing for testing/pre-release, or WHCP/HLK certification for production),
which requires a paid EV code-signing certificate and a Hardware Developer
Program account. [docs/SIGNING.md](docs/SIGNING.md) describes that process as
a technical reference. Only test in a virtual machine or a dedicated test
machine; do not install test-signed drivers on a daily-use host.

## FAQ

### Can I use OpenVAC with Secure Boot enabled?

Not the v1.0 test-signed release. Windows rejects its kernel driver on a
Secure Boot machine (Device Manager Code 52 or error 577 /
`STATUS_INVALID_IMAGE_HASH`), so the services do not start and the VAC
endpoints do not appear. Trusting `OpenVAC_LocalSigning.cer` alone is not
enough. Secure Boot users would need a Microsoft-signed build
(attestation/WHQL); the project does not currently ship one. See
[docs/SIGNING.md](docs/SIGNING.md) for details.

### Is OpenVAC a repackaged VB-CABLE?

No. OpenVAC is built from [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT) with source changes for four cable variants, per-cable configuration, a
resampling ring buffer, new installers and a loopback test. It does not contain
VB-CABLE binaries or other closed-source virtual audio cable binaries, and the
legacy VB-CABLE-based package is not part of this repository or its releases.

### How is OpenVAC different from VB-CABLE, VoiceMeeter, or Virtual Audio Cable?

Those are proprietary, closed-source products from their respective vendors
(VB-CABLE and VoiceMeeter are freeware/donationware from VB-Audio; Virtual
Audio Cable is a commercial product from Muzychenko). OpenVAC is an
MIT-licensed driver project focused on four simple, independent loopback
cables; it has no mixer GUI or ASIO support. Check each vendor's current
feature list for their capabilities.

### How many cables and audio formats are supported?

Four independent cables (Alpha, Beta, Charlie, Delta), 16-bit stereo PCM at
44.1 kHz or 48 kHz. When the render and capture streams of one cable negotiate
different rates, the capture side resamples between them automatically.

### Does OpenVAC support ARM64?

ARM64 packages are declared in the INF template and the build script has an
`arm64` target, but ARM64 binaries have not been built or tested yet. The v1.0
release contains x64 binaries only.

### Why does Windows show a "Test Mode" watermark?

Because test signing is enabled on the test machine, which is required for the
v1.0 test-signed package. After removing OpenVAC, run
`bcdedit /set testsigning off`, re-enable Secure Boot if you disabled it, and
restart.

### Do I need a GUI control panel?

No. OpenVAC is a driver plus script-based install/uninstall and verification
tools. Endpoints are configured through standard Windows Sound settings and
the audio APIs used by your applications.

## Documentation

- [docs/INSTALL.md](docs/INSTALL.md) — test-machine prerequisites, install,
  verification, troubleshooting and uninstall.
- [docs/BUILDING.md](docs/BUILDING.md) — toolchain layout, build variants,
  validation, signing parameters and packaging.
- [docs/SIGNING.md](docs/SIGNING.md) — current test-signing setup and how to
  obtain Microsoft attestation/WHQL signing for Secure Boot users.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — driver architecture, audio
  path, ring buffer and isolation model.
- [CHANGELOG.md](CHANGELOG.md) — release history.
- [CONTRIBUTING.md](CONTRIBUTING.md) — how to report issues and contribute.
- [SECURITY.md](SECURITY.md) — security policy and reporting.
- [THIRD-PARTY-NOTICE.md](THIRD-PARTY-NOTICE.md) — upstream attribution.

## Build

`tools\build.ps1` compiles all four driver variants, stamps the generated
INFs, validates them with `InfVerif` and `Inf2Cat`, signs the binaries when a
PFX is supplied, compiles the C# helper tools and creates
`dist\OpenVAC_Alpha_Beta_Charlie_Delta.zip`.

```powershell
# Unsigned package (for Microsoft attestation/WHQL submission)
.\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64

# Local test-signed package
$pwd = Get-Content '..\_work\openvac_signing.pwd' -Raw
.\tools\build.ps1 `
    -Cables Alpha,Beta,Charlie,Delta `
    -Architectures x64 `
    -SignPfx '..\_work\openvac_signing.pfx' `
    -SignPassword $pwd.Trim() `
    -CertFile '..\_work\openvac_signing.cer'
```

A portable toolchain layout under `-ToolRoot` (default `..\_work\tools`) is
required: LLVM `clang-cl`, MSVC `link.exe` (the kernel loader rejects
`lld-link` 23.1.7 driver images with `STATUS_CONFLICTING_ADDRESSES` / error
487), MSVC CRT headers, WDK 10.0.26100.0, Windows SDK 10.0.26100.0 and
`signtool.exe`. The C# helpers are compiled with the .NET Framework 4.x
`csc.exe` included with Windows. Do not commit `.pfx` files or passwords;
`OpenVAC_LocalSigning.cer` in the distribution package is the public
certificate only.

See [docs/BUILDING.md](docs/BUILDING.md) for the complete toolchain table,
build options and output layout. To prepare a Partner Center submission
(version bump, PDB symbol files, per-cable staging and CAB), run:

```powershell
.\tools\make-submission.ps1 -Version 1.0.1.0
```

Add `-EvThumbprint <thumbprint>` to EV-sign the CAB once an EV code-signing
certificate is available; see [docs/SIGNING.md](docs/SIGNING.md).

## Project layout

```text
.github\                     Issue templates, PR template and issue links
docs\                        Install, build, signing and architecture docs
src\                         Driver source (C++/KMDF/PortCls)
packaging\                   INF template, installer scripts, device helper source
packaging\src\               OpenVACDeviceTool.cs
tools\build.ps1              Build, validate, sign and package script
tools\make-submission.ps1    Unsigned PDB build + CAB bundle for Microsoft submission
tools\src\OpenVACLoopbackTest.cs
LICENSE                      MIT license (retains AudioMirror notice)
THIRD-PARTY-NOTICE.md        Upstream and third-party attribution
CHANGELOG.md                 Release history
CONTRIBUTING.md              Contribution guide
SECURITY.md                  Security policy
README.md                    English README
README.id.md                 Indonesian README
dist\                        Generated packages (ignored by git)
```

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first, and
report security issues privately as described in [SECURITY.md](SECURITY.md).
All driver testing must be done in a VM or dedicated test machine.

## License

MIT. See [LICENSE](LICENSE) and [THIRD-PARTY-NOTICE.md](THIRD-PARTY-NOTICE.md).
