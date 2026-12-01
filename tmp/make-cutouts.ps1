$ErrorActionPreference = 'Continue'
$tmp  = $PSScriptRoot
$dest = Join-Path (Split-Path $tmp -Parent) 'assets\chars\drafts'
$enc  = New-Object System.Text.UTF8Encoding($false)
Write-Output "DEST=$dest"

$files = @(
  'char_A_male_01',
  'char_A_female_01',
  'char_B_male_01',
  'char_B_female_01',
  'char_C_male_01',
  'char_C_female_01'
)

$results = @()

foreach ($f in $files) {
  $src = Join-Path $dest "$f.png"
  Write-Output "=== $f ==="
  if (-not (Test-Path -LiteralPath $src)) { Write-Output "SRC_MISSING: $src"; continue }

  $upRaw = mcode-tools upload_temp_url $src | Out-String
  if ($LASTEXITCODE -ne 0) { Write-Output "UPLOAD_FAILED: $upRaw"; continue }
  $tempUrl = ($upRaw | ConvertFrom-Json).temp_url
  if (-not $tempUrl) { Write-Output "NO_TEMP_URL: $upRaw"; continue }

  $argsFile = Join-Path $tmp "bg-args-$f.json"
  $json = '{"image_url":"' + $tempUrl + '"}'
  [System.IO.File]::WriteAllText($argsFile, $json, $enc)

  $callRaw = mcode-tools connector call connector__matrix__remove_image_background --args-file $argsFile | Out-String
  Write-Output $callRaw
  if ($LASTEXITCODE -ne 0) { continue }

  $r = $callRaw | ConvertFrom-Json
  if ($r.code -ne 0 -or -not $r.node_id) { Write-Output "BG_FAILED"; continue }

  $dlRaw = mcode-tools get_asset_url $r.node_id | Out-String
  $dl = ($dlRaw | ConvertFrom-Json).download_url
  $out = Join-Path $dest "$f`_cutout.png"
  Invoke-WebRequest -Uri $dl -OutFile $out -UseBasicParsing
  Write-Output ("SAVED {0} bytes  node={1}" -f (Get-Item $out).Length, $r.node_id)
  $results += [pscustomobject]@{ name = $f; cutout_node = $r.node_id; path = $out; bytes = (Get-Item $out).Length }
}

Write-Output "----- SUMMARY -----"
$results | ForEach-Object { Write-Output ("{0}`t{1}" -f $_.name, $_.cutout_node) }
$results | ConvertTo-Json -Depth 4 | ForEach-Object { [System.IO.File]::WriteAllText((Join-Path $tmp 'cutout-nodes.json'), $_, $enc) }
