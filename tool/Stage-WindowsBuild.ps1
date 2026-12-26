[CmdletBinding()]
param([string]$Destination = (Join-Path $env:SystemDrive 'src\family-atlas-build'), [switch]$Offline)
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$stage = [IO.Path]::GetFullPath($Destination)
if ($stage -eq $source -or $stage.StartsWith($source + '\', [StringComparison]::OrdinalIgnoreCase) -or $stage -match '[^\x00-\x7F]') {throw 'Use a separate ASCII staging path outside the source tree.'}
New-Item $stage -ItemType Directory -Force | Out-Null
foreach ($dir in 'android','windows','macos','assets','bin','lib','test','tool') {
    robocopy (Join-Path $source $dir) (Join-Path $stage $dir) /E /XD build .gradle .kotlin ephemeral Pods /XF local.properties GeneratedPluginRegistrant.java /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) {throw "Copy failed for $dir"}
}
foreach ($file in 'pubspec.yaml','pubspec.lock','analysis_options.yaml','.metadata','NOTICE') {
    Copy-Item -LiteralPath (Join-Path $source $file) -Destination $stage
}
Push-Location $stage
try {
    $pubOptions = if ($Offline) { @('--offline') } else { @() }
    flutter pub get @pubOptions
    if ($LASTEXITCODE -ne 0) {
        # Directory junctions also work on Windows installations without Developer Mode.
        $metadata = Get-Content .flutter-plugins-dependencies -Raw | ConvertFrom-Json
        $links = New-Item 'windows/flutter/ephemeral/.plugin_symlinks' -ItemType Directory -Force
        foreach ($plugin in $metadata.plugins.windows) {
            $link = Join-Path $links.FullName $plugin.name
            if (!(Test-Path -LiteralPath $link)) {New-Item -ItemType Junction -Path $link -Target $plugin.path | Out-Null}
        }
        flutter pub get @pubOptions
        if ($LASTEXITCODE -ne 0) {throw 'flutter pub get failed'}
    }
} finally {Pop-Location}
Write-Output $stage

