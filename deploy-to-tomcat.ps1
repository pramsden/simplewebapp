<#
  deploy-to-tomcat.ps1

  Builds the WAR (if needed) and deploys to a local Tomcat 10.x installation.
  It can stop/start Tomcat either via a Windows service name (if Tomcat is installed as a service)
  or via the Tomcat `catalina.bat` script in the Tomcat `bin` directory.

  Usage: run from the repository root in PowerShell (Windows PowerShell 5.1):
    .\deploy-to-tomcat.ps1

  Environment variables supported:
    TOMCAT_HOME - path to Tomcat installation (optional; you will be prompted if not set)

  When prompted for a service name, press Enter to skip and the script will attempt to use
  the Tomcat `catalina.bat` script located under the provided `TOMCAT_HOME`.
#>

function Abort($msg) {
    Write-Error $msg
    exit 1
}

Push-Location (Resolve-Path .) | Out-Null

if (-not (Test-Path -Path "target\simplewebapp.war")) {
    Write-Host "WAR not found. Running 'mvn package' to build the project..."
    & mvn package
    if ($LASTEXITCODE -ne 0) {
        Abort "Maven build failed. Fix build errors and retry."
    }
}

$warPath = Join-Path -Path (Get-Location) -ChildPath "target\simplewebapp.war"

$tomcatHome = $env:TOMCAT_HOME
if ([string]::IsNullOrWhiteSpace($tomcatHome)) {
    $default = 'C:\Program Files\Apache Software Foundation\Tomcat 10.0'
    $inputPath = Read-Host "Enter Tomcat installation path (TOMCAT_HOME) or press Enter to use '$default'"
    if ([string]::IsNullOrWhiteSpace($inputPath)) {
        $tomcatHome = $default
    } else {
        $tomcatHome = $inputPath
    }
}

if (-not (Test-Path -Path $tomcatHome)) {
    Abort "Tomcat path '$tomcatHome' does not exist. Set TOMCAT_HOME correctly and retry."
}

$serviceName = Read-Host "If Tomcat is installed as a Windows service, enter its service name (or press Enter to skip)"

$useService = -not [string]::IsNullOrWhiteSpace($serviceName)

if ($useService) {
    try {
        $svc = Get-Service -Name $serviceName -ErrorAction Stop
    } catch {
        Abort "Service '$serviceName' not found. Check the name or leave blank to use catalina.bat."
    }
}

$webappsPath = Join-Path -Path $tomcatHome -ChildPath "webapps"
if (-not (Test-Path -Path $webappsPath)) {
    Abort "Tomcat 'webapps' directory not found at '$webappsPath'. Is this a Tomcat installation?"
}

Write-Host "Deploying WAR to Tomcat at: $tomcatHome"

if ($useService) {
    Write-Host "Stopping Tomcat service '$serviceName'..."
    Stop-Service -Name $serviceName -Force -ErrorAction Stop
} else {
    $catalina = Join-Path -Path $tomcatHome -ChildPath 'bin\catalina.bat'
    if (Test-Path -Path $catalina) {
        Write-Host "Stopping Tomcat via catalina.bat..."
        & "$catalina" stop
    } else {
        Write-Warning "No service name provided and 'catalina.bat' not found. Tomcat may remain running; continue to copy WAR anyway."
    }
}

$destWar = Join-Path -Path $webappsPath -ChildPath "simplewebapp.war"
Write-Host "Copying $warPath -> $destWar"
Copy-Item -Path $warPath -Destination $destWar -Force

if ($useService) {
    Write-Host "Starting Tomcat service '$serviceName'..."
    Start-Service -Name $serviceName -ErrorAction Stop
} else {
    if (Test-Path -Path $catalina) {
        Write-Host "Starting Tomcat via catalina.bat (start)..."
        Start-Process -FilePath $catalina -ArgumentList 'start' -WorkingDirectory (Join-Path $tomcatHome 'bin') | Out-Null
    } else {
        Write-Warning "Could not start Tomcat automatically. Start it manually (service or catalina.bat start)."
    }
}

Write-Host "Deployment complete. Application should be available at: http://localhost:8080/simplewebapp/"

Pop-Location | Out-Null
