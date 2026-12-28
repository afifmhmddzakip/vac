<#
.SYNOPSIS
  Installs or removes the OpenVAC Alpha, Beta, Charlie and Delta virtual audio cables.

.DESCRIPTION
  OpenVAC is an open-source virtual audio cable driver (MIT licensed, based on
  AudioMirror). Each cable is a root-enumerated audio device whose playback
  endpoint loops back into its recording endpoint.

  These packages are signed with a self-signed test certificate
  (OpenVAC_LocalSigning.cer). Installing trusts that certificate in
  LocalMachine\Root and LocalMachine\TrustedPublisher so Windows accepts the
  driver on test machines. Production/public distribution requires Microsoft
  attestation or WHQL signing instead.

  No driver is installed until you run this script yourself as administrator.

.PARAMETER Name
  Alpha, Beta, Charlie, Delta or All.

.PARAMETER Arch
  x64 or arm64. Defaults to the architecture of the running Windows.

.PARAMETER Uninstall
  Removes the selected device node(s) and driver package(s) from DriverStore.

.PARAMETER RemoveTrust
  With -Uninstall, also removes OpenVAC_LocalSigning.cer from the LocalMachine
  Root and TrustedPublisher stores.

.PARAMETER NoPause
  Do not wait for Enter when finished (for scripted use).

.EXAMPLE
  .\Install-OpenVAC.ps1 -Name All
  .\Install-OpenVAC.ps1 -Name Alpha
  .\Install-OpenVAC.ps1 -Name All -Uninstall
  .\Install-OpenVAC.ps1 -Name All -Uninstall -RemoveTrust
#>
[CmdletBinding()]
param(
    [ValidateSet('Alpha', 'Beta', 'Charlie', 'Delta', 'All')]
    [string]$Name = 'All',

    [ValidateSet('x64', 'arm64')]
    [string]$Arch,

    [switch]$Uninstall,
    [switch]$RemoveTrust,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'

if (-not $Arch) {
    $procArch = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $procArch = $env:PROCESSOR_ARCHITEW6432 }
    if ($procArch -eq 'ARM64') { $Arch = 'arm64' } else { $Arch = 'x64' }
}

$script:CertThumbprint = '1B60A4543083FA35B325F26A27D8977C95CF2771'
$script:CertSubject = 'CN=OpenVAC Local Test Signing'

$script:Packages = @{
    Alpha = [pscustomobject]@{
        Key = 'Alpha'; Title = 'VAC Alpha'; Inf = 'OpenVACAlpha.inf'; Catalog = 'openvacalpha.cat'
        Hwid = 'OpenVACAlpha'; Device = 'VAC Alpha'; Render = 'VAC Alpha'; Capture = 'VAC Alpha'
    }
    Beta = [pscustomobject]@{
        Key = 'Beta'; Title = 'VAC Beta'; Inf = 'OpenVACBeta.inf'; Catalog = 'openvacbeta.cat'
        Hwid = 'OpenVACBeta'; Device = 'VAC Beta'; Render = 'VAC Beta'; Capture = 'VAC Beta'
    }
    Charlie = [pscustomobject]@{
        Key = 'Charlie'; Title = 'VAC Charlie'; Inf = 'OpenVACCharlie.inf'; Catalog = 'openvaccharlie.cat'
        Hwid = 'OpenVACCharlie'; Device = 'VAC Charlie'; Render = 'VAC Charlie'; Capture = 'VAC Charlie'
    }
    Delta = [pscustomobject]@{
        Key = 'Delta'; Title = 'VAC Delta'; Inf = 'OpenVACDelta.inf'; Catalog = 'openvacdelta.cat'
        Hwid = 'OpenVACDelta'; Device = 'VAC Delta'; Render = 'VAC Delta'; Capture = 'VAC Delta'
    }
}

function Test-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Complete-Script {
    param([int]$Code)
    if (-not $NoPause) {
        Write-Host ''
        try { [void](Read-Host 'Press Enter to close') } catch { }
    }
    exit $Code
}

function Get-TargetPackages {
    if ($Name -eq 'All') {
        return @($script:Packages.Alpha, $script:Packages.Beta, $script:Packages.Charlie, $script:Packages.Delta)
    }
    return @($script:Packages[$Name])
}

function Get-SigningCertificate {
    $cerPath = Join-Path $PSScriptRoot 'OpenVAC_LocalSigning.cer'
    if (-not (Test-Path -LiteralPath $cerPath)) {
        throw "Signing certificate not found: $cerPath"
    }
    $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($cerPath)
    if ($cert.Thumbprint -ne $script:CertThumbprint) {
        throw "Unexpected signing certificate thumbprint: $($cert.Thumbprint)"
    }
    return $cert
}

function Add-CertificateTrust {
    param([System.Security.Cryptography.X509Certificates.X509Certificate2]$Cert)
    foreach ($storeName in @('Root', 'TrustedPublisher')) {
        $store = New-Object System.Security.Cryptography.X509Certificates.X509Store(
            $storeName,
            [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine)
        try {
            $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
            $found = @($store.Certificates | Where-Object { $_.Thumbprint -eq $Cert.Thumbprint })
            if ($found.Count -eq 0) {
                $store.Add($Cert)
                Write-Host "Trusted local test signing certificate in LocalMachine\$storeName."
            }
            else {
                Write-Host "Local test signing certificate already trusted in LocalMachine\$storeName."
            }
        }
        finally {
            $store.Close()
        }
    }
}

function Remove-CertificateTrust {
    param([System.Security.Cryptography.X509Certificates.X509Certificate2]$Cert)
    foreach ($storeName in @('Root', 'TrustedPublisher')) {
        $store = New-Object System.Security.Cryptography.X509Certificates.X509Store(
            $storeName,
            [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine)
        try {
            $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
            $found = @($store.Certificates | Where-Object { $_.Thumbprint -eq $Cert.Thumbprint })
            foreach ($item in $found) { $store.Remove($item) }
            if ($found.Count -gt 0) {
                Write-Host "Removed local test signing certificate from LocalMachine\$storeName."
            }
            else {
                Write-Host "Local test signing certificate was not present in LocalMachine\$storeName."
            }
        }
        finally {
            $store.Close()
        }
    }
}

function Invoke-PnpUtil {
    param([string[]]$Arguments)
    $output = & pnputil.exe @Arguments 2>&1 | Out-String
    return [pscustomobject]@{
        Code   = $LASTEXITCODE
        Output = $output
    }
}

function Get-PublishedDriverNames {
    param([string]$OriginalInfName)
    $result = Invoke-PnpUtil @('/enum-drivers')
    if ($result.Code -ne 0) { return @() }
    $blocks = $result.Output -split '(?:\r?\n){2,}'
    $names = @()
    foreach ($block in $blocks) {
        if ($block -and $block -match [regex]::Escape($OriginalInfName)) {
            $match = [regex]::Match($block, '(?im)\boem\d+\.inf\b')
            if ($match.Success) { $names += $match.Value.ToLowerInvariant() }
        }
    }
    return @($names | Sort-Object -Unique)
}

function Install-OnePackage {
    param([pscustomobject]$Package, [string]$ToolPath)

    $packageDir = Join-Path $PSScriptRoot (Join-Path $Arch $Package.Key)
    $infPath = Join-Path $packageDir $Package.Inf
    $catPath = Join-Path $packageDir $Package.Catalog
    $sysPath = Join-Path $packageDir ([System.IO.Path]::ChangeExtension($Package.Inf, '.sys'))
    if (-not (Test-Path -LiteralPath $infPath)) { throw "Missing INF: $infPath" }
    if (-not (Test-Path -LiteralPath $catPath)) { throw "Missing catalog: $catPath" }
    if (-not (Test-Path -LiteralPath $sysPath)) { throw "Missing driver binary: $sysPath" }

    $sig = Get-AuthenticodeSignature -LiteralPath $catPath
    if ($sig.Status -ne 'Valid' -or -not $sig.SignerCertificate -or
        $sig.SignerCertificate.Thumbprint -ne $script:CertThumbprint) {
        throw "Catalog signature verification failed for '$catPath' (status: $($sig.Status))."
    }

    Write-Host ''
    Write-Host "=== Installing $($Package.Title) ===" -ForegroundColor Cyan

    Write-Host 'Staging driver package in DriverStore...'
    $stage = Invoke-PnpUtil @('/add-driver', $infPath)
    if ($stage.Code -ne 0 -and $stage.Code -ne 3010) {
        Write-Host $stage.Output.Trim()
        throw "pnputil /add-driver failed for $($Package.Inf) (exit $($stage.Code))."
    }

    Write-Host 'Creating/updating device node and installing driver...'
    & $ToolPath install $infPath $Package.Hwid $Package.Device | ForEach-Object { Write-Host "  $_" }
    if ($LASTEXITCODE -ne 0) {
        throw "Driver installation failed for $($Package.Title) (exit $LASTEXITCODE)."
    }

    Write-Host 'Device status:'
    & $ToolPath status $Package.Hwid | ForEach-Object { Write-Host "  $_" }
    Write-Host "Device description : $($Package.Device)"
    Write-Host "Hardware ID        : Root\$($Package.Hwid)"
    Write-Host "Playback endpoint  : Speakers ($($Package.Render))"
    Write-Host "Recording endpoint : Microphone ($($Package.Capture))"
}

function Uninstall-OnePackage {
    param([pscustomobject]$Package, [string]$ToolPath)

    Write-Host ''
    Write-Host "=== Removing $($Package.Title) ===" -ForegroundColor Cyan

    & $ToolPath remove $Package.Hwid | ForEach-Object { Write-Host "  $_" }
    $removeCode = $LASTEXITCODE
    if ($removeCode -ne 0 -and $removeCode -ne 2) {
        throw "Could not remove device node for $($Package.Title) (exit $removeCode)."
    }

    $published = @(Get-PublishedDriverNames -OriginalInfName $Package.Inf)
    if ($published.Count -eq 0) {
        Write-Host "Driver package '$($Package.Inf)' is not in the DriverStore."
        return
    }

    foreach ($oemInf in $published) {
        Write-Host "Deleting DriverStore package $oemInf..."
        $result = Invoke-PnpUtil @('/delete-driver', $oemInf, '/uninstall', '/force')
        if ($result.Output.Trim()) { Write-Host $result.Output.Trim() }
        if ($result.Code -ne 0 -and $result.Code -ne 3010) {
            Write-Warning "pnputil could not delete $oemInf (exit $($result.Code)). Restart Windows and run this uninstall again."
        }
    }
}

# ---------- main ----------

if (-not (Test-Administrator)) {
    Write-Host 'Administrator rights are required. Opening an elevated window...'
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Name', $Name)
    if ($PSBoundParameters.ContainsKey('Arch')) { $argList += @('-Arch', $Arch) }
    if ($Uninstall) { $argList += '-Uninstall' }
    if ($RemoveTrust) { $argList += '-RemoveTrust' }
    if ($NoPause) { $argList += '-NoPause' }
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs | Out-Null
        exit 0
    }
    catch {
        Write-Host "Could not start an elevated PowerShell window: $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot $Arch))) {
    Write-Host "No $Arch driver packages found under $PSScriptRoot." -ForegroundColor Red
    Complete-Script 1
}

$script:ExitCode = 0
try {
    if ($RemoveTrust -and -not $Uninstall) {
        throw '-RemoveTrust can only be used together with -Uninstall.'
    }

    $toolPath = Join-Path $PSScriptRoot 'OpenVACDeviceTool.exe'
    if (-not (Test-Path -LiteralPath $toolPath)) { throw "Missing helper: $toolPath" }

    $cert = Get-SigningCertificate
    $targets = @(Get-TargetPackages)

    if (-not $Uninstall) {
        Write-Host 'OpenVAC Alpha/Beta/Charlie/Delta installer'
        Write-Host "Architecture: $Arch"
        Write-Host "Certificate : $($cert.Subject)"
        Write-Host "Thumbprint  : $($cert.Thumbprint)"
        Write-Host ''
        Write-Host 'Trusting the local test signing certificate (Root + TrustedPublisher)...'
        Add-CertificateTrust -Cert $cert

        foreach ($pkg in $targets) {
            Install-OnePackage -Package $pkg -ToolPath $toolPath
        }

        Write-Host ''
        Write-Host 'Installation finished.' -ForegroundColor Green
        Write-Host 'RESTART WINDOWS before using the new audio endpoints.' -ForegroundColor Yellow
        Write-Host 'After restart look for these devices in Sound settings / mmsys.cpl:'
        foreach ($pkg in $targets) {
            Write-Host "  $($pkg.Device):"
            Write-Host "    Playback  : Speakers ($($pkg.Render))"
            Write-Host "    Recording : Microphone ($($pkg.Capture))"
        }
        Complete-Script 0
    }
    else {
        Write-Host 'OpenVAC Alpha/Beta/Charlie/Delta uninstaller'
        foreach ($pkg in $targets) {
            Uninstall-OnePackage -Package $pkg -ToolPath $toolPath
        }
        if ($RemoveTrust) {
            Write-Host ''
            Remove-CertificateTrust -Cert $cert
        }
        Write-Host ''
        Write-Host 'Uninstallation finished.' -ForegroundColor Green
        Write-Host 'RESTART WINDOWS to finish removing the audio devices.' -ForegroundColor Yellow
        if (-not $RemoveTrust) {
            Write-Host 'The local test signing certificate remains trusted. To remove it too, run with -Uninstall -RemoveTrust.'
        }
        Complete-Script 0
    }
}
catch {
    Write-Host ''
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'If Windows rejected the driver, check C:\Windows\INF\setupapi.dev.log (look for the last OpenVAC entries).'
    Complete-Script 1
}
