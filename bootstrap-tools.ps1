param(
    [string]$JdkUrl = "https://api.adoptium.net/v3/binary/latest/11/ga/windows/x64/jdk/hotspot/normal/eclipse",
    [string]$MavenVersion = "3.9.9"
)

$ErrorActionPreference = "Stop"

$toolsDir = Join-Path $PSScriptRoot ".tools"
$downloadsDir = Join-Path $toolsDir "downloads"
$jdkDir = Join-Path $toolsDir "jdk-11"
$mavenDir = Join-Path $toolsDir "apache-maven-$MavenVersion"

New-Item -ItemType Directory -Force -Path $toolsDir, $downloadsDir | Out-Null

function Expand-SingleRootZip {
    param(
        [string]$ZipPath,
        [string]$Destination,
        [string]$TempName
    )

    $tempDir = Join-Path $downloadsDir $TempName
    if (Test-Path $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $tempDir | Out-Null

    Expand-Archive -LiteralPath $ZipPath -DestinationPath $tempDir -Force
    $root = Get-ChildItem -LiteralPath $tempDir -Directory | Select-Object -First 1
    if (-not $root) {
        throw "Archive '$ZipPath' did not contain a root directory."
    }

    if (Test-Path $Destination) {
        Remove-Item -LiteralPath $Destination -Recurse -Force
    }
    Move-Item -LiteralPath $root.FullName -Destination $Destination
    Remove-Item -LiteralPath $tempDir -Recurse -Force
}

if (-not (Test-Path (Join-Path $jdkDir "bin\java.exe"))) {
    $jdkZip = Join-Path $downloadsDir "jdk-11.zip"
    Write-Host "Downloading project-local JDK 11..."
    Invoke-WebRequest -Uri $JdkUrl -OutFile $jdkZip
    Write-Host "Extracting JDK 11 into $jdkDir"
    Expand-SingleRootZip -ZipPath $jdkZip -Destination $jdkDir -TempName "jdk-extract"
} else {
    Write-Host "Project-local JDK already exists: $jdkDir"
}

if (-not (Test-Path (Join-Path $mavenDir "bin\mvn.cmd"))) {
    $mavenZip = Join-Path $downloadsDir "apache-maven-$MavenVersion-bin.zip"
    $mavenUrl = "https://archive.apache.org/dist/maven/maven-3/$MavenVersion/binaries/apache-maven-$MavenVersion-bin.zip"
    Write-Host "Downloading project-local Maven $MavenVersion..."
    Invoke-WebRequest -Uri $mavenUrl -OutFile $mavenZip
    Write-Host "Extracting Maven into $mavenDir"
    Expand-SingleRootZip -ZipPath $mavenZip -Destination $mavenDir -TempName "maven-extract"
} else {
    Write-Host "Project-local Maven already exists: $mavenDir"
}

Write-Host ""
Write-Host "Project toolchain ready:"
Write-Host "  JAVA_HOME = $jdkDir"
Write-Host "  java      = $(Join-Path $jdkDir "bin\java.exe")"
Write-Host "  maven     = $(Join-Path $mavenDir "bin\mvn.cmd")"
Write-Host ""
Write-Host "Run the benchmark with:"
Write-Host "  .\run-benchmark.ps1"
