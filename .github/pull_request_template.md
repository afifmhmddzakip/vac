## Summary

<!-- What does this PR change and why? Link related issues (for example "Fixes #12"). -->

## Type of change

- [ ] Bug fix
- [ ] Feature / enhancement
- [ ] Documentation
- [ ] Build / packaging / test tooling
- [ ] Refactor (no behavior change)

## Testing

- [ ] Built with `tools\build.ps1` (InfVerif and Inf2Cat pass).
- [ ] Installed in a Windows 10/11 x64 VM or dedicated test machine with Secure Boot off and test signing on.
- [ ] `OpenVACLoopbackTest.exe` reports `OVERALL: PASS` (4 loopback + 12 crosstalk tests).
- [ ] Clean uninstall (including `-RemoveTrust` if installer/signing changed) and reinstall verified.
- [ ] Not applicable — documentation/tooling-only change (explain below).

<!-- Describe how you tested, including Windows version, VM, and any relevant logs. -->

## Checklist

- [ ] No `.pfx`, `.pwd`, private keys, tokens, passwords or host-specific credentials in the diff.
- [ ] No `build/`, `dist/`, or VB-CABLE/legacy binaries added.
- [ ] Documentation and `CHANGELOG.md` updated for user-facing changes.
- [ ] Safety warnings about test signing and Secure Boot remain accurate.
- [ ] Changes are consistent with the existing code style and keep MIT/AudioMirror notices intact.
