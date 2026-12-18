@echo off
title Waterys Island Quest
rem Downloads the newest Waterys Island Quest from GitHub (only when there is a new version), then starts it.
rem Double-click to play. Nothing is installed; the game lives in %LOCALAPPDATA%\WaterysIslandQuest.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12;" ^
  "$dir=Join-Path $env:LOCALAPPDATA 'WaterysIslandQuest'; New-Item -ItemType Directory -Force $dir | Out-Null;" ^
  "$exe=Join-Path $dir 'WaterysQuest.exe'; $ver=Join-Path $dir 'version.txt';" ^
  "try {" ^
  "  $rel=Invoke-RestMethod 'https://api.github.com/repos/waterys419/waterys-island-quest-godot/releases/latest' -Headers @{ 'User-Agent'='WIQ-launcher' };" ^
  "  $asset=$rel.assets | Where-Object { $_.name -like '*.exe' } | Select-Object -First 1;" ^
  "  $have= if (Test-Path $ver) { (Get-Content $ver -Raw).Trim() } else { '' };" ^
  "  if (-not (Test-Path $exe) -or $have -ne $rel.tag_name) {" ^
  "    Write-Host ('Downloading ' + $rel.name + ' (' + [math]::Round($asset.size/1MB) + ' MB)...');" ^
  "    $tmp=$exe + '.download'; Invoke-WebRequest $asset.browser_download_url -OutFile $tmp -UseBasicParsing;" ^
  "    Move-Item -Force $tmp $exe; Set-Content $ver $rel.tag_name;" ^
  "  } else { Write-Host ('Up to date: ' + $rel.name) }" ^
  "} catch { if (Test-Path $exe) { Write-Host 'Could not check for updates, starting the version you have.' } else { Write-Host ('Download failed: ' + $_.Exception.Message); Read-Host 'Press Enter to close'; exit 1 } }" ^
  "Start-Process -FilePath $exe -WorkingDirectory $dir"
