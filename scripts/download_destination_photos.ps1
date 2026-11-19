# Run once from any directory. Existing files are preserved.
$ErrorActionPreference = 'Stop'
$assetDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets/images'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
$photos = @(
  @{ Name = 'destination_v2_santorini.jpg'; Url = 'https://unsplash.com/photos/E2XzMe-XmiE/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/E2XzMe-XmiE/download?force=true' },
  @{ Name = 'destination_v2_barcelona.jpg'; Url = 'https://images.pexels.com/photos/10467478/pexels-photo-10467478.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/10467478/pexels-photo-10467478.jpeg' },
  @{ Name = 'destination_v2_new_york.jpg'; Url = 'https://unsplash.com/photos/Zmod14qJWws/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/Zmod14qJWws/download?force=true' },
  @{ Name = 'destination_v2_paris.jpg'; Url = 'https://unsplash.com/photos/6XZd6BCEQpE/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/6XZd6BCEQpE/download?force=true' },
  @{ Name = 'destination_v2_rome.jpg'; Url = 'https://unsplash.com/photos/VhGjLwi5l1k/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/VhGjLwi5l1k/download?force=true' },
  @{ Name = 'destination_v2_tokyo.jpg'; Url = 'https://unsplash.com/photos/g_fAndUiSMg/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/g_fAndUiSMg/download?force=true' },
  @{ Name = 'destination_v2_london.jpg'; Url = 'https://unsplash.com/photos/bwaHnl_AnN4/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/bwaHnl_AnN4/download?force=true' },
  @{ Name = 'destination_v2_amsterdam.jpg'; Url = 'https://unsplash.com/photos/N9gOzfplhO8/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/N9gOzfplhO8/download?force=true' },
  @{ Name = 'destination_v2_dubai.jpg'; Url = 'https://unsplash.com/photos/kBhgMwDKyzc/download?force=true&w=1000'; Original = 'https://unsplash.com/photos/kBhgMwDKyzc/download?force=true' }
)
$agent = 'WaypointDesktopAssetSetup/1.0 (https://github.com/taleks1/waypoint)'
$failed = @()
foreach ($photo in $photos) {
  $destination = Join-Path $assetDir $photo.Name
  if (Test-Path -LiteralPath $destination) {
    Write-Host "Existing: $($photo.Name)"
    continue
  }
  $temp = "$destination.part"
  $success = $false
  foreach ($url in @($photo.Url, $photo.Original)) {
    try {
      Invoke-WebRequest -Uri $url -UserAgent $agent -UseBasicParsing -TimeoutSec 90 -OutFile $temp
      $bytes = [System.IO.File]::ReadAllBytes($temp)
      if ($bytes.Length -lt 4 -or $bytes[0] -ne 255 -or $bytes[1] -ne 216) {
        throw 'The response is not a JPEG image.'
      }
      Move-Item -LiteralPath $temp -Destination $destination
      Write-Host "Downloaded: $($photo.Name)"
      $success = $true
      break
    } catch {
      Write-Warning "$($photo.Name): $($_.Exception.Message)"
      Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue
      Start-Sleep -Seconds 2
    }
  }
  if (-not $success) { $failed += $photo.Name }
}
if ($failed.Count -gt 0) { throw "Download incomplete: $($failed -join ', '). Run the script again to retry missing files." }
Write-Host 'All nine fixed destination photos are in assets/images/.'
