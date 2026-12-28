# Third-party notices

OpenVAC is an independent open-source virtual audio cable driver. It does not
contain or redistribute VB-CABLE binaries or source code.

## AudioMirror

The OpenVAC driver is derived from and refactored from AudioMirror.

- Project: AudioMirror — https://github.com/JannesP/AudioMirror
- Copyright: Copyright (c) 2020 Jannes Peters
- License: MIT License (see `LICENSE`)

AudioMirror's original MIT copyright notice is retained in `LICENSE`.

## Microsoft Windows Driver Samples (SysVAD)

AudioMirror is itself derived from Microsoft's SysVAD sample driver, and parts
of the PortCls/WaveRT/KS driver architecture and sample helpers in this
repository originate from that lineage.

- Project: Windows Driver Samples — https://github.com/microsoft/Windows-driver-samples
- Copyright: Copyright (c) Microsoft Corporation
- License: MIT License

## Build-time components

The build script uses the Windows Driver Kit (WDK), Windows SDK, LLVM/clang-cl
and the Microsoft C/C++ linker. These components are not redistributed in this
repository or in the binary package; they are only used to compile and sign
the driver on a development machine.
