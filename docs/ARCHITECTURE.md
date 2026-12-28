# Architecture

OpenVAC is a Windows kernel-mode audio driver built on KMDF 1.15 and PortCls
WaveRT. It is derived from [AudioMirror](https://github.com/JannesP/AudioMirror)
(MIT), which itself descends from Microsoft's SysVAD sample. One driver source
tree is compiled into four independent cable packages.

## High-level audio path

```text
Application plays audio
        |
        v
Speakers (VAC Alpha)                [render endpoint / wave filter]
        |
        v
MiniportWaveRTStream (render)  --->  Per-cable RingBuffer
                                          |  (16-bit stereo frames,
                                          |   prefill, overflow/underrun handling)
                                          v
Microphone (VAC Alpha)              [capture endpoint / wave filter]
        |
        v
MiniportWaveRTStream (capture)  <---  reads paired cable's ring buffer,
                                      resampling if render/capture rates differ
        |
        v
Application records audio
```

Every cable (Alpha, Beta, Charlie, Delta) runs as its own device and driver
instance with its own ring buffer. There is no shared audio data path between
cables, which is what makes playback on one cable silent on the capture
endpoints of the other three.

## Driver variants

The same `src\` files are compiled per cable. `tools\build.ps1` generates a
small `CableConfig.h` in the per-variant build directory that defines the cable
name, slug and endpoint names:

| Variant | Driver binary | Hardware ID | Service | Endpoints |
| --- | --- | --- | --- | --- |
| Alpha | `OpenVACAlpha.sys` | `OpenVACAlpha` | `OpenVACAlpha` | `Speakers (VAC Alpha)` / `Microphone (VAC Alpha)` |
| Beta | `OpenVACBeta.sys` | `OpenVACBeta` | `OpenVACBeta` | `Speakers (VAC Beta)` / `Microphone (VAC Beta)` |
| Charlie | `OpenVACCharlie.sys` | `OpenVACCharlie` | `OpenVACCharlie` | `Speakers (VAC Charlie)` / `Microphone (VAC Charlie)` |
| Delta | `OpenVACDelta.sys` | `OpenVACDelta` | `OpenVACDelta` | `Speakers (VAC Delta)` / `Microphone (VAC Delta)` |

Devices are root-enumerated by `OpenVACDeviceTool` / the installer (for example
hardware ID `OpenVACAlpha` becomes the device instance `ROOT\MEDIA\0000` with
hardware ID `Root\OpenVACAlpha`). The INF template is
`packaging\OpenVAC.inf.template`; per-variant INF files are generated and
validated with `InfVerif`/`Inf2Cat` during the build.

## Source layout

| File(s) | Role |
| --- | --- |
| `Driver.cpp`, `Driver.h` | `DriverEntry` / `FxDriverEntry`; KMDF driver initialization |
| `AdapterCommon.*`, `IAdapterCommon.h` | Adapter context, resource cleanup and reference counting |
| `MinipairDescriptorFactory.*`, `EndpointMinipair.h` | Descriptor factory and paired render/capture endpoint definitions |
| `MiniportTopology.*` | Topology filter (wave render/capture topology pins) |
| `MiniportWaveRT.*` | WaveRT miniport: pin formats, supported modes, stream creation, proposed-format handling |
| `MiniportWaveRTStream.*` | WaveRT stream implementation: DMA buffer movement, positions/notifications, capture read path, pairing checks |
| `MiniportWaveRTStreamAudioEngineNode.cpp` | `IMiniportStreamAudioEngineNode` / `...Node2` property handlers (volume, mute, peak meter, etc.) |
| `RingBuffer.*` | Single-producer/single-consumer frame ring with sample-rate conversion |
| `MicrophoneWaveProperties.h`, `SpeakerWaveProperties.h` | Supported format/mode tables (16-bit stereo 44.1 kHz / 48 kHz) |
| `MicrophoneTopologyPropertiesh.h`, `SpeakerTopologyProperties.h` | Topology property tables |
| `KsHelper.*`, `RegistryHelper.*`, `NewDelete.*`, `Macros.h`, `Globals.h` | PortCls/KS helpers, allocation and macros |
| `CableConfig.h` | Defaults for manual/IDE builds; replaced per variant by the build script |

## Streams and the ring buffer

- **Formats:** 16-bit stereo PCM (`WAVE_FORMAT_PCM`, 2 channels, 16-bit,
  44.1 kHz or 48 kHz). `nBlockAlign` is 4 bytes per frame.
- **Stream setup:** `MiniportWaveRT::NewStream` validates the requested format
  and signal-processing attributes, enforces per-pin stream limits and pairing,
  and creates a `MiniportWaveRTStream`. Each stream allocates a WaveRT DMA
  buffer and a ring buffer sized to four DMA buffers, storing the frame size
  (`nBlockAlign`) used by the ring.
- **Render side:** as the OS writes packets into the render DMA buffer, the
  stream copies them into the cable's `RingBuffer` (`Put`). The buffer is
  pre-filled to roughly half its capacity before releasing audio to the capture
  side, which absorbs normal timer jitter. If the render side outpaces capture,
  the oldest frames are dropped so the newest audio is kept.
- **Capture side:** when the OS requests capture data, the stream reads from
  the paired cable's ring buffer (`Take`). If the ring is empty or still
  pre-filling, the destination is zero-filled instead of blocking.
- **Sample-rate conversion:** if the paired render stream and the capture stream
  negotiated different sample rates (for example 48 kHz render into a 44.1 kHz
  capture stream), the capture side consumes source frames at the ratio
  `srcRate / dstRate` and linearly interpolates between adjacent source frames
  in a 32-bit fixed-point phase accumulator. When both rates match, it uses a
  straight frame copy.
- **Position updates:** the stream's byte displacement is advanced in whole
  frames using a carry accumulator, so a non-integer frame rate such as
  44.1 kHz never splits a stereo sample across position updates.
- **Teardown:** streams validate their partner pairing and clean up timers,
  notifications, DMA buffers, ring buffers and references during
  stop/reset/close so that one cable cannot read another cable's ring.

## Kernel-mode helpers and install flow

- `OpenVACDeviceTool.exe` (built from `packaging\src\OpenVACDeviceTool.cs`)
  creates/removes the root-enumerated device node and triggers driver
  installation.
- `Install-OpenVAC.ps1` validates the local test certificate thumbprint,
  installs it into `LocalMachine\Root` and `LocalMachine\TrustedPublisher`,
  stages each package with `pnputil`/`UpdateDriverForPlugAndPlayDevices` and
  reports endpoint names.
- `OpenVACLoopbackTest.exe` (built from `tools\OpenVACLoopbackTest.cs`) opens
  the MME endpoints, plays a 1 kHz tone on each cable's playback endpoint and
  checks:
  1. the same cable's recording endpoint receives the tone at the expected
     level (4 loopback tests), and
  2. every other cable's recording endpoint stays silent (12 crosstalk tests).

## Verification summary

Tested on Windows 11 x64 in a VM with test signing enabled:

- 4/4 driver services running, 4/4 MEDIA devices `OK` (problem code 0).
- 4/4 loopback tests pass (`maxToneAmp=13088.2`, `maxRms=9254.7`,
  `peakAbs≈13106`, 14 buffers × 48,000 bytes).
- 12/12 crosstalk tests silent (`maxToneAmp=0.0`, `maxRms≈0.5`, `peakAbs≤1`).
- Clean uninstall with `-RemoveTrust` followed by fresh reinstall verified.

Security/signing limitations and the Microsoft signing path are covered in
[SIGNING.md](SIGNING.md).
