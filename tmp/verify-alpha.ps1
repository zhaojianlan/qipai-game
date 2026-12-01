$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$dest = Join-Path (Split-Path $PSScriptRoot -Parent) 'assets\chars\drafts'
$files = @(
  'char_A_male_01','char_A_female_01',
  'char_B_male_01','char_B_female_01',
  'char_C_male_01','char_C_female_01'
)
foreach ($f in $files) {
  $srcPath = Join-Path $dest ($f + '.png')
  $cutPath = Join-Path $dest ($f + '_cutout.png')
  $s = [System.Drawing.Image]::FromFile($srcPath)
  $c = [System.Drawing.Image]::FromFile($cutPath)
  $bmp = New-Object System.Drawing.Bitmap $c
  $hasAlpha = ([System.Drawing.Image]::IsAlphaPixelFormat($c.PixelFormat))
  $corners = @(
    $bmp.GetPixel(2,2).A,
    $bmp.GetPixel($bmp.Width-3,2).A,
    $bmp.GetPixel(2,$bmp.Height-3).A,
    $bmp.GetPixel($bmp.Width-3,$bmp.Height-3).A
  )
  # count fully transparent vs opaque pixels
  $opaque = 0; $clear = 0
  for ($y=0; $y -lt $bmp.Height; $y+=8) {
    for ($x=0; $x -lt $bmp.Width; $x+=8) {
      $a = $bmp.GetPixel($x,$y).A
      if ($a -eq 0) { $clear++ } elseif ($a -eq 255) { $opaque++ }
    }
  }
  Write-Output ("{0} src={1}x{2} cutout={3}x{4} alphaFmt={5} cornerA=[{6}] sampled opaque={7} clear={8}" -f `
    $f, $s.Width, $s.Height, $c.Width, $c.Height, $hasAlpha, ($corners -join ','), $opaque, $clear)
  $bmp.Dispose(); $s.Dispose(); $c.Dispose()
}
