# Contributing to OpenVAC

Thanks for your interest in OpenVAC. Contributions of all sizes are welcome:
bug reports, documentation fixes, test improvements, build tooling and driver
changes.

## Safety first

OpenVAC is a kernel-mode audio driver. The v1.0 package is test-signed and
requires test signing with Secure Boot disabled.

- **Only test drivers in a Windows VM or a dedicated test machine.** Do not
  install test-signed drivers on a daily-use host.
- Do not ask users to disable Secure Boot or enable test signing on computers
  they rely on for normal work.
- Never commit `.pfx` files, private keys, passwords, tokens, host-specific
  paths/credentials, or anything from the legacy VB-CABLE package.
- Do not add VB-CABLE binaries or other proprietary binaries to this
  repository. OpenVAC is MIT-licensed and based on AudioMirror.

## Reporting bugs

Use the [bug report form](https://github.com/afifmhmddzakip/vac/issues/new?template=bug_report.yml)
and include:

- Windows version and build (`winver`), architecture, and whether it is a VM.
- Secure Boot state and test signing state (`bcdedit /enum {current}`).
- Which package/build you installed (v1.0 release, self-built test-signed, etc.).
- Device Manager status/problem code and `sc query` output for the OpenVAC
  services.
- `OpenVACLoopbackTest.exe` output if applicable.
- Exact steps to reproduce and what you expected to happen.

Please do not attach large raw dumps; prefer logs and concise reproduction
steps.

## Suggesting features

Open a [feature request](https://github.com/afifmhmddzakip/vac/issues/new?template=feature_request.yml).
For bigger changes (new driver capabilities, format support, ARM64), open an
issue first so the design can be discussed before you invest time in a pull
request.

## Development workflow

1. Fork the repository and create a topic branch from `main`.
2. Set up the portable toolchain described in [docs/BUILDING.md](docs/BUILDING.md).
3. Build the relevant variants, for example:

   ```powershell
   .\tools\build.ps1 -Cables Alpha,Beta,Charlie,Delta -Architectures x64
   ```

4. Test in a Windows 10/11 x64 VM or dedicated test machine (Secure Boot off,
   test signing on) using the generated package and
   `OpenVACLoopbackTest.exe`.
5. Update docs and [CHANGELOG.md](CHANGELOG.md) for user-facing changes.
6. Open a pull request and fill in the template checklist.

## Pull request checklist

- [ ] The change builds with `tools\build.ps1` and `InfVerif`/`Inf2Cat` pass.
- [ ] Tested in a VM or dedicated test machine; `OpenVACLoopbackTest.exe` prints
      `OVERALL: PASS` (4 loopback + 12 crosstalk), or the PR explains why the
      change does not affect runtime behavior.
- [ ] Installer/signing changes were verified with a clean uninstall and
      reinstall, including `-RemoveTrust` where relevant.
- [ ] No secrets, private keys, `.pfx`, `.pwd`, tokens or `build/`/`dist/`
      artifacts are included.
- [ ] Safety warnings about test signing and Secure Boot remain accurate.
- [ ] Documentation and `CHANGELOG.md` updated when needed.

## Coding guidelines

- Keep changes consistent with the surrounding code style and naming in the
  file you are editing.
- Driver code lives in `src\` and targets KMDF 1.15 / PortCls WaveRT; keep
  resource cleanup, reference counting and spin-lock discipline intact.
- Remember that `CableConfig.h` is generated per cable variant; do not
  hard-code a single cable name in shared driver source.
- Installer and test helpers are C# compiled by the .NET Framework 4.x
  `csc.exe`; keep them compatible with Windows PowerShell 5.1 and .NET
  Framework 4.x.
- Keep commits focused and write clear commit messages. Example prefixes:
  `driver:`, `build:`, `installer:`, `test:`, `docs:`, `ci:`.

## License

By contributing, you agree that your contributions are licensed under the MIT
License in [LICENSE](LICENSE). Existing copyright notices, including the
AudioMirror notice, must be retained. See [THIRD-PARTY-NOTICE.md](THIRD-PARTY-NOTICE.md).
