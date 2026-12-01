$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$rev = Join-Path $PSScriptRoot 'review'
$order = @(
  'char_A_male_01','char_A_female_01',
  'char_B_male_01','char_B_female_01',
  'char_C_male_01','char_C_female_01'
)
$cell = 200
$cols = 3; $rows = 2
$sheet = New-Object System.Drawing.Bitmap ($cols*$cell), ($rows*$cell)
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
$g.Clear([System.Drawing.Color]::FromArgb(26,58,42))
$font = New-Object System.Drawing.Font('Consolas', 13, [System.Drawing.FontStyle]::Bold)
$brush = [System.Drawing.Brushes]::Gold
for ($i=0; $i -lt $order.Count; $i++) {
  $p = Join-Path $rev ($order[$i] + '_cutout_80.png')
  if (-not (Test-Path -LiteralPath $p)) { continue }
  $img = [System.Drawing.Image]::FromFile($p)
  $c = $i % $cols; $r = [Math]::Floor($i / $cols)
  $x = $c*$cell; $y = $r*$cell
  $g.DrawImage($img, $x+10, $y+10, $cell-20, $cell-20)
  $g.DrawString($order[$i], $font, $brush, ($x+10), ($y+$cell-26))
  $img.Dispose()
}
$g.Dispose()
$out = Join-Path $rev 'sheet_80px_avatars.png'
$sheet.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$sheet.Dispose()
Write-Output "SAVED $out"
