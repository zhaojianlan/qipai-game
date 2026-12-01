$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$tmp  = $PSScriptRoot
$dest = Join-Path (Split-Path $tmp -Parent) 'assets\chars\drafts'
$rev  = Join-Path $tmp 'review'
New-Item -ItemType Directory -Force -Path $rev | Out-Null

$files = @(
  'char_A_male_01','char_A_female_01',
  'char_B_male_01','char_B_female_01',
  'char_C_male_01','char_C_female_01'
)

# seat-card look: 80px circle on the game's dark jade table
$jade  = [System.Drawing.Color]::FromArgb(26, 58, 42)
$gold  = [System.Drawing.Color]::FromArgb(198, 160, 74)

foreach ($f in $files) {
  foreach ($suffix in @('', '_cutout')) {
    $src = Join-Path $dest ($f + $suffix + '.png')
    if (-not (Test-Path -LiteralPath $src)) { continue }
    $img = [System.Drawing.Image]::FromFile($src)

    # 1) 80x80 circular avatar on jade background
    $bmp = New-Object System.Drawing.Bitmap 80, 80
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.Clear($jade)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse(0, 0, 80, 80)
    $g.SetClip($path)
    # cover-fit the character into the circle
    $scale = [Math]::Max(80.0 / $img.Width, 80.0 / $img.Height)
    $dw = [int]($img.Width * $scale); $dh = [int]($img.Height * $scale)
    $dx = [int]((80 - $dw) / 2); $dy = [int]((80 - $dh) / 2)
    $g.DrawImage($img, $dx, $dy, $dw, $dh)
    $g.ResetClip()
    # gold ring, mimicking the seat-card frame
    $pen = New-Object System.Drawing.Pen $gold, 3
    $g.DrawEllipse($pen, 1.5, 1.5, 77, 77)
    $g.Dispose()
    $out = Join-Path $rev ($f + $suffix + '_80.png')
    $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $img.Dispose()
    Write-Output "SAVED $out"
  }
}
