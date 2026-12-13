#requires -Version 5.1
<#
.SYNOPSIS
Installs the published Dea Windows x64 build.
.PARAMETER DeveloperTools
Also sets up Node.js LTS with npm and Git for Windows when needed.
.PARAMETER ToolsOnly
Sets up developer tools for an existing Dea installation.
.PARAMETER Version
Uses a specific published Dea version, such as 1.0.0.
.PARAMETER DryRun
Shows the selected installer and any developer tools that would be installed.
#>
[CmdletBinding()]
param(
    [string]$Version,
    [switch]$DeveloperTools,
    [switch]$ToolsOnly,
    [switch]$DryRun
)

# Invoke-Expression applies parameter attributes even when Version was omitted.
# Validate explicit versions here so the one-line installer can use latest.
if (($Version -or $PSBoundParameters.ContainsKey('Version')) -and $Version -cnotmatch '^v?[0-9]+\.[0-9]+\.[0-9]+$') {
    throw 'Expected a version such as 1.0.0 or v1.0.0.'
}

$ErrorActionPreference = 'Stop'
$releaseRepo = 'neonn0d/dea-releases'

function Get-DeaReleaseAsset {
    $endpoint = 'latest'
    if ($Version) {
        $endpoint = 'tags/v' + ($Version -replace '^v', '')
    }
    $headers = @{ Accept = 'application/vnd.github+json'; 'User-Agent' = 'Dea installer' }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$releaseRepo/releases/$endpoint" -Headers $headers -UseBasicParsing -TimeoutSec 30

    $tag = $release.tag_name
    if ($release.draft -or $release.prerelease -or $tag -cnotmatch '^v([0-9]+\.[0-9]+\.[0-9]+)$') {
        throw 'GitHub did not return a stable Dea release.'
    }
    if ($Version -and $endpoint -cne "tags/$tag") {
        throw "GitHub returned a different Dea version ($tag)."
    }
    $name = "Dea-$($tag.Substring(1))-windows-x64.exe"
    $asset = $release.assets | Where-Object { $_.name -ceq $name } | Select-Object -First 1
    if (-not $asset) {
        throw "The Dea $tag release has no Windows x64 installer. See https://github.com/$releaseRepo/releases"
    }
    $expectedUrl = "https://github.com/$releaseRepo/releases/download/$tag/$name"
    if ($asset.browser_download_url -cne $expectedUrl -or $asset.size -le 0 -or $asset.digest -notmatch '^sha256:[a-f0-9]{64}$') {
        throw "The release has invalid download information for $name."
    }
    return $asset
}

function Install-DeaRelease {
    $asset = Get-DeaReleaseAsset
    if ($DryRun) {
        Write-Host "Would download, verify and run $($asset.name)."
        return
    }

    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('dea-install-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tempDir | Out-Null
    try {
        $installer = Join-Path $tempDir $asset.name
        Write-Host "Downloading $($asset.name)..."
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $installer -UseBasicParsing -TimeoutSec 600
        $sha256 = (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash
        if ((Get-Item -LiteralPath $installer).Length -ne $asset.size -or "sha256:$sha256" -ine $asset.digest) {
            throw "Download verification failed for $($asset.name)."
        }
        Write-Host 'Verified download. Starting Dea Setup...'
        $setup = Start-Process -FilePath $installer -PassThru -Wait
        if ($setup.ExitCode -ne 0) {
            throw "Dea Setup exited with code $($setup.ExitCode)."
        }
    } finally {
        Remove-Item -LiteralPath $tempDir -Recurse -ErrorAction SilentlyContinue
    }
}

function Test-NodeAndNpm {
    if (-not (Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue) -or
        -not (Get-Command npm.cmd -CommandType Application -ErrorAction SilentlyContinue)) {
        return $false
    }
    $nodeVersion = [string](& node.exe --version 2>$null)
    if ($LASTEXITCODE -ne 0 -or $nodeVersion -notmatch '^v([0-9]+\.[0-9]+\.[0-9]+)$') {
        return $false
    }
    if ([version]$Matches[1] -lt [version]'22.19.0') {
        return $false
    }
    & npm.cmd --version | Out-Null
    return $LASTEXITCODE -eq 0
}

function Test-Git {
    if (-not (Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue)) {
        return $false
    }
    & git.exe --version | Out-Null
    return $LASTEXITCODE -eq 0
}

function Install-DeveloperTools {
    $packages = @()
    if (-not (Test-NodeAndNpm)) { $packages += 'OpenJS.NodeJS.LTS' }
    if (-not (Test-Git)) { $packages += 'Git.Git' }
    if (-not $packages.Count) {
        Write-Host 'Node.js, npm and Git are already available.'
        return
    }
    if ($DryRun) {
        Write-Host "Would install with WinGet: $($packages -join ', ')."
        return
    }
    if (-not (Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue)) {
        throw 'WinGet is unavailable. Install or update Microsoft App Installer, then rerun this script with -ToolsOnly.'
    }

    foreach ($package in $packages) {
        Write-Host "Installing $package with WinGet..."
        & winget.exe install --id $package --exact --source winget
        if ($LASTEXITCODE -ne 0) {
            throw "WinGet could not install $package (exit code $LASTEXITCODE)."
        }
    }

    # WinGet can add PATH entries that the running PowerShell has not picked up.
    $paths = @($env:Path, [Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'))
    $env:Path = (($paths -split ';') | Where-Object { $_ } | Select-Object -Unique) -join ';'
    if (-not (Test-NodeAndNpm) -or -not (Test-Git)) {
        Write-Warning 'Open a new PowerShell and check node --version, npm.cmd --version and git --version. An older Node.js earlier on PATH can take precedence.'
        return
    }
    Write-Host 'Node.js, npm and Git are ready. Open a new terminal to use them.'
}

if ($env:OS -ne 'Windows_NT') {
    throw 'Run install.ps1 in Windows PowerShell. Use install.sh on macOS or Linux.'
}
if (-not $ToolsOnly) {
    $nativeArch = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $nativeArch = $env:PROCESSOR_ARCHITEW6432 }
    if ($nativeArch -ne 'AMD64') {
        throw "The Windows Dea installer is available for x64 PCs. Detected: $nativeArch."
    }
    Install-DeaRelease
}
if ($DeveloperTools -or $ToolsOnly) {
    Install-DeveloperTools
}
