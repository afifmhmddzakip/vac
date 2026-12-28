# Building OpenVAC

`tools\build.ps1` builds, validates, signs (optionally) and packages OpenVAC.
It compiles all four driver variants from the same `src\` tree using a
generated per-variant `CableConfig.h`.

## Outputs

For the default build (`-Cables Alpha,Beta,Charlie,Delta -Architectures x64`)
the script creates:

```text
dist\OpenVAC_Alpha_Beta_Charlie_Delta\
    x64\Alpha\OpenVACAlpha.inf, OpenVACAlpha.sys, openvacalpha.cat
    x64\Beta\OpenVACBeta.inf, OpenVACBeta.sys, openvacbeta.cat
    x64\Charlie\OpenVACCharlie.inf, OpenVACCharlie.sys, openvaccharlie.cat
    x64\Delta\OpenVACDelta.inf, OpenVACDelta.sys, openvacdelta.cat
    Install-*.cmd, Uninstall-*.cmd
    Install-OpenVAC.ps1
    OpenVACDeviceTool.cs / OpenVACDeviceTool.exe
    OpenVACLoopbackTest.cs / OpenVACLoopbackTest.exe
    OpenVAC_LocalSigning.cer          (only when -CertFile is supplied)
dist\OpenVAC_Alpha_Beta_Charlie_Delta.zip
```

Intermediate objects, generated headers and stamped INFs are written under
`build\`. Both `build\` and `dist\` are ignored by git.

## Script parameters

| Parameter | Default | Purpose |
| --- | --- | --- |
| `-Cables` | `Alpha,Beta,Charlie,Delta` | Subset of variants to build |
| `-Architectures` | `x64` | `x64` and/or `arm64` |
| `-ToolRoot` | `..\_work\tools` | Portable toolchain location |
| `-DistRoot` | `dist` | Output directory |
| `-Version` | `1.0.0.0` | DriverVer version stamped into each INF |
| `-WdkHeaderVersion` | `10.0.26100.0` | WDK/Windows SDK include and library version |
| `-KmdfVersion` | `1.15` | KMDF co-installer version |
| `-SignPfx`, `-SignPassword`, `-CertFile` | none | Local test signing (PFX + password + public `.cer`) |
| `-SkipCompile` | off | Reuse existing `.sys` files where present |
| `-KeepObj` | off | Keep intermediate object files |
| `-Pdb` | off | Emit `.pdb` symbol files next to each `.sys` (required for Microsoft submission) |

INF validation uses `InfVerif` and `Inf2Cat`. Current INF targets are
`NTamd64.10.0...17763` (x64, `Inf2Cat /os:10_X64`) and
`NTarm64.10.0...17763` (ARM64, `Inf2Cat /os:10_ARM64`).

## Toolchain

The script expects a portable toolchain under `-ToolRoot`:

```text
llvm\bin\clang-cl.exe                     LLVM/clang-cl compiler
msvc_bin\link.exe and msvc_bin\*.dll      MSVC linker and runtime files
msvc\include\vcruntime.h                  MSVC CRT headers
wdk_full\c\                               WDK 10.0.26100.0 headers, libs and tools
sdk_cpp\c\                                Windows SDK 10.0.26100.0 headers and libs
sdk\bin\10.0.26100.0\x64\signtool.exe     Signing tool (when signing)
```

Notes:

- Use the **MSVC linker (`msvc_bin\link.exe`)** for the driver image. The
  Windows kernel loader rejected images linked with `lld-link` 23.1.7 with
  `STATUS_CONFLICTING_ADDRESSES` / error 487 during development. The build
  script requires `msvc_bin\link.exe` and does not fall back to `lld-link`.
- The C# helpers (`OpenVACDeviceTool.cs`, `OpenVACLoopbackTest.cs`) are compiled
  with the .NET Framework 4.x `csc.exe` included with Windows.
- Tools invoked from the WDK/SDK: `stampinf.exe`, `Inf2Cat.exe`, `InfVerif.exe`
  and `signtool.exe`.

ARM64 support in the script expects the ARM64 WDK/SDK trees
(`wdk_full_arm64\c`, `sdk_cpp_arm64\c`) and `clang_rt.builtins-aarch64.lib`.
ARM64 binaries have not been built or tested yet.

## Build examples

Run from the repository root (or any directory; the script resolves paths
relative to the repository).

### Unsigned package (for Microsoft submission)

```powershell
.\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64
```

The resulting `.sys` files and catalogs are unsigned. This is the input for
Microsoft attestation/WHQL signing — see [SIGNING.md](SIGNING.md). For a new
submission, bump `-Version` (for example `-Version 1.0.1.0`) and add `-Pdb` to
emit an `OpenVAC<Cable>.pdb` symbol file next to each driver.

To produce a submission-ready folder with one subfolder per cable and
`OpenVAC_v<Version>.cab`, run:

```powershell
# Unsigned build + PDB + CAB under dist\submission\OpenVAC_v1.0.1.0
.\tools\make-submission.ps1 -Version 1.0.1.0

# Build and EV-sign the CAB with a certificate in Cert:\CurrentUser\My
.\tools\make-submission.ps1 -Version 1.0.1.0 -EvThumbprint <thumbprint>
```

The output contains `OpenVAC_v<Version>.cab`, an unsigned copy, the MakeCab
`.ddf`, the staged driver folders (`.sys`, `.inf`, `.cat`, `.pdb`) and a
`SUBMISSION-README.md` with the SHA-256 and next steps.

### Local test-signed package

```powershell
$pwd = Get-Content '..\_work\openvac_signing.pwd' -Raw
.\tools\build.ps1 `
    -Cables Alpha,Beta,Charlie,Delta `
    -Architectures x64 `
    -SignPfx '..\_work\openvac_signing.pfx' `
    -SignPassword $pwd.Trim() `
    -CertFile '..\_work\openvac_signing.cer'
```

This embeds-signs each `.sys` with SHA-256, generates the catalogs with
`Inf2Cat`, signs each `.cat`, copies the public `.cer` into the distribution
folder, compiles the helpers, stages installer scripts and creates the zip.

## Signing material

Never commit a `.pfx`, private key, password file or hardware-token PIN.
`.gitignore` excludes `*.pfx`, `*.pwd`, `*.snk` and `*.cer`. The only
certificate that belongs in a distribution package is the public
`OpenVAC_LocalSigning.cer` for test machines. For anything public-facing with
Secure Boot, use Microsoft attestation/WHQL signing instead — see
[SIGNING.md](SIGNING.md).

## Verifying a build

1. Check `InfVerif` and `Inf2Cat` completed with no errors or warnings.
2. Inspect the signature (test-signed build):

   ```powershell
   Get-AuthenticodeSignature .\dist\OpenVAC_Alpha_Beta_Charlie_Delta\x64\Alpha\openvacalpha.cat
   ```

3. Install in a VM or dedicated test machine and run
   `OpenVACLoopbackTest.exe` — see [INSTALL.md](INSTALL.md).
4. Compare the zip SHA-256 with the value in the release notes.
