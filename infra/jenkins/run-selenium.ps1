$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $repoRoot

# Keep local CI data and demo-only credentials separate from the normal stack.
$envFile = Join-Path $repoRoot '.env.jenkins'
if (-not (Test-Path $envFile)) {
  $newDemoSecret = { [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N') }
  @(
    'CARELENS_ENVIRONMENT=local'
    'AUTH_PROVIDER=mock'
    'FRONTEND_PUBLIC_URL=http://host.docker.internal:28182'
    'FRONTEND_HOST_PORT=28182'
    "MONGO_ROOT_USERNAME=carelens_ci"
    "MONGO_ROOT_PASSWORD=$(& $newDemoSecret)"
    "MONGO_REPLICA_KEY=$(& $newDemoSecret)"
    "MONGODB_APP_PASSWORD=$(& $newDemoSecret)"
    "JWT_SIGNING_SECRET=$(& $newDemoSecret)"
    "OIDC_TRANSACTION_KEY=$(& $newDemoSecret)"
    "GRAFANA_PASSWORD=$(& $newDemoSecret)"
  ) | Set-Content -Path $envFile -Encoding ascii
  Write-Host 'Created ignored .env.jenkins with demo-only local secrets.'
}

# Selenium's browser is in a container, where localhost points to that container.
# OAuth popup callbacks must use the same host as the app page opened by the browser.
$envLines = @(Get-Content -Path $envFile)
$publicUrlLine = 'FRONTEND_PUBLIC_URL=http://host.docker.internal:28182'
$hasPublicUrl = $false
$envLines = @($envLines | ForEach-Object {
  if ($_ -match '^FRONTEND_PUBLIC_URL=') {
    $hasPublicUrl = $true
    $publicUrlLine
  } else {
    $_
  }
})
if (-not $hasPublicUrl) { $envLines += $publicUrlLine }
$envLines | Set-Content -Path $envFile -Encoding ascii

$composeArgs = @(
  '-p', 'carelens-presentation-local',
  '--env-file', '.env.jenkins',
  '-f', 'infra/docker/docker-compose.yml',
  '-f', 'infra/jenkins/compose-demo.override.yml',
  '--profile', 'e2e'
)

function Invoke-Compose {
  param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
  & docker compose @composeArgs @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "docker compose $($Arguments -join ' ') failed with exit code $LASTEXITCODE"
  }
}

function Wait-ForUrl {
  param([string]$Url, [string]$Label, [int]$TimeoutSeconds = 600)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    try {
      $response = Invoke-WebRequest -Uri $Url -TimeoutSec 5 -UseBasicParsing
      if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300) {
        Write-Host "$Label is ready."
        return
      }
    } catch {
      Start-Sleep -Seconds 5
    }
  }
  throw "Timed out waiting for $Label at $Url"
}

$demoPassed = $false
try {
  Write-Host 'Starting the isolated local CareLens demo and Chrome Selenium service...'
  Invoke-Compose up --build --detach frontend worker selenium-chrome

  Wait-ForUrl -Url 'http://localhost:28182/healthz' -Label 'CareLens frontend'
  Wait-ForUrl -Url 'http://localhost:24444/status' -Label 'Chrome Selenium'
  Wait-ForUrl -Url 'http://localhost:27900/' -Label 'Chrome live view'

  $chromeViewUrl = 'http://localhost:27900/?autoconnect=1&resize=scale'
  Write-Host "LIVE CHROME VIEW: $chromeViewUrl"
  if ((Get-Process -Id $PID).SessionId -gt 0) {
    $chromeCommand = Get-Command chrome.exe -ErrorAction SilentlyContinue
    if ($chromeCommand) { Start-Process $chromeCommand.Source -ArgumentList $chromeViewUrl }
    else { Start-Process $chromeViewUrl }
  } else {
    Write-Host 'This process has no interactive desktop; open the live-view URL in desktop Chrome.'
  }

  Write-Host 'Seeding synthetic patient, doctor, and administrator demo accounts...'
  Invoke-Compose exec --no-TTY core-api node scripts/seed-local.mjs

  # The browser runs inside Selenium's container, so localhost there is not the Windows host.
  $env:CARELENS_E2E_BASE_URL = 'http://host.docker.internal:28182'
  $env:SELENIUM_CHROME_URL = 'http://localhost:24444'
  $env:CARELENS_E2E_RUNS = 'chrome-desktop'
  $env:CARELENS_E2E_HEADLESS = 'false'
  $env:CARELENS_E2E_PRESENTATION_FLOW = 'true'
  Write-Host 'Running the visible patient-to-doctor demo flow in Chrome...'
  & npm run fe:e2e
  if ($LASTEXITCODE -ne 0) {
    throw "Selenium demo failed with exit code $LASTEXITCODE"
  }

  $demoPassed = $true
  Write-Host 'Local CareLens demo is available at http://localhost:28182'
} finally {
  if (-not $demoPassed) {
    try {
      Invoke-Compose stop selenium-chrome
    } catch {
      Write-Warning "Could not stop Selenium Chrome: $($_.Exception.Message)"
    }
  } else {
    Write-Host 'Chrome live view remains available at http://localhost:27900/?autoconnect=1&resize=scale'
    Write-Host 'Stop the demo stack after the presentation with docker compose down (without -v to keep its local data).'
  }
}
