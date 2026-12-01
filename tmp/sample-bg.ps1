$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$dest = Join-Path (Split-Path $PSScriptRoot -Parent) 'assets\chars\drafts'
$files = @(
  'char_A_male_01','char_A_female_01',
  'char_B_male_01','char_B_female_01',
  'char_C_male_01','char_C_female_01'
)
foreach ($f in $files) {
  $p = Join-Path $dest ($f + '.png')
  $b = New-Object System.Drawing.Bitmap $p
  $tl = $b.GetPixel(4,4); $tr = $b.GetPixel($b.Width-5,4)
  $bl = $b.GetPixel(4,$b.Height-5); $br = $b.GetPixel($b.Width-5,$b.Height-5)
  $mid = $b.GetPixel([int]($b.Width/2), 12)
  Write-Output ("{0}  TL=#{1:X2}{2:X2}{3:X2}  TR=#{4:X2}{5:X2}{6:X2}  BL=#{7:X2}{8:X2}{9:X2}  BR=#{10:X2}{11:X2}{12:X2}  TOPMID=#{13:X2}{14:X2}{15:X2}" -f `
    $f,$tl.R,$tl.G,$tl.B,$tr.R,$tr.G,$tr.B,$bl.R,$bl.G,$bl.B,$br.R,$br.G,$br.B,$mid.R,$mid.G,$mid.B)
  $b.Dispose()
}
