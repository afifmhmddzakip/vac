#requires -Version 5.1
<#
.SYNOPSIS
  Builds the OpenVAC virtual audio cable driver packages from source.

.DESCRIPTION
  Compiles src\ for each cable variant and architecture into a separate kernel
  driver, generates the matching INF, stamps it, runs Inf2Cat/InfVerif and
  optionally signs the binaries and catalogs with a test certificate.

  The script expects a portable toolchain layout under -ToolRoot:
    llvm\bin\clang-cl.exe
    msvc_bin\link.exe, msvc_bin\*.dll (MSVC linker plus its runtime files)
    msvc\include\vcruntime.h (MSVC CRT headers)
    wdk_full\c\...            (WDK headers/libs/tools, x64 and arm64 as needed)
    sdk_cpp\c\...             (Windows SDK headers/libs, x64)
    sdk_cpp_arm64\c\...       (Windows SDK headers/libs for arm64, optional)
    sdk\bin\10.0.26100.0\x64\signtool.exe

  The installer and test helper assemblies are compiled with the .NET Framework
  C# compiler (csc.exe) that ships with Windows. The script also stages the
  installer scripts and creates dist\OpenVAC_Alpha_Beta_Charlie_Delta.zip.

.PARAMETER SignPfx
  Optional PFX file used to sign each .sys and .cat.

.PARAMETER SignPassword
  Plain-text password for -SignPfx.

.PARAMETER CertFile
  Optional public certificate (.cer) copied to the distribution folder.
#>
[CmdletBinding()]
param(
    [ValidateSet('Alpha', 'Beta', 'Charlie', 'Delta')]
    [string[]]$Cables = @('Alpha', 'Beta', 'Charlie', 'Delta'),
    [ValidateSet('x64', 'arm64')]
    [string[]]$Architectures = @('x64'),
    [string]$ToolRoot,
    [string]$DistRoot,
    [string]$Version = '1.0.0.0',
    [string]$WdkHeaderVersion = '10.0.26100.0',
    [string]$KmdfVersion = '1.15',
    [string]$SignPfx,
    [string]$SignPassword,
    [string]$CertFile,
    [switch]$SkipCompile,
    [switch]$KeepObj,
    [switch]$Pdb
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$workspaceRoot = Split-Path -Parent $projectRoot
if (-not $ToolRoot) { $ToolRoot = Join-Path $workspaceRoot '_work\tools' }
if (-not $DistRoot) { $DistRoot = Join-Path $projectRoot 'dist' }
$srcDir = Join-Path $projectRoot 'src'
$templatePath = Join-Path $projectRoot 'packaging\OpenVAC.inf.template'
$buildRoot = Join-Path $projectRoot 'build'

$llvmBin = Join-Path $ToolRoot 'llvm\bin'
$clangCl = Join-Path $llvmBin 'clang-cl.exe'
# lld-link 23.1.7 emits images that Windows rejects with STATUS_CONFLICTING_ADDRESSES
# (service start error 487) for kernel drivers, so link with MSVC link.exe.
$msvcLink = Join-Path $ToolRoot 'msvc_bin\link.exe'
$msvcInclude = Join-Path $ToolRoot 'msvc\include'
$stampInf = Join-Path $ToolRoot "wdk_full\c\bin\$WdkHeaderVersion\x64\stampinf.exe"
$inf2Cat = Join-Path $ToolRoot "wdk_full\c\bin\$WdkHeaderVersion\x86\Inf2Cat.exe"
$infVerif = Join-Path $ToolRoot "wdk_full\c\tools\$WdkHeaderVersion\x64\infverif.exe"
$signTool = Join-Path $ToolRoot 'sdk\bin\10.0.26100.0\x64\signtool.exe'

foreach ($required in @($clangCl, $msvcLink, $templatePath, (Join-Path $msvcInclude 'vcruntime.h'), $stampInf, $inf2Cat, $infVerif)) {
    if (-not (Test-Path -LiteralPath $required)) {
        throw "Required build component not found: $required"
    }
}
if ($SignPfx -and -not (Test-Path -LiteralPath $SignPfx)) {
    throw "Signing PFX not found: $SignPfx"
}
if ($SignPfx -and -not (Test-Path -LiteralPath $signTool)) {
    throw "signtool.exe not found: $signTool"
}

$archConfig = @{
    x64 = @{
        Defines    = @('/D_WIN64', '/D_AMD64_', '/DAMD64')
        WdkRoot    = (Join-Path $ToolRoot 'wdk_full\c')
        SdkRoot    = (Join-Path $ToolRoot 'sdk_cpp\c')
        WdkArch    = 'x64'
        SdkArch    = 'x64'
        StampArch  = 'amd64'
        RuntimeLib = (Join-Path $ToolRoot "llvm\lib\clang\23\lib\windows\clang_rt.builtins-x86_64.lib")
        InfOs      = '10_X64'
    }
    arm64 = @{
        Defines    = @('/D_WIN64', '/D_ARM64_', '/DARM64')
        WdkRoot    = (Join-Path $ToolRoot 'wdk_full_arm64\c')
        SdkRoot    = (Join-Path $ToolRoot 'sdk_cpp_arm64\c')
        WdkArch    = 'arm64'
        SdkArch    = 'arm64'
        StampArch  = 'arm64'
        RuntimeLib = (Join-Path $ToolRoot "llvm\lib\clang\23\lib\windows\clang_rt.builtins-aarch64.lib")
        InfOs      = '10_ARM64'
    }
}

$sourceFiles = Get-ChildItem -LiteralPath $srcDir -Filter '*.cpp' | Sort-Object Name
if ($sourceFiles.Count -eq 0) { throw "No source files in $srcDir" }

function Invoke-Native {
    param([string]$Exe, [string[]]$Arguments, [string]$What)
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $Exe @Arguments 2>&1 | ForEach-Object { $_.ToString() }
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($code -ne 0) {
        $output | ForEach-Object { Write-Host $_ }
        throw "$What failed (exit $code): $Exe"
    }
    return $output
}

function New-CableConfig {
    param([string]$Cable, [string]$Path)
    $content = @"
#pragma once
#define OPENVAC_CABLE_NAME      L"VAC $Cable"
#define OPENVAC_CABLE_SLUG      "$($Cable.ToLowerInvariant())"
#define OPENVAC_WAVE_CAPTURE    L"WaveCapture$Cable"
#define OPENVAC_TOPO_CAPTURE    L"TopologyCapture$Cable"
#define OPENVAC_WAVE_RENDER     L"WaveRender$Cable"
#define OPENVAC_TOPO_RENDER     L"TopologyRender$Cable"
"@
    Set-Content -LiteralPath $Path -Value $content -Encoding ASCII
}

function New-CableInf {
    param([string]$Cable, [string]$Path)
    $sysBase = "OpenVAC$Cable"
    $text = Get-Content -LiteralPath $templatePath -Raw -Encoding UTF8
    $replacements = @{
        '@CABLE@'            = $Cable
        '@SYS_BASE@'         = $sysBase
        '@KS_WAVE_CAPTURE@'  = "WaveCapture$Cable"
        '@KS_TOPO_CAPTURE@'  = "TopologyCapture$Cable"
        '@KS_WAVE_RENDER@'   = "WaveRender$Cable"
        '@KS_TOPO_RENDER@'   = "TopologyRender$Cable"
        '@RENDER_FRIENDLY@'  = "VAC $Cable"
        # Windows exposes capture endpoints as "Microphone (VAC <Cable>)".
        '@CAPTURE_FRIENDLY@' = "VAC $Cable"
    }
    foreach ($key in $replacements.Keys) {
        $text = $text.Replace($key, $replacements[$key])
    }
    if ($text -match '@[A-Z_]+@') {
        throw "Unreplaced token in INF template: $($Matches[0])"
    }
    Set-Content -LiteralPath $Path -Value $text -Encoding ASCII
}

foreach ($arch in $Architectures) {
    $cfg = $archConfig[$arch]
    $wdkRoot = $cfg.WdkRoot
    $sdkRoot = $cfg.SdkRoot
    $wdkIncBase = Join-Path $wdkRoot "Include\$WdkHeaderVersion"
    $wdkKmInclude = Join-Path $wdkIncBase 'km'
    $wdkSharedInclude = Join-Path $wdkIncBase 'shared'
    $wdfInclude = Join-Path $wdkRoot "Include\wdf\kmdf\$KmdfVersion"
    $sdkIncBase = Join-Path $sdkRoot "Include\$WdkHeaderVersion"
    $wdkKmLib = Join-Path $wdkRoot "Lib\$WdkHeaderVersion\km\$($cfg.WdkArch)"
    $wdkLibFile = Join-Path $wdkKmLib 'ntoskrnl.lib'
    $wdfLib = Join-Path $wdkRoot "Lib\wdf\kmdf\$($cfg.WdkArch)\$KmdfVersion"
    $sdkUmLib = Join-Path $sdkRoot "um\$($cfg.SdkArch)"
    $sdkUcrtLib = Join-Path $sdkRoot "ucrt\$($cfg.SdkArch)"

    foreach ($p in @($wdkKmInclude, $wdfInclude, $sdkIncBase, $wdkKmLib, $wdfLib, $sdkUmLib, $sdkUcrtLib)) {
        if (-not (Test-Path -LiteralPath $p)) { throw "Toolchain path missing for ${arch}: $p" }
    }

    $commonDefines = @(
        '/D_WIN32_WINNT=0x0A00',
        '/DNTDDI_VERSION=0x0A000007',
        '/D_NEW_DELETE_OPERATORS_',
        '/D_KERNEL_MODE=1'
    ) + $cfg.Defines

    $compileFlags = @(
        '/nologo', '/c', '/kernel', '/GS-', '/GR-', '/EHs-c-', '/Zc:threadSafeInit-',
        '/W3', '/utf-8'
    ) + $commonDefines
    if ($Pdb) { $compileFlags += '/Z7' }

    $linkLibs = @(
        'WdfDriverEntry.lib', 'WdfLdr.lib', 'portcls.lib', 'ks.lib', 'ksguid.lib',
        'stdunk.lib', 'ntoskrnl.lib', 'hal.lib', 'wmilib.lib', 'ntstrsafe.lib',
        'BufferOverflowK.lib', 'libcntpr.lib'
    )
    if (Test-Path -LiteralPath $cfg.RuntimeLib) { $linkLibs += $cfg.RuntimeLib }

    $archDist = Join-Path $DistRoot "OpenVAC_Alpha_Beta_Charlie_Delta\$arch"

    foreach ($cable in $Cables) {
        $sysBase = "OpenVAC$cable"
        $objDir = Join-Path $buildRoot "$arch\$cable"
        $pkgDir = Join-Path $archDist $cable
        New-Item -ItemType Directory -Path $objDir -Force | Out-Null
        New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null

        $cableConfig = Join-Path $objDir 'CableConfig.h'
        New-CableConfig -Cable $cable -Path $cableConfig

        $includes = @(
            "-I$objDir",
            "-I$srcDir",
            "-I$wdfInclude",
            "-I$wdkKmInclude",
            "-I$wdkSharedInclude",
            "-I$msvcInclude",
            "-I$($sdkIncBase)\ucrt",
            "-I$($sdkIncBase)\shared",
            "-I$($sdkIncBase)\um"
        )

        $objs = @()
        if (-not $SkipCompile -or -not (Test-Path -LiteralPath (Join-Path $pkgDir "$sysBase.sys"))) {
            Write-Host "[$arch/$cable] compiling $($sourceFiles.Count) source files..."
            foreach ($src in $sourceFiles) {
                $obj = Join-Path $objDir ($src.BaseName + '.obj')
                $objs += $obj
                $args = $compileFlags + $includes + @("/Fo$obj", $src.FullName)
                Invoke-Native -Exe $clangCl -Arguments $args -What "compile $($src.Name) ($arch/$cable)" | Out-Null
            }

            $sysPath = Join-Path $pkgDir "$sysBase.sys"
            Write-Host "[$arch/$cable] linking $sysBase.sys..."
            $linkArgs = @(
                '/nologo', '/DRIVER', '/SUBSYSTEM:NATIVE', '/ENTRY:FxDriverEntry', '/NODEFAULTLIB',
                "/OUT:$sysPath"
            )
            if ($Pdb) {
                # PDBs are required in Partner Center attestation/WHQL submissions
                # for Microsoft's automated crash analysis. /PDBALTPATH keeps the
                # symbol path portable instead of embedding a local build path.
                $pdbPath = Join-Path $pkgDir "$sysBase.pdb"
                $linkArgs += @('/DEBUG', "/PDB:$pdbPath", '/PDBALTPATH:%_PDB%')
            }
            $linkArgs += @(
                "/LIBPATH:$wdkKmLib", "/LIBPATH:$wdfLib", "/LIBPATH:$sdkUmLib", "/LIBPATH:$sdkUcrtLib"
            ) + $objs + $linkLibs
            Invoke-Native -Exe $msvcLink -Arguments $linkArgs -What "link $arch/$cable" | Out-Null
        }

        Write-Host "[$arch/$cable] generating INF..."
        $infPath = Join-Path $pkgDir "$sysBase.inf"
        New-CableInf -Cable $cable -Path $infPath

        Invoke-Native -Exe $stampInf -Arguments @('-f', $infPath, '-a', $cfg.StampArch, '-d', '*', '-v', $Version, '-k', $KmdfVersion) -What "stampinf $arch/$cable" | Out-Null

        # Local/dev packages are test-signed (embedded .sys signature plus
        # catalog) for use with TESTSIGNING enabled on a test machine. For
        # public Secure Boot distribution, submit the unsigned binaries and
        # catalog to Microsoft attestation/WHQL signing instead.
        if ($SignPfx) {
            Write-Host "[$arch/$cable] signing driver..."
            $sysPath = Join-Path $pkgDir "$sysBase.sys"
            Invoke-Native -Exe $signTool -Arguments @('sign', '/fd', 'sha256', '/f', $SignPfx, '/p', $SignPassword, $sysPath) -What "sign sys $arch/$cable" | Out-Null
        }
    }

    # One catalog per package directory after all binaries and INFs are final.
    foreach ($cable in $Cables) {
        $sysBase = "OpenVAC$cable"
        $pkgDir = Join-Path $archDist $cable
        $infPath = Join-Path $pkgDir "$sysBase.inf"
        $catPath = Join-Path $pkgDir "$sysBase.cat"
        if (Test-Path -LiteralPath $catPath) { Remove-Item -LiteralPath $catPath -Force }

        Write-Host "[$arch/$cable] validating INF..."
        Invoke-Native -Exe $infVerif -Arguments @('/w', $infPath) -What "infverif /w $arch/$cable" | ForEach-Object { Write-Host "  $_" }
        Invoke-Native -Exe $inf2Cat -Arguments @("/driver:$pkgDir", "/os:$($cfg.InfOs)") -What "Inf2Cat $arch/$cable" | ForEach-Object { Write-Host "  $_" }

        if (-not (Test-Path -LiteralPath $catPath)) { throw "Catalog not produced: $catPath" }

        if ($SignPfx) {
            Write-Host "[$arch/$cable] signing catalog..."
            Invoke-Native -Exe $signTool -Arguments @('sign', '/fd', 'sha256', '/f', $SignPfx, '/p', $SignPassword, $catPath) -What "sign cat $arch/$cable" | Out-Null
        }
    }
}

$zipRoot = Join-Path $DistRoot 'OpenVAC_Alpha_Beta_Charlie_Delta'
New-Item -ItemType Directory -Path $zipRoot -Force | Out-Null

Write-Host 'Staging installer and helper files...'
$packagingDir = Join-Path $projectRoot 'packaging'
Copy-Item -LiteralPath (Join-Path $packagingDir 'Install-OpenVAC.ps1') -Destination (Join-Path $zipRoot 'Install-OpenVAC.ps1') -Force
Get-ChildItem -LiteralPath $packagingDir -Filter '*.cmd' | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $zipRoot $_.Name) -Force
}
Copy-Item -LiteralPath (Join-Path $packagingDir 'src\OpenVACDeviceTool.cs') -Destination (Join-Path $zipRoot 'OpenVACDeviceTool.cs') -Force
Copy-Item -LiteralPath (Join-Path $projectRoot 'tools\src\OpenVACLoopbackTest.cs') -Destination (Join-Path $zipRoot 'OpenVACLoopbackTest.cs') -Force

$cscCandidates = @(
    (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
    (Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
)
$csc = $cscCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $csc) { throw 'C# compiler csc.exe (.NET Framework 4.x) not found under %WINDIR%\Microsoft.NET' }

foreach ($helper in @('OpenVACDeviceTool', 'OpenVACLoopbackTest')) {
    Invoke-Native -Exe $csc -Arguments @(
        '/nologo', '/optimize+', '/target:exe',
        "/out:$(Join-Path $zipRoot "$helper.exe")",
        (Join-Path $zipRoot "$helper.cs")
    ) -What "compile $helper" | Out-Null
}

if ($CertFile) {
    if (-not (Test-Path -LiteralPath $CertFile)) { throw "Certificate file not found: $CertFile" }
    Copy-Item -LiteralPath $CertFile -Destination (Join-Path $zipRoot 'OpenVAC_LocalSigning.cer') -Force
}

$zipPath = Join-Path $DistRoot 'OpenVAC_Alpha_Beta_Charlie_Delta.zip'
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
Compress-Archive -Path (Join-Path $zipRoot '*') -DestinationPath $zipPath -CompressionLevel Optimal

Write-Host "Build complete: $DistRoot"
Write-Host "Package archive: $zipPath"
