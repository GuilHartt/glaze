$ErrorActionPreference = "Stop"
$odinRoot = (odin root).Trim()
Copy-Item (Join-Path $odinRoot "core\sys\wasm\js\odin.js") -Destination (Join-Path $PSScriptRoot "odin.js") -Force
odin build $PSScriptRoot -target:js_wasm32 -o:speed -out:(Join-Path $PSScriptRoot "glaze.wasm")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Built examples/web/glaze.wasm ($([math]::Round((Get-Item (Join-Path $PSScriptRoot 'glaze.wasm')).Length / 1KB, 1)) KB)"
