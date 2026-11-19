# Run once from any directory. Existing files are preserved.
$ErrorActionPreference = 'Stop'
$assetDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets/images'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
$photos = @(
  @{ Name = 'destination_v2_santorini.jpg'; Url = 'https://images.pexels.com/photos/18774909/pexels-photo-18774909.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/18774909/pexels-photo-18774909.jpeg' },
  @{ Name = 'destination_v2_barcelona.jpg'; Url = 'https://images.pexels.com/photos/10467478/pexels-photo-10467478.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/10467478/pexels-photo-10467478.jpeg' },
  @{ Name = 'destination_v2_new_york.jpg'; Url = 'https://images.pexels.com/photos/20195759/pexels-photo-20195759.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/20195759/pexels-photo-20195759.jpeg' },
  @{ Name = 'destination_v2_paris.jpg'; Url = 'https://images.pexels.com/photos/31453063/pexels-photo-31453063.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/31453063/pexels-photo-31453063.jpeg' },
  @{ Name = 'destination_v2_rome.jpg'; Url = 'https://images.pexels.com/photos/34768923/pexels-photo-34768923.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/34768923/pexels-photo-34768923.jpeg' },
  @{ Name = 'destination_v2_tokyo.jpg'; Url = 'https://images.pexels.com/photos/6910969/pexels-photo-6910969.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/6910969/pexels-photo-6910969.jpeg' },
  @{ Name = 'destination_v2_london.jpg'; Url = 'https://images.pexels.com/photos/17649453/pexels-photo-17649453.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/17649453/pexels-photo-17649453.jpeg' },
  @{ Name = 'destination_v2_amsterdam.jpg'; Url = 'https://images.pexels.com/photos/6640768/pexels-photo-6640768.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/6640768/pexels-photo-6640768.jpeg' },
  @{ Name = 'destination_v2_dubai.jpg'; Url = 'https://images.pexels.com/photos/33687811/pexels-photo-33687811.jpeg?auto=compress&cs=tinysrgb&w=1000'; Original = 'https://images.pexels.com/photos/33687811/pexels-photo-33687811.jpeg' }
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
