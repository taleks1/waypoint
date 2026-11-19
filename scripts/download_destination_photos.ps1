# Popular destination artwork is now bundled in Git.
# Retain this script as a local asset check for older setup instructions.
$ErrorActionPreference = 'Stop'
$assetDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets/images'
$names = @('destination_v3_santorini.jpg', 'destination_v3_barcelona.jpg', 'destination_v3_new_york.jpg', 'destination_v3_paris.jpg', 'destination_v3_rome.jpg', 'destination_v3_tokyo.jpg', 'destination_v3_london.jpg', 'destination_v3_amsterdam.jpg', 'destination_v3_dubai.jpg')
foreach ($name in $names) {
  if (-not (Test-Path -LiteralPath (Join-Path $assetDir $name))) {
    throw "Missing $name. Run git pull on the Waypoint branch."
  }
}
Write-Host 'All nine bundled destination images are available. No download is needed.'
