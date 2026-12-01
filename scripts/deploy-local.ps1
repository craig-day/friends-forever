<#
Copies the addon into WoW as a separate "FriendsListForever_Local" addon for testing,
so it never touches an official install from CurseForge.

The copy gets its own name everywhere it could clash with the official addon:
its folder and files, saved settings (FriendsListForever_LocalDB), window names,
settings IDs, and slash commands (/flfl, /friendslistforeverlocal). Its title in
game is "Friends List Forever (Local)". The CurseForge project ID is removed so the
CurseForge app doesn't treat it as the official addon.

Both copies can be enabled at once, but you'll see two panels; disable the
official one in the AddOns list while testing.

Usage:
  .\scripts\deploy-local.ps1
  .\scripts\deploy-local.ps1 -AddOnsPath "E:\Battle.net\World of Warcraft\_retail_\Interface\AddOns"
#>
param(
    [string]$AddOnsPath = "E:\Battle.net\World of Warcraft\_forever_\Interface\AddOns"
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$name = "FriendsListForever_Local"
$dest = Join-Path $AddOnsPath $name

if (-not (Test-Path $AddOnsPath)) { throw "AddOns folder not found: $AddOnsPath" }

function Convert-ToLocal([string]$text) {
    $text = $text -creplace 'FriendsListForever', 'FriendsListForever_Local'
    $text = $text -creplace 'FRIENDSLISTFOREVER', 'FRIENDSLISTFOREVER_LOCAL'
    $text = $text -creplace '/friendslistforever', '/friendslistforeverlocal'
    $text = $text -creplace '/flf\b', '/flfl'
    $text = $text -creplace 'Friends List Forever', 'Friends List Forever (Local)'
    return $text
}

$toc = Convert-ToLocal ([IO.File]::ReadAllText((Join-Path $repo "FriendsListForever.toc")))
$toc = $toc -replace '(?m)^## X-Curse-Project-ID:.*\r?\n', ''
$toc = $toc -replace '@project-version@', ('local-' + (Get-Date -Format 'yyyyMMdd-HHmm'))

$lua = Convert-ToLocal ([IO.File]::ReadAllText((Join-Path $repo "FriendsListForever.lua")))

New-Item -ItemType Directory -Force $dest | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $dest "$name.toc"), $toc, $utf8)
[IO.File]::WriteAllText((Join-Path $dest "$name.lua"), $lua, $utf8)
Copy-Item -Recurse -Force (Join-Path $repo "Textures") $dest

Write-Host "Installed $name to $dest"
Write-Host "In game: /reload, then /flfl. Disable the official Friends List Forever while testing."
