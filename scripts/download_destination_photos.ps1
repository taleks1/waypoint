# Run once from any directory. Existing files are preserved.
$ErrorActionPreference = 'Stop'
$assetDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets/images'
New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
$photos = @(
  @{ Name = 'santorini.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/8/86/Oia_Santorini_Blue_Domes.jpg/960px-Oia_Santorini_Blue_Domes.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Oia_Santorini_Blue_Domes.jpg' },
  @{ Name = 'barcelona.jpg'; Url = 'https://commons.wikimedia.org/wiki/Special:FilePath/Facade_of_the_Sagrada_Familia%2C_Barcelona%2C_Spain.jpg?width=960'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Facade_of_the_Sagrada_Familia%2C_Barcelona%2C_Spain.jpg' },
  @{ Name = 'new_york.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/f/f8/New_York_City%2C_Skyline.jpg/1024px-New_York_City%2C_Skyline.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/New_York_City%2C_Skyline.jpg' },
  @{ Name = 'paris.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/5/53/Eiffel_tower_from_trocadero.jpg/960px-Eiffel_tower_from_trocadero.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Eiffel_tower_from_trocadero.jpg' },
  @{ Name = 'rome.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b8/Colosseum%2C_Rome.jpg/960px-Colosseum%2C_Rome.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Colosseum%2C_Rome.jpg' },
  @{ Name = 'tokyo.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/2/23/Tokyo_Tower_10.jpg/960px-Tokyo_Tower_10.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Tokyo_Tower_10.jpg' },
  @{ Name = 'london.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/e/ec/Big_ben_london.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Big_ben_london.jpg' },
  @{ Name = 'amsterdam.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/e/e9/Amsterdam_houses_2017.jpg/1024px-Amsterdam_houses_2017.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Amsterdam_houses_2017.jpg' },
  @{ Name = 'dubai.jpg'; Url = 'https://upload.wikimedia.org/wikipedia/commons/thumb/1/14/Dubai_from_Burj_Khalifa.jpg/1024px-Dubai_from_Burj_Khalifa.jpg'; Original = 'https://commons.wikimedia.org/wiki/Special:FilePath/Dubai_from_Burj_Khalifa.jpg' }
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
