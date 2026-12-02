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

# Jenkins checks out on Windows; this script is bind-mounted into Linux MongoDB.
$mongoEntrypoint = Join-Path $env:WORKSPACE 'infra/docker/mongo-entrypoint.sh'
$mongoScriptText = [System.IO.File]::ReadAllText($mongoEntrypoint)
[System.IO.File]::WriteAllText(
  $mongoEntrypoint,
  ($mongoScriptText -replace "`r`n?", "`n"),
  [System.Text.UTF8Encoding]::new($false)
)

$envFile = Join-Path $env:WORKSPACE '.env.jenkins'
if (-not (Test-Path $envFile)) {
  $newDemoSecret = { [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N') }
  @(
    'CARELENS_ENVIRONMENT=local'
    'AUTH_PROVIDER=mock'
    'FRONTEND_PUBLIC_URL=http://host.docker.internal:18182'
    'FRONTEND_HOST_PORT=18182'
    'ML_HOST_PORT=18000'
    'MONGO_ROOT_USERNAME=carelens_ci'
    "MONGO_ROOT_PASSWORD=$(& $newDemoSecret)"
    "MONGO_REPLICA_KEY=$(& $newDemoSecret)"
    "MONGODB_APP_PASSWORD=$(& $newDemoSecret)"
    "JWT_SIGNING_SECRET=$(& $newDemoSecret)"
    "OIDC_TRANSACTION_KEY=$(& $newDemoSecret)"
    "GRAFANA_PASSWORD=$(& $newDemoSecret)"
  ) | Set-Content -Path $envFile -Encoding ascii
}

$overrideFile = Join-Path $env:TEMP 'carelens-jenkins-compose.override.yml'
@'
services:
  mongo:
    ports: !override
      - "127.0.0.1:27118:27017"
  mailpit:
    ports: !override
      - "127.0.0.1:11025:1025"
      - "127.0.0.1:18025:8025"
  ml-service:
    ports: !override
      - "127.0.0.1:18000:8000"
  core-api:
    ports: !override
      - "127.0.0.1:13000:3000"
  frontend:
    ports: !override
      - "127.0.0.1:18182:8080"
  selenium-chrome:
    ports: !override
      - "127.0.0.1:14444:4444"
'@ | Set-Content -Path $overrideFile -Encoding ascii

$composeArgs = @(
  '-p', ('carelens-jenkins-' + [Convert]::ToHexString(
    [System.Security.Cryptography.SHA256]::HashData(
      [System.Text.Encoding]::UTF8.GetBytes($env:WORKSPACE)
    )
  ).Substring(0, 8).ToLowerInvariant()),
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
  throw "Timed out waiting for $Label at $Url"
}

try {
  Invoke-Compose up --build --detach frontend worker selenium-chrome
  Wait-ForUrl 'http://localhost:18182/healthz' 'CareLens frontend'
  Wait-ForUrl 'http://localhost:14444/status' 'Chrome Selenium'
  $env:CARELENS_E2E_BASE_URL = 'http://host.docker.internal:18182'
  $env:SELENIUM_CHROME_URL = 'http://localhost:14444'
  $env:CARELENS_E2E_RUNS = 'chrome-desktop'
  $env:CARELENS_E2E_PUBLIC_ONLY = 'true'
  npm run fe:e2e
  if ($LASTEXITCODE -ne 0) { throw "Selenium smoke failed with exit code $LASTEXITCODE" }
  Write-Host 'Local CareLens demo is available at http://localhost:18182'
} finally {
  try { Invoke-Compose stop selenium-chrome } catch { Write-Warning $_ }
}
'''
          bat 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File jenkins-selenium.ps1'
        }
      }
    }
  }
}
