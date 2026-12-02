pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
  }

  triggers {
    // Jenkins checks GitHub about once a minute and builds when demo-rc changes.
    pollSCM('H/1 * * * *')
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
      }
    }

    stage('Install dependencies') {
      steps {
        bat 'npm ci'
      }
    }

    stage('Check 1 - Lint') {
      steps {
        bat 'npm run lint'
      }
    }

    stage('Check 2 - Unit tests') {
      steps {
        bat 'npm test'
      }
    }

    stage('Check 3 - Frontend build') {
      steps {
        bat 'npm run fe:build'
      }
    }

    stage('Check 4 - Selenium smoke') {
      steps {
        script {
          writeFile file: 'jenkins-selenium.ps1', text: '''
$ErrorActionPreference = 'Stop'
Set-Location $env:WORKSPACE

# Jenkins checks out on Windows; these shell scripts run inside Linux containers.
foreach ($relativePath in @('infra/docker/mongo-entrypoint.sh', 'frontend/docker/10-runtime-config.sh')) {
  $linuxScript = Join-Path $env:WORKSPACE $relativePath
  $scriptText = [System.IO.File]::ReadAllText($linuxScript)
  [System.IO.File]::WriteAllText(
    $linuxScript,
    ($scriptText -replace "`r`n?", "`n"),
    [System.Text.UTF8Encoding]::new($false)
  )
}

$envFile = Join-Path $env:WORKSPACE '.env.jenkins'
if (-not (Test-Path $envFile)) {
  $newDemoSecret = { [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N') }
  @(
    'CARELENS_ENVIRONMENT=local'
    'AUTH_PROVIDER=mock'
    'FRONTEND_PUBLIC_URL=http://host.docker.internal:28182'
    'FRONTEND_HOST_PORT=28182'
    'MONGO_ROOT_USERNAME=carelens_ci'
    "MONGO_ROOT_PASSWORD=$(& $newDemoSecret)"
    "MONGO_REPLICA_KEY=$(& $newDemoSecret)"
    "MONGODB_APP_PASSWORD=$(& $newDemoSecret)"
    "JWT_SIGNING_SECRET=$(& $newDemoSecret)"
    "OIDC_TRANSACTION_KEY=$(& $newDemoSecret)"
    "GRAFANA_PASSWORD=$(& $newDemoSecret)"
  ) | Set-Content -Path $envFile -Encoding ascii
}
$envLines = @(Get-Content -Path $envFile)
$demoSettings = @{
  FRONTEND_PUBLIC_URL = 'http://host.docker.internal:28182'
  FRONTEND_HOST_PORT = '28182'
}
foreach ($key in $demoSettings.Keys) {
  $settingLine = "$key=$($demoSettings[$key])"
  $found = $false
  $envLines = @($envLines | ForEach-Object {
    if ($_ -match "^$key=") { $found = $true; $settingLine } else { $_ }
  })
  if (-not $found) { $envLines += $settingLine }
}
$envLines | Set-Content -Path $envFile -Encoding ascii

$overrideFile = Join-Path $env:TEMP 'carelens-jenkins-compose.override.yml'
@'
services:
  mongo:
    ports: !override []
  mailpit:
    ports: !override []
  ml-service:
    ports: !override []
  core-api:
    ports: !override []
  frontend:
    ports: !override
      - "127.0.0.1:28182:8080"
  selenium-chrome:
    ports: !override
      - "127.0.0.1:24444:4444"
      - "127.0.0.1:27900:7900"
    environment:
      SE_VNC_NO_PASSWORD: "true"
'@ | Set-Content -Path $overrideFile -Encoding ascii

$projectSuffix = ($env:JOB_NAME -replace '[^a-zA-Z0-9_-]', '-').ToLowerInvariant()
$composeArgs = @(
  '-p', "carelens-jenkins-$projectSuffix",
  '--env-file', '.env.jenkins',
  '-f', 'infra/docker/docker-compose.yml',
  '-f', $overrideFile,
  '--profile', 'e2e'
)
function Invoke-Compose {
  param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
  & docker compose @composeArgs @Arguments
  if ($LASTEXITCODE -ne 0) { throw "docker compose failed: $($Arguments -join ' ')" }
}
function Wait-ForUrl {
  param([string]$Url, [string]$Label)
  $deadline = (Get-Date).AddMinutes(10)
  while ((Get-Date) -lt $deadline) {
    try {
      $response = Invoke-WebRequest -Uri $Url -TimeoutSec 5 -UseBasicParsing
      if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300) {
        Write-Host "$Label is ready."
        return
      }
    } catch { Start-Sleep -Seconds 5 }
  }
  Write-Warning "$Label did not become ready; current Compose status and frontend logs follow."
  Invoke-Compose ps
  Invoke-Compose logs --no-color --tail 80 frontend
  throw "Timed out waiting for $Label at $Url"
}

$demoPassed = $false
try {
  Invoke-Compose up --build --detach frontend worker selenium-chrome
  Wait-ForUrl 'http://localhost:28182/healthz' 'CareLens frontend'
  Wait-ForUrl 'http://localhost:24444/status' 'Chrome Selenium'
  Wait-ForUrl 'http://localhost:27900/' 'Chrome live view'
  $chromeViewUrl = 'http://localhost:27900/?autoconnect=1&resize=scale'
  Write-Host "LIVE CHROME VIEW: $chromeViewUrl"
  if ((Get-Process -Id $PID).SessionId -gt 0) {
    Start-Process $chromeViewUrl
  } else {
    Write-Host 'Jenkins is running as a Windows service; open the live-view URL in desktop Chrome to watch.'
  }
  Write-Host 'Seeding synthetic patient, doctor, and administrator demo accounts...'
  Invoke-Compose exec --no-TTY core-api node scripts/seed-local.mjs
  $env:CARELENS_E2E_BASE_URL = 'http://host.docker.internal:28182'
  $env:SELENIUM_CHROME_URL = 'http://localhost:24444'
  $env:CARELENS_E2E_RUNS = 'chrome-desktop'
  $env:CARELENS_E2E_HEADLESS = 'false'
  $env:CARELENS_E2E_PRESENTATION_FLOW = 'true'
  npm run fe:e2e
  if ($LASTEXITCODE -ne 0) { throw "Selenium smoke failed with exit code $LASTEXITCODE" }
  $demoPassed = $true
  Write-Host 'Local CareLens demo is available at http://localhost:28182'
} finally {
  if (-not $demoPassed) {
    try { Invoke-Compose stop selenium-chrome } catch { Write-Warning $_ }
  } else {
    Write-Host 'Chrome live view remains available at http://localhost:27900/?autoconnect=1&resize=scale'
  }
}
'''
          bat 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File jenkins-selenium.ps1'
        }
      }
    }
  }
}
