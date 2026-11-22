<#
  Builds a version, refreshes the installable plugin in this repository, commits, tags and creates the GitHub release with the packages.
      .\Publish-Update.ps1 -Version 1.2.0 -Flavor PROD [-Notes "text"] [-PreRelease] [-NoRelease]
  Needs gh (GitHub CLI) signed in. Builds go to dist\ (ignored by git).
#>
param([Parameter(Mandatory)][string]$Version, [ValidateSet('DEV', 'PROD')][string]$Flavor = 'PROD', [string]$Notes = '', [switch]$PreRelease, [switch]$NoRelease)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot; $dist = Join-Path $here 'dist'
$gh = $(if (Get-Command gh -ErrorAction SilentlyContinue) { 'gh' } else { 'C:\Program Files\GitHub CLI\gh.exe' })
if ((git -C $here status --porcelain 2>&1 | Out-String).Trim() -ne '') { Write-Host 'Note: the working tree has uncommitted changes; they go into this release commit.' }
& (Join-Path $here 'Build-Mcpb.ps1') -Version $Version -Flavor $Flavor
& (Join-Path $here 'Build-Plugin.ps1') -Version $Version
& (Join-Path $here 'Build-Plugin-OneFile.ps1') -Version $Version -Flavor $Flavor
$all = Join-Path $dist "Legal-Massadit-All-$Version.zip"
if (-not (Test-Path $all)) { throw "missing $all" }
# the installable plugin that the marketplace serves
$dest = Join-Path $here 'plugins\legal-massadit-all'
if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory($all, $dest)
$mpath = Join-Path $here '.claude-plugin\marketplace.json'
$mj = Get-Content $mpath -Raw -Encoding UTF8 | ConvertFrom-Json
$mj.plugins[0].version = $Version
[IO.File]::WriteAllText($mpath, ($mj | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
git -C $here add -A
git -C $here commit -m "Release $Version ($Flavor)"
git -C $here tag "v$Version"
git -C $here push origin HEAD --tags
if (-not $NoRelease) {
  $assets = @("Legal-Connector-$Version.mcpb", "Legal-Massadit-$Version.zip", "Legal-Massadit-All-$Version.zip", "Legal-Massadit-marketplace-$Version.zip") | ForEach-Object { Join-Path $dist $_ } | Where-Object { Test-Path $_ }
  $a = @('release', 'create', "v$Version", '--title', "Legal-Massadit $Version ($Flavor)", '--notes', $(if ($Notes) { $Notes } else { "Version $Version, flavor $Flavor." })) + $assets
  if ($PreRelease -or $Flavor -eq 'DEV') { $a += '--prerelease' }
  & $gh @a
}