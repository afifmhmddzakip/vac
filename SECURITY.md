# Security Policy

## Supported versions

| Version | Supported | Notes |
| --- | --- | --- |
| 1.0.x | Yes — test-signed development build | VM or dedicated test machine only; does not load with Secure Boot enabled |
| Earlier | Not applicable | No earlier public releases |

## Reporting a vulnerability

Please **do not** open a public issue containing exploit details.

1. Go to the repository's **Security** tab and use **Report a vulnerability**
   (GitHub private vulnerability reporting) if it is available.
2. If private reporting is not available, open a minimal issue asking the
   maintainers for a private channel — without technical details — and wait
   for a reply before sharing anything further.

Include in the private report:

- A short summary of the issue and the affected component/version.
- Impact: what an attacker can do (for example, elevation of privilege,
  memory corruption, information disclosure, denial of service, or a bypass of
  per-cable isolation).
- Reproduction steps or a proof of concept, if available.
- Environment details (Windows version, VM/test machine, driver build).

Reports are reviewed on a best-effort basis; this is a community project with
no bug bounty program.

## Scope

In scope:

- Driver source in `src\` (`RingBuffer`, stream/buffer handling, position and
  notification logic, power/teardown paths, pairing checks, cross-cable
  isolation).
- Installer, uninstaller, device helper and trust-store handling in
  `packaging\`.
- Build/packaging scripts in `tools\` (for example leaking signing material or
  producing malformed packages).
- Test helper `tools\src\OpenVACLoopbackTest.cs`.

Out of scope:

- Issues that require an attacker to already have Administrator or kernel
  privileges, or physical access to the machine.
- Machines deliberately configured with test signing enabled and Secure Boot
  disabled (the documented, unsupported-for-daily-use test setup) unless the
  issue is a driver vulnerability that increases impact beyond that baseline.
- Missing features, ARM64 support status, or the absence of a Microsoft
  signature (tracked in [docs/SIGNING.md](docs/SIGNING.md)).
- Third-party products (VB-CABLE, VoiceMeeter, Virtual Audio Cable, Windows
  components).

## Test-signed certificate and secrets

- The public certificate `OpenVAC_LocalSigning.cer` is intentionally included
  in the v1.0 release package to let test machines trust the test-signed
  catalog. It is not a secret and cannot sign code by itself.
- The corresponding private key and password are kept off-repository. Never
  commit `.pfx`, `.pwd`, `.snk`, tokens, private keys or signing passwords.
- If you believe signing material or another secret has been exposed, report
  it privately right away using the process above.

## Safe testing

Only install OpenVAC in a Windows VM or dedicated test machine. Do not disable
Secure Boot or enable test signing on a machine you use for daily work. See
[docs/INSTALL.md](docs/INSTALL.md) and [docs/SIGNING.md](docs/SIGNING.md).
