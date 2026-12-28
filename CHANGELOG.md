# Changelog

All notable changes to OpenVAC are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- `-Pdb` switch in `tools\build.ps1` to emit PDB symbol files next to each
  driver (required for Microsoft Partner Center submissions).
- `tools\make-submission.ps1` to build an unsigned x64 submission bundle with
  PDBs, stage one folder per cable and create `OpenVAC_v<Version>.cab`, with
  optional EV signing via `-EvThumbprint`.

### Planned

- ARM64 build and VM testing
- GUI control panel (optional, community-driven)

### Not currently planned

- Microsoft attestation/WHQL-signed x64 package for Secure Boot. It requires
  a paid EV code-signing certificate and a Microsoft Partner Center Hardware
  Developer Program account, so releases remain test-signed for now. The PDB
  and submission tooling is kept in case signing is pursued later.

## [1.0] - 2026-12-28

First public release.

### Added

- Four independent virtual audio cables — **Alpha**, **Beta**, **Charlie** and
  **Delta** — built from one source tree with per-variant `CableConfig.h`.
- Root-enumerated KMDF 1.15 / PortCls WaveRT driver with paired render and
  capture endpoints (`Speakers (VAC <Cable>)` / `Microphone (VAC <Cable>)`).
- Per-cable ring buffer with 50% prefill, overflow dropping and zero-filled
  underrun handling.
- Automatic linear-interpolation sample-rate conversion when a cable's render
  and capture streams run at different rates (for example 48 kHz → 44.1 kHz).
- Frame-aligned byte displacement accounting for non-integer frame rates such
  as 44.1 kHz.
- 16-bit stereo PCM playback and capture at 44.1 kHz or 48 kHz.
- Installer and uninstaller scripts for all cables or a single cable, with
  optional removal of the local test certificate from the machine trust stores
  (`-RemoveTrust`).
- `OpenVACDeviceTool` for root-enumerated device creation/removal.
- `OpenVACLoopbackTest.exe` covering 4 loopback and 12 cross-cable isolation
  checks.
- English and Indonesian READMEs plus installation, build, signing and
  architecture documentation.
- GitHub issue templates, pull request template, contribution guide and
  security policy.

### Signed

- x64 release package signed with the local self-signed test certificate
  `CN=OpenVAC Local Test Signing` (thumbprint
  `1B60A4543083FA35B325F26A27D8977C95CF2771`).
- No Microsoft attestation/WHQL signature yet; Secure Boot machines are not
  supported by this release.

### Verified

- Windows 11 x64 VM with test signing enabled:
  - 4/4 driver services running, 4/4 MEDIA devices `OK` (problem code 0).
  - 4/4 loopback tests PASS (`maxToneAmp=13088.2`, `maxRms=9254.7`,
    14 buffers of 48,000 bytes per test).
  - 12/12 crosstalk tests PASS (silent, `maxToneAmp=0.0`).
  - Clean uninstall with `-RemoveTrust` and fresh reinstall verified.

### Known limitations

- The v1.0 package is test-signed only. It does not load when Secure Boot is
  enabled (Device Manager Code 52 / error 577) and requires test signing on a
  VM or dedicated test machine.
- ARM64 binaries have not been built or tested.
- No mixer GUI, ASIO support or control panel application.
- The build script does not emit PDB symbol files yet; PDBs are required before
  a Partner Center attestation/WHQL submission.

[Unreleased]: https://github.com/afifmhmddzakip/vac/compare/v1.0...HEAD
[1.0]: https://github.com/afifmhmddzakip/vac/releases/tag/v1.0
