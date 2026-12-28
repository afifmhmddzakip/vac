# Signing and Secure Boot

OpenVAC v1.0 is a **test-signed development build**. This document explains what
that means, why Secure Boot rejects it, and how a Microsoft-signed build can be
obtained for Secure Boot users.

> [!NOTE]
> OpenVAC currently ships test-signed builds only. Microsoft signing is not
> currently planned because it requires a paid EV code-signing certificate and
> a Microsoft Partner Center Hardware Developer Program account. This guide and
> the `tools\make-submission.ps1` helper are kept as technical references for
> maintainers or forks who want to pursue signing.

## Current status (v1.0)

- Each `.sys` in the release package has an embedded signature and each `.cat`
  is signed with a local self-signed certificate:
  - Subject: `CN=OpenVAC Local Test Signing`
  - SHA-1 thumbprint: `1B60A4543083FA35B325F26A27D8977C95CF2771`
  - Validity: 2026-12-28 to 2036-12-28
- `Install-OpenVAC.ps1` verifies that `OpenVAC_LocalSigning.cer` matches this
  thumbprint and adds it to `LocalMachine\Root` and
  `LocalMachine\TrustedPublisher` so Windows accepts the catalog on the test
  machine.
- The private key (`openvac_signing.pfx`) and its password are local-only and
  are not in the repository or release package. The public `.cer` in the
  package cannot sign code.

This is **not** a Microsoft signature and does not make the driver load on a
Secure Boot machine.

## What happens on Secure Boot machines

Windows 10/11 x64 kernel-mode code signing policy rejects the driver on a
Secure Boot system:

- Device Manager shows **Code 52** ("Windows cannot verify the digital
  signature for the drivers required for this device") or the service fails
  with **error 577** / `STATUS_INVALID_IMAGE_HASH`.
- The `OpenVACAlpha`/`Beta`/`Charlie`/`Delta` services do not start, and the
  `Speakers (VAC ...)` / `Microphone (VAC ...)` endpoints never appear.
- Adding the self-signed certificate to the trust stores alone is not enough
  when Secure Boot is enabled, and enabling test signing in practice requires
  Secure Boot to be off. Disabling Secure Boot or enabling test signing on a
  normal user machine weakens its security and is not a supported installation
  method.

For users with Secure Boot enabled, OpenVAC must be signed by Microsoft
(`Microsoft Windows Hardware Compatibility Publisher`) through Partner Center.

## Verification commands

For a local test-signed build on a machine that trusts the certificate:

```powershell
Get-AuthenticodeSignature .\x64\Alpha\openvacalpha.cat
Get-AuthenticodeSignature .\x64\Alpha\OpenVACAlpha.sys
signtool verify /pa /ph /v .\x64\Alpha\openvacalpha.cat
signtool verify /pa /ph /v .\x64\Alpha\OpenVACAlpha.sys
```

For a Microsoft-signed build, the signer should show `Microsoft Windows
Hardware Compatibility Publisher`, and verification should succeed without
installing `OpenVAC_LocalSigning.cer` or enabling test signing.

## Getting a Microsoft-signed build

There are two Microsoft signing paths:

| Path | HLK testing | Typical use | Windows Update retail distribution |
| --- | --- | --- | --- |
| **Attestation signing** | Not required | Testing and pre-release; fastest path to Microsoft-signed binaries | No |
| **WHCP / WHQL certification** | Required (Windows HLK) | Production distribution | Yes, via shipping labels |

Microsoft announced on 18 December 2026 that beginning in **H2 2027**
production drivers for retail Windows devices must pass HLK testing and be
signed through the Windows Hardware Compatibility Program (WHCP); attestation
signing remains available for testing and pre-release validation. Plan a WHCP
submission for long-term public distribution. Verify the current Microsoft
policy pages before submitting.

### 1. Prerequisites

- An **EV code-signing certificate** (SHA-256; private key on a hardware token
  or HSM) from a supported CA: DigiCert, GlobalSign, Sectigo, SSL.com, Certum
  or IdenTrust. The EV certificate is required for the Hardware Dev Center
  dashboard account.
- Registration in the **Windows Hardware Developer Program** (Partner Center
  hardware dashboard) for your organization, with the EV certificate
  associated to the account.
- Windows ADK / `makecab.exe` and `signtool.exe` (both are present in the
  build toolchain).

Reference: [Driver Code Signing Requirements](https://learn.microsoft.com/en-us/windows-hardware/drivers/dashboard/code-signing-reqs).

### 2. Build the unsigned package

1. Bump the version for the submission (for example `-Version 1.0.1.0`) and
   build unsigned packages with PDBs:

   ```powershell
   .\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64 -Version 1.0.1.0 -Pdb
   ```

   Confirm `InfVerif` and `Inf2Cat` pass without errors or warnings and that
   each `x64\<Cable>\` folder contains `.sys`, `.inf`, `.cat` and `.pdb`.

### 3. Create and sign the submission CAB

The helper `tools\make-submission.ps1` builds the unsigned x64 packages with
PDBs, stages one subfolder per cable (Alpha, Beta, Charlie, Delta) and creates
`OpenVAC_v<Version>.cab` under `dist\submission\OpenVAC_v<Version>\`:

```powershell
# Unsigned bundle + CAB
.\tools\make-submission.ps1 -Version 1.0.1.0

# EV-sign the CAB with a certificate in Cert:\CurrentUser\My (EV token/HSM)
.\tools\make-submission.ps1 -Version 1.0.1.0 -EvThumbprint <EV-cert-thumbprint>
```

If you need to sign or recreate the CAB manually, the CAB must contain one
subfolder per driver package with no files at the CAB root, for example:

```text
Alpha\OpenVACAlpha.inf
Alpha\OpenVACAlpha.sys
Alpha\OpenVACAlpha.pdb
Alpha\openvacalpha.cat
Beta\...
Charlie\...
Delta\...
```

The generated `.ddf` in the submission folder can be passed to
`makecab /f OpenVAC_v1.0.1.0.ddf`, and the CAB is signed with the EV
certificate (use the timestamp URL and key provider required by your CA):

```cmd
signtool sign /fd sha256 /tr http://timestamp.digicert.com /td sha256 /sha1 <EV-cert-thumbprint> OpenVAC_v1.0.1.0.cab
```

### 4. Submit in Partner Center

1. Sign in at the [Partner Center hardware dashboard](https://partner.microsoft.com/dashboard/hardware/Search)
   and choose **Submit new hardware**.
2. Enter a product name (for example `OpenVAC v1.0.0.1`).
3. Upload the EV-signed `.cab`.
4. Leave the **test-signing** options unchecked.
5. Select the requested signatures (Windows 10/11 x64; add ARM64 only if ARM64
   binaries were built and tested).
6. Submit and wait for processing, then download the signed package from the
   submission page.
7. Microsoft replaces the catalog with its own signed catalog and appends its
   signature to the binaries. Do not re-sign the returned files.

References: [Attestation Sign Windows Drivers](https://learn.microsoft.com/en-us/windows-hardware/drivers/dashboard/code-signing-attestation),
[Driver Signing Options](https://learn.microsoft.com/en-us/windows-hardware/drivers/dashboard/driver-signing-offerings).

### 5. Validate on a Secure Boot machine

1. Verify signatures:

   ```powershell
   signtool verify /pa /ph /v /d .\OpenVACAlpha.sys
   signtool verify /pa /ph /v /d .\openvacalpha.cat
   ```

   The signer chain must include `Microsoft Windows Hardware Compatibility
   Publisher`.
2. In a Windows 11 x64 VM with **Secure Boot enabled** and **test signing
   disabled** (and without trusting `OpenVAC_LocalSigning.cer`), install the
   Microsoft-signed package with `Install-All.cmd` or `pnputil`/Device Manager.
3. Confirm the four services are running, the four MEDIA devices are `OK`, and
   `OpenVACLoopbackTest.exe` prints `OVERALL: PASS`.

## Production path (WHCP / WHQL)

For production distribution and Windows Update publishing:

1. Run the Windows Hardware Lab Kit (HLK) tests for the driver in a lab
   environment (audio device testing typically requires a two-machine HLK
   setup; check the current HLK audio test prerequisites for a virtual/software
   audio device).
2. Create an `.hlkx` submission package in HLK Studio.
3. Submit the HLK results and driver package in Partner Center for
   certification/WHQL signing.
4. After certification, distribute through Windows Update using shipping
   labels or keep distributing the Microsoft-signed package directly.

References:

- [Windows Hardware Lab Kit](https://learn.microsoft.com/en-us/windows-hardware/test/hlk/)
- [Windows Hardware Compatibility Program](https://learn.microsoft.com/en-us/windows-hardware/design/compatibility)
- [Audio Device Testing Prerequisites](https://learn.microsoft.com/en-us/windows-hardware/test/hlk/testref/audio-device-testing-prerequisites)
- [Driver Certification Requirements Are Changing (Microsoft, 18 Dec 2026)](https://techcommunity.microsoft.com/blog/hardware-dev-center/driver-certification-requirements-are-changing-attestation-signing-for-testing-w/4583417)
