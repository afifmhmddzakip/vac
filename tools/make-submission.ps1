#requires -Version 5.1
<#
.SYNOPSIS
  Builds an unsigned x64 driver bundle and CAB for Microsoft Partner Center
  attestation/WHQL submission.

.DESCRIPTION
  Runs tools\build.ps1 with -Pdb to produce unsigned driver packages, stages
  one folder per cable (Alpha, Beta, Charlie, Delta) with .sys/.inf/.cat/.pdb,
  creates a MakeCab DDF and builds OpenVAC_v<Version>.cab.

  If -EvThumbprint is supplied, the CAB is signed with that certificate from
  the current user's certificate store (for an EV hardware token/HSM, connect
  it and complete the PIN prompt). Microsoft requires the submitted CAB to be
  signed with an EV certificate registered to the Partner Center hardware
  dashboard account.

.PARAMETER Version
  DriverVer version for the submission; bump it for every new submission.

.PARAMETER OutDir
  Output folder. Default: dist\submission\OpenVAC_v<Version>.

.PARAMETER EvThumbprint
  SHA-1 thumbprint of the EV code-signing certificate in Cert:\CurrentUser\My.
  When omitted, the CAB is left unsigned.

.PARAMETER TimestampUrl
  RFC 3161 timestamp URL used when signing the CAB.

.PARAMETER KeepBuild
  Keep the intermediate build output under _build_tmp.

.EXAMPLE
  .\tools\make-submission.ps1 -Version 1.0.1.0

.EXAMPLE
  .\tools\make-submission.ps1 -Version 1.0.1.0 -EvThumbprint <thumbprint>
#>
[CmdletBinding()]
param(
    [ValidateSet('Alpha', 'Beta', 'Charlie', 'Delta')]
    [string[]]$Cables = @('Alpha', 'Beta', 'Charlie', 'Delta'),
    [string]$Version = '1.0.1.0',
    [string]$ToolRoot,
    [string]$OutDir,
    [string]$EvThumbprint,
    [string]$TimestampUrl = 'http://timestamp.digicert.com',
    [switch]$KeepBuild
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$workspaceRoot = Split-Path -Parent $projectRoot
if (-not $ToolRoot) { $ToolRoot = Join-Path $workspaceRoot '_work\tools' }
if (-not $OutDir) { $OutDir = Join-Path $projectRoot "dist\submission\OpenVAC_v$Version" }
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$buildScript = Join-Path $PSScriptRoot 'build.ps1'
$buildDist = Join-Path $OutDir '_build_tmp'
$stageDir = Join-Path $OutDir 'stage'
$finalCab = Join-Path $OutDir "OpenVAC_v$Version.cab"
$unsignedCab = Join-Path $OutDir "OpenVAC_v$Version-unsigned.cab"
$ddfPath = Join-Path $OutDir "OpenVAC_v$Version.ddf"

foreach ($path in @($buildDist, $stageDir)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
}
foreach ($path in @($finalCab, $unsignedCab, $ddfPath)) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
}

Write-Host "Building unsigned x64 packages with PDBs (version $Version)..."
& $buildScript -Cables $Cables -Architectures x64 -Version $Version -Pdb -DistRoot $buildDist -ToolRoot $ToolRoot

$pkgRoot = Join-Path $buildDist 'OpenVAC_Alpha_Beta_Charlie_Delta\x64'
$ddfLines = New-Object System.Collections.Generic.List[string]
$ddfLines.Add('.OPTION EXPLICIT')
$ddfLines.Add('.Set CabinetFileCountThreshold=0')
$ddfLines.Add('.Set FolderFileCountThreshold=0')
$ddfLines.Add('.Set FolderSizeThreshold=0')
$ddfLines.Add('.Set MaxCabinetSize=0')
$ddfLines.Add('.Set MaxDiskFileCount=0')
$ddfLines.Add('.Set MaxDiskSize=0')
$ddfLines.Add('.Set CompressionType=MSZIP')
$ddfLines.Add('.Set Cabinet=on')
$ddfLines.Add('.Set Compress=on')
$ddfLines.Add(".Set CabinetNameTemplate=OpenVAC_v$Version.cab")

foreach ($cable in $Cables) {
    $srcDir = Join-Path $pkgRoot $cable
    $dstDir = Join-Path $stageDir $cable
    New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
    $files = @(Get-ChildItem -LiteralPath $srcDir -File | Where-Object { $_.Extension -in '.sys', '.inf', '.cat', '.pdb' } | Sort-Object Name)
    $exts = @($files | ForEach-Object { $_.Extension.ToLowerInvariant() })
    foreach ($requiredExt in @('.sys', '.inf', '.cat', '.pdb')) {
        if ($exts -notcontains $requiredExt) {
            throw "Missing $requiredExt for $cable in $srcDir; build with -Pdb and check errors."
        }
    }
    foreach ($file in $files) {
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $dstDir $file.Name) -Force
    }
    $ddfLines.Add(".Set DestinationDir=$cable")
    foreach ($file in (Get-ChildItem -LiteralPath $dstDir -File | Sort-Object Name)) {
        $ddfLines.Add($file.FullName)
    }
}

Set-Content -LiteralPath $ddfPath -Value $ddfLines -Encoding ASCII

$makeCab = Join-Path $env:WINDIR 'System32\makecab.exe'
if (-not (Test-Path -LiteralPath $makeCab)) { throw "makecab.exe not found at $makeCab" }

Write-Host "Creating CAB: OpenVAC_v$Version.cab ..."
Push-Location $OutDir
try {
    & $makeCab /F $ddfPath /L $OutDir | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "makecab failed with exit code $LASTEXITCODE" }
} finally {
    Pop-Location
}

$diskDir = Join-Path $OutDir 'Disk1'
$builtCab = Get-ChildItem -LiteralPath $diskDir -Filter "OpenVAC_v$Version.cab" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $builtCab) { throw "makecab did not produce OpenVAC_v$Version.cab under $diskDir" }

Copy-Item -LiteralPath $builtCab.FullName -Destination $unsignedCab -Force
Copy-Item -LiteralPath $builtCab.FullName -Destination $finalCab -Force
Remove-Item -LiteralPath $diskDir -Recurse -Force
foreach ($extra in @('setup.inf', 'setup.rpt')) {
    $extraPath = Join-Path $OutDir $extra
    if (Test-Path -LiteralPath $extraPath) { Remove-Item -LiteralPath $extraPath -Force }
}

$signed = $false
$signStatus = 'UNSIGNED - sign this CAB with your EV certificate before submitting to Partner Center.'
if ($EvThumbprint) {
    $signtool = Join-Path $ToolRoot 'sdk\bin\10.0.26100.0\x64\signtool.exe'
    if (-not (Test-Path -LiteralPath $signtool)) { throw "signtool.exe not found at $signtool" }
    Write-Host "Signing CAB with certificate $EvThumbprint ..."
    & $signtool sign /fd sha256 /sha1 $EvThumbprint /tr $TimestampUrl /td sha256 /v $finalCab
    if ($LASTEXITCODE -ne 0) { throw "signtool sign failed with exit code $LASTEXITCODE" }
    & $signtool verify /pa /ph /v $finalCab | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "signtool verify failed with exit code $LASTEXITCODE" }
    $signed = $true
    $signStatus = "SIGNED with certificate $EvThumbprint (timestamp $TimestampUrl)."
} else {
    Write-Host 'No -EvThumbprint supplied: leaving the CAB unsigned.'
}

$cabHash = (Get-FileHash -LiteralPath $finalCab -Algorithm SHA256).Hash
$note = @"
# OpenVAC v$Version - Microsoft submission bundle

Status: $signStatus

Files in this folder:
- OpenVAC_v$Version.cab        Submission cabinet (one subfolder per driver package)
- OpenVAC_v$Version-unsigned.cab  Unsigned copy for reference
- OpenVAC_v$Version.ddf        MakeCab directive file used to create the CAB
- stage\                       Driver packages staged into the CAB (.sys, .inf, .cat, .pdb)

CAB SHA-256: $cabHash

CAB contents: $(($Cables | ForEach-Object { $_ }) -join ', ') (x64)

Next steps for Microsoft attestation signing:
1. Make sure the CAB is signed with your EV code-signing certificate and timestamped.
   Command used by tools\make-submission.ps1:
   signtool sign /fd sha256 /sha1 <EV-thumbprint> /tr $TimestampUrl /td sha256 /v OpenVAC_v$Version.cab
2. Sign in to the Partner Center hardware dashboard:
   https://partner.microsoft.com/dashboard/hardware/Search
   Select "Submit new hardware", upload OpenVAC_v$Version.cab, leave test-signing options
   unchecked, and request attestation signatures for Windows 10/11 x64.
3. Download the signed package from Partner Center. Microsoft replaces the catalog
   and appends its signature to the binaries; do not re-sign the returned files.
4. Verify on a Windows 11 x64 VM with Secure Boot enabled and test signing disabled:
   signtool verify /pa /ph /v OpenVACAlpha.sys
   signtool verify /pa /ph /v openvacalpha.cat
   Then install and run OpenVACLoopbackTest.exe (expected: OVERALL: PASS).

Policy note: Microsoft announced (18 Dec 2026) that from H2 2027 production drivers
for retail Windows devices must be HLK-tested and WHCP-signed; attestation signing
is intended for testing and pre-release validation.
"@
Set-Content -LiteralPath (Join-Path $OutDir 'SUBMISSION-README.md') -Value $note -Encoding UTF8

if (-not $KeepBuild) {
    Remove-Item -LiteralPath $buildDist -Recurse -Force
}

Write-Host ''
Write-Host "Submission folder : $OutDir"
Write-Host "Driver folders    : $(Join-Path $OutDir 'stage')"
Write-Host "CAB               : $finalCab"
Write-Host "CAB SHA-256       : $cabHash"
Write-Host "CAB status        : $signStatus"
Write-Host 'Next: submit the EV-signed CAB at https://partner.microsoft.com/dashboard/hardware/Search'
