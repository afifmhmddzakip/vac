# Installing and testing OpenVAC

This guide covers the **v1.0 test-signed x64 package** on a Windows 10/11 x64
virtual machine or dedicated test machine. Read [SIGNING.md](SIGNING.md) for the
Secure Boot / Microsoft-signed path.

> [!WARNING]
> The v1.0 package is signed with a local self-signed test certificate. It is
> only for a VM or a dedicated test machine. Do not disable Secure Boot or
> enable test signing on a daily-use host, and never install test-signed drivers
> on a machine you rely on for normal work.

## Prerequisites

- Windows 10 or Windows 11 x64 (the right-click **Test Mode** watermark is
  expected while test signing is on).
- Administrator rights.
- `OpenVAC_Alpha_Beta_Charlie_Delta.zip` from the
  [v1.0 release](https://github.com/afifmhmddzakip/vac/releases/tag/v1.0).
- Secure Boot **disabled** in the VM/firmware settings.
- Test signing **enabled** in Windows.
- If the test machine uses BitLocker, suspend BitLocker protection before
  changing boot settings so you are not locked out by a recovery prompt.

### Enable test signing

Open an elevated Command Prompt or PowerShell:

```cmd
bcdedit /set testsigning on
```

Restart Windows. Confirm the setting took effect:

```cmd
bcdedit /enum {current} | findstr /i testsigning
```

You should see `testsigning Yes` and Windows should show the **Test Mode**
watermark on the desktop. If the command fails or the driver still does not
load, check that Secure Boot is actually disabled in the firmware/VM settings.

## Install

1. Extract `OpenVAC_Alpha_Beta_Charlie_Delta.zip` to a local folder.
2. Double-click **`Install-All.cmd`** and approve the UAC prompt.
   - For a single cable use `Install-Alpha.cmd`, `Install-Beta.cmd`,
     `Install-Charlie.cmd` or `Install-Delta.cmd`.
3. The script:
   - trusts `OpenVAC_LocalSigning.cer` in `LocalMachine\Root` and
     `LocalMachine\TrustedPublisher`;
   - stages the driver package(s) in the DriverStore;
   - creates the root-enumerated device node(s);
   - installs the driver for hardware ID `OpenVACAlpha`,
     `OpenVACBeta`, `OpenVACCharlie` or `OpenVACDelta`.
4. Restart Windows.

### PowerShell options

The `.cmd` files are thin wrappers around `Install-OpenVAC.ps1`:

```powershell
.\Install-OpenVAC.ps1 -Name All
.\Install-OpenVAC.ps1 -Name Alpha
.\Install-OpenVAC.ps1 -Name All -Uninstall
.\Install-OpenVAC.ps1 -Name All -Uninstall -RemoveTrust
.\Install-OpenVAC.ps1 -Name All -NoPause
```

`-Arch` defaults to the running Windows architecture. The v1.0 release contains
x64 packages only.

## Verify

After the restart:

1. Open **Sound settings** or run `mmsys.cpl`. Each cable should appear as:

   | Cable | Playback | Recording |
   | --- | --- | --- |
   | Alpha | `Speakers (VAC Alpha)` | `Microphone (VAC Alpha)` |
   | Beta | `Speakers (VAC Beta)` | `Microphone (VAC Beta)` |
   | Charlie | `Speakers (VAC Charlie)` | `Microphone (VAC Charlie)` |
   | Delta | `Speakers (VAC Delta)` | `Microphone (VAC Delta)` |

2. Check the services and devices from an elevated prompt:

   ```cmd
   sc query OpenVACAlpha
   sc query OpenVACBeta
   sc query OpenVACCharlie
   sc query OpenVACDelta
   ```

   Each should report `STATE : 4 RUNNING`.

   ```powershell
   Get-PnpDevice -Class MEDIA |
     Where-Object { $_.FriendlyName -like 'VAC *' } |
     Select-Object Status, FriendlyName, InstanceId
   ```

   All four should report `OK` with problem code `0`.

3. Run the loopback and isolation test from an elevated prompt in the extracted
   folder:

   ```cmd
   OpenVACLoopbackTest.exe
   ```

   Expected summary:

   ```text
   RESULT AlphaLoopback: PASS ... buffers=14 ...
   RESULT BetaLoopback: PASS ...
   RESULT CharlieLoopback: PASS ...
   RESULT DeltaLoopback: PASS ...
   RESULT AlphaToBetaCrosstalk: PASS (silent) ...
   ... (12 crosstalk checks total) ...
   OVERALL: PASS
   ```

   The test plays a 1 kHz tone on each cable and verifies it is captured on
   that same cable, then checks that playback on one cable is silent on every
   other cable's recording endpoint.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Device Manager shows **Code 52** ("Windows cannot verify the digital signature...") | Secure Boot is on, test signing is off, or the local test certificate is not trusted | Use a VM/test machine with Secure Boot off; enable test signing with `bcdedit /set testsigning on`; reboot; re-run the installer. For Secure Boot machines, a Microsoft-signed build is required. |
| Service fails to start with **error 577** / `STATUS_INVALID_IMAGE_HASH` | Same as above — kernel signature check failed | Same as above. |
| Installer rejects the catalog or reports an untrusted signature | `OpenVAC_LocalSigning.cer` was not trusted or does not match the expected thumbprint | Re-run the official installer; do not mix files from different builds. |
| No VAC endpoints in Sound settings | Driver did not load, or Windows has not restarted yet | Reboot; check Device Manager and `sc query` for each service. |
| Only some cables are present | Only some packages were installed, or device nodes are in an error state | Run `Install-All.cmd`, reboot, and check each service. |
| `OpenVACLoopbackTest.exe` fails or is silent | Endpoints disabled in Sound settings, another app holds an exclusive-mode stream, or driver is not running | Close audio apps, check Sound settings, confirm all four devices are `OK`, and re-run as administrator. Attach the test log when opening an issue. |

When opening an issue, include the output of `winver`, `bcdedit /enum {current}`,
`Get-PnpDevice -Class MEDIA`, and `OpenVACLoopbackTest.exe` — see the issue
template.

## Uninstall

From the extracted folder:

```cmd
Uninstall-All.cmd
```

or remove one cable with `Uninstall-Alpha.cmd`, `Uninstall-Beta.cmd`,
`Uninstall-Charlie.cmd` or `Uninstall-Delta.cmd`. Restart Windows afterwards.

To also remove the local test certificate from `LocalMachine\Root` and
`LocalMachine\TrustedPublisher`, run:

```cmd
Uninstall-All-RemoveTrust.cmd
```

Then restore the test machine's security configuration:

```cmd
bcdedit /set testsigning off
```

Restart, re-enable Secure Boot in the firmware/VM settings if it was disabled,
and confirm the Test Mode watermark is gone. If the machine is a normal
workstation rather than a test machine, leave Secure Boot enabled and install
only a Microsoft-signed release once available.
