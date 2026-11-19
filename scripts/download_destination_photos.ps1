# Popular destination artwork is now bundled in Git.
# Retain this script as a local asset check for older setup instructions.
$ErrorActionPreference = 'Stop'
$assetDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets/images'
$names = @('1.jpg', '2.jpg', '3.jpg', '4.jpg', '5.jpg', '66.jpg', '8.jpg', '7.jpg', '9.jpg')
foreach ($name in $names) {
  if (-not (Test-Path -LiteralPath (Join-Path $assetDir $name))) {
    throw "Missing $name. Run git pull on the Waypoint branch."
  }
}
Write-Host 'All nine bundled destination images are available. No download is needed.'
