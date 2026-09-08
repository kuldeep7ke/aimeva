# Installs the AIMeva CEP extension for Premiere Pro 2023+.
# Stops Premiere, copies the extension into the system CEP extensions
# directory (and the per-user copy as a fallback), and enables dev mode so the
# extension shows under Window > Extensions.
#
# Two source modes (verified by tests\host.test.mjs-adjacent installer checks):
#   .\install-zxp.ps1                 # from the ..\extension source folder
#   .\install-zxp.ps1 -Zxp .\aimeva.zxp  # extract from a built/signed .zxp
param([string]$Zxp = "")
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src  = Join-Path $root "..\extension"
$systemTarget = "C:\Program Files\Common Files\Adobe\CEP\extensions\com.aimeva.cep"
$userTarget   = Join-Path $env:APPDATA "Adobe\CEP\extensions\com.aimeva.cep"

Write-Host "AIMeva installer"
Write-Host "---------------"

# 1. Stop Premiere so installed files aren't locked
Get-Process -Name "Adobe Premiere Pro","PrPro","CEPHtmlEngine*" -ErrorAction SilentlyContinue |
  Stop-Process -Force -ErrorAction SilentlyContinue
Write-Host "Premiere processes stopped (if any)."

# 2. Copy into system folder (auto-elevate if needed)
function Install-Copy {
  param($target)
  New-Item -ItemType Directory -Path $target -Force | Out-Null
  if ($Zxp -ne "") {
    if (-not (Test-Path $Zxp)) { throw "ZXP not found: $Zxp" }
    Remove-Item "$target\*" -Recurse -Force -ErrorAction SilentlyContinue
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zxpPath = (Resolve-Path $Zxp).Path
    # NOTE: the 3-arg ExtractToDirectory overload takes an Encoding, NOT an
    # overwrite flag (.NET FX has no overwrite overload). Target is wiped above,
    # so the 2-arg form is exact.
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zxpPath, $target)
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zxpPath)
    $want = ($zip.Entries | Where-Object { $_.FullName -notmatch '/$' } | Measure-Object).Count
    $zip.Dispose()
    $got = (Get-ChildItem $target -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count
    if ($got -lt $want) { throw "incomplete extract ($got/$want files)" }
    Write-Host "Extracted to: $target (from $Zxp, $got files)"
  } else {
    Copy-Item "$src\*" $target -Recurse -Force
    $want = (Get-ChildItem $src -Recurse -File | Measure-Object).Count
    $got = (Get-ChildItem $target -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count
    if ($got -lt $want) { throw "incomplete copy ($got/$want files)" }
    Write-Host "Installed to: $target ($got files)"
  }
}

$copied = $false
try {
  Install-Copy $systemTarget
  $copied = $true
} catch {
  Write-Host " System install blocked ($($_.Exception.Message)). Try per-user instead:"
  try {
    Install-Copy $userTarget
    $copied = $true
  } catch {
    Write-Host " Per-user install also failed: $($_.Exception.Message)"
  }
}

if (-not $copied) { Write-Host "Install failed - nothing was copied."; exit 1 }

# 3. Enable CEP debug mode (CSXS.11 = Premiere 2023+)
New-Item -Path "HKCU:\Software\Adobe\CSXS.11" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Adobe\CSXS.11" -Name "PlayerDebugMode" -Value "1" -Force
Set-ItemProperty -Path "HKCU:\Software\Adobe\CSXS.11" -Name "LogLevel" -Value "6" -Force
# Also set for 2024/2025 as a fallback
"9","10","12","13","14" | ForEach-Object {
  $k = "HKCU:\Software\Adobe\CSXS.$_"
  New-Item -Path $k -Force | Out-Null
  Set-ItemProperty -Path $k -Name "PlayerDebugMode" -Value "1" -Force
}
Write-Host "CEP debug mode enabled (CSXS.9-14)."

# 4. Verify
$installed = (Test-Path "$systemTarget\CSXS\manifest.xml") -or (Test-Path "$userTarget\CSXS\manifest.xml")
if (-not $installed) { Write-Host "Verification failed - manifest not found."; exit 1 }
Write-Host "Verified manifest present."
Write-Host ""
Write-Host "Done! Restart Premiere Pro, then: Window > Extensions > AIMeva"
Write-Host "To also start the AI worker, run: .\installer\start-worker.bat"