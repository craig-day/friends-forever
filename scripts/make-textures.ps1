<#
Builds the addon's icon textures in Textures\ from the images in assets\.

  assets\forever.png        -> Textures\Forever.tga
  assets\icons\pvp.svg      -> Textures\PvP.tga
  assets\icons\rp.svg       -> Textures\RP.tga
  assets\icons\rppvp.svg    -> Textures\RPPvP.tga

Each texture is 64x64, 32-bit with alpha, uncompressed TGA, which loads on every
WoW version. Images that aren't square are centred on a transparent square.
The SVGs are drawn with Microsoft Edge in headless mode.

Usage:
  .\scripts\make-textures.ps1
#>
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$repo = Split-Path -Parent $PSScriptRoot
$out = Join-Path $repo "Textures"
$size = 64
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("flf-textures-" + [guid]::NewGuid())
New-Item -ItemType Directory -Force $out, $tmp | Out-Null

function Convert-SvgToPng([string]$svg, [string]$png) {
    if (-not (Test-Path $edge)) { throw "Microsoft Edge not found at $edge" }
    $uri = ([Uri](Resolve-Path $svg).Path).AbsoluteUri
    $html = Join-Path $tmp "render.html"
    Set-Content $html "<!doctype html><html><body style='margin:0;background:transparent'><img src='$uri' width='$size' height='$size' style='display:block'></body></html>" -Encoding utf8
    # Edge reports progress on stderr, which mustn't count as an error.
    $ErrorActionPreference = "Continue"
    & $edge --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 `
        --default-background-color=00000000 --window-size="$size,$size" `
        --screenshot="$png" ([Uri]$html).AbsoluteUri 2>$null | Out-Null
    if (-not (Test-Path $png)) { throw "Edge didn't render $svg" }
}

function Write-Tga([string]$src, [string]$dest) {
    $img = [System.Drawing.Image]::FromFile($src)
    try {
        $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $scale = [Math]::Min($size / $img.Width, $size / $img.Height)
        $w = $img.Width * $scale; $h = $img.Height * $scale
        $g.DrawImage($img, [single](($size - $w) / 2), [single](($size - $h) / 2), [single]$w, [single]$h)
        $g.Dispose()
    } finally { $img.Dispose() }

    # Pixels in memory are B,G,R,A, which is TGA's own order.
    $rect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
    $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $pixels = New-Object byte[] ($size * $size * 4)
    for ($y = 0; $y -lt $size; $y++) {
        [Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($data.Scan0, $y * $data.Stride), $pixels, $y * $size * 4, $size * 4)
    }
    $bmp.UnlockBits($data); $bmp.Dispose()

    # 18-byte header: uncompressed true colour, 32 bits, 8 alpha bits, rows top to bottom.
    $header = [byte[]](0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        ($size -band 255), ($size -shr 8), ($size -band 255), ($size -shr 8), 32, 0x28)
    $fs = [IO.File]::Create($dest)
    try { $fs.Write($header, 0, 18); $fs.Write($pixels, 0, $pixels.Length) } finally { $fs.Close() }
    Write-Host "Wrote $dest"
}

try {
    Write-Tga (Join-Path $repo "assets\forever.png") (Join-Path $out "Forever.tga")
    foreach ($pair in @(@("pvp", "PvP"), @("rp", "RP"), @("rppvp", "RPPvP"))) {
        $png = Join-Path $tmp "$($pair[0]).png"
        Convert-SvgToPng (Join-Path $repo "assets\icons\$($pair[0]).svg") $png
        Write-Tga $png (Join-Path $out "$($pair[1]).tga")
    }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
