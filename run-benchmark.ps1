param([int]$PollMilliseconds = 100)
$ErrorActionPreference = "Stop"

# ═══════════════════════════════════════════════════════════════════════════════
# CONFIGURATION — edit these two sections to control what gets benchmarked
# ═══════════════════════════════════════════════════════════════════════════════

# Library definitions.
# Artifacts : all Maven artifactIds for this library (all downloaded per version).
# Patterns  : glob patterns matching this library's JARs by filename.
# Versions  : list of versions to benchmark.
$libraryDefs = [ordered]@{
    "timeshape" = @{
        Group     = "net.iakovlev"
        Artifacts = @("timeshape")
        Patterns  = @("timeshape-*.jar")
        Versions  = @("2025b.28", "2023b.19")
    }
    "timezonemap" = @{
        Group     = "us.dustinj.timezonemap"
        Artifacts = @("timezonemap", "timezonemap-data", "timezonemap-serialization")
        Patterns  = @("timezonemap-*.jar")
        Versions  = @("4.5")
    }
    "latlongtotimezone" = @{
        Group     = "com.moodysalem"
        Artifacts = @("LatLongToTimezoneMaven")
        Patterns  = @("LatLongToTimezoneMaven-*.jar")
        Versions  = @("1.2")
    }
    "geotimezone" = @{
        Group     = "com.github.bfsmith"
        Artifacts = @("geotimezone")
        Patterns  = @("geotimezone-*.jar")
        Versions  = @("1.0.3")
    }
}

# Strategy definitions.
# Each strategy runs for every version in its library's Versions list.
# Add a Versions field on a strategy entry to restrict it to specific versions only.
$strategyDefs = @(
    @{ Mode = "timeshape-world";         Library = "timeshape" }
    @{ Mode = "timeshape-eurasia";       Library = "timeshape";         Versions = @("2025b.28") }
    @{ Mode = "timeshape-eu-ea";         Library = "timeshape";         Versions = @("2025b.28") }
    @{ Mode = "timezonemap-world";       Library = "timezonemap" }
    @{ Mode = "timezonemap-eurasia";     Library = "timezonemap" }
    # timezonemap-eu-ea omitted: TimeZoneMap.forRegion() has a pathological slowdown (~4h) for
    # the eu-ea bounding box (lat 20-72, lon -25 to 145). Use timezonemap-eurasia instead.
    @{ Mode = "latlongtotimezone-world"; Library = "latlongtotimezone" }
    @{ Mode = "geotimezone-world";       Library = "geotimezone" }
)

# ═══════════════════════════════════════════════════════════════════════════════
# FUNCTIONS
# ═══════════════════════════════════════════════════════════════════════════════

function Resolve-ProjectCommand {
    param([string]$Name, [string[]]$LocalCandidates)
    foreach ($candidate in $LocalCandidates) {
        $path = Join-Path $PSScriptRoot $candidate
        if (Test-Path $path) { return (Resolve-Path $path).Path }
    }
    $found = Get-Command $Name -ErrorAction SilentlyContinue
    if ($found) { return $found.Source }
    throw "Required command '$Name' not found. Run .\bootstrap-tools.ps1 to install a project-local JDK and Maven under .tools."
}

function Format-Mb {
    param([long]$Bytes)
    return [math]::Round($Bytes / 1MB, 3).ToString("0.000", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Escape-Csv {
    param([string]$Value)
    if ($null -eq $Value) { return "" }
    if ($Value -match '[,"\r\n]') { return '"' + $Value.Replace('"', '""') + '"' }
    return $Value
}

function Parse-JavaResult {
    param([string]$Line)
    $map = [ordered]@{}
    foreach ($part in ($Line -split ",")) {
        if ($part -eq "JAVA_RESULT") { continue }
        $idx = $part.IndexOf("=")
        if ($idx -lt 1) { continue }
        $map[$part.Substring(0, $idx)] = $part.Substring($idx + 1)
    }
    return $map
}

function Get-CommonJarPaths {
    $allPatterns = @()
    foreach ($libDef in $libraryDefs.Values) { $allPatterns += $libDef.Patterns }
    return Get-ChildItem "target\dependency" -Filter "*.jar" -File | Where-Object {
        $name = $_.Name
        $isLib = $false
        foreach ($p in $allPatterns) { if ($name -like $p) { $isLib = $true; break } }
        -not $isLib
    } | ForEach-Object { $_.FullName }
}

function Get-JarSizeMb {
    param([string]$JarDir, [string[]]$Patterns)
    $total = 0L
    foreach ($p in $Patterns) {
        Get-ChildItem -Path $JarDir -Filter $p -File -ErrorAction SilentlyContinue |
            ForEach-Object { $total += $_.Length }
    }
    return Format-Mb $total
}

function Ensure-LibraryVersion {
    param([string]$LibKey, [string]$Version)
    $libDef = $libraryDefs[$LibKey]
    $versionDir = Join-Path $PWD "target\versioned\$LibKey\$Version"
    if (-not (Test-Path $versionDir)) { New-Item -ItemType Directory -Force -Path $versionDir | Out-Null }
    if ((Get-ChildItem $versionDir -Filter "*.jar" -File -ErrorAction SilentlyContinue).Count -eq 0) {
        Write-Host "  Downloading $LibKey@$Version..."
        foreach ($artifact in $libDef.Artifacts) {
            $artifactCoord = "$($libDef.Group):${artifact}:${Version}"
            & $mvnCommand "-Dmaven.repo.local=$mavenRepo" dependency:copy `
                "-Dartifact=$artifactCoord" `
                "-DoutputDirectory=$versionDir" -q
            if ($LASTEXITCODE -ne 0) { throw "Failed to download $artifactCoord" }
        }
    }
    return @(Get-ChildItem $versionDir -Filter "*.jar" -File | ForEach-Object { $_.FullName })
}

function Run-Strategy {
    param(
        [string]$StrategyMode,
        [string]$StrategyLabel,
        [string]$Classpath,
        [string]$JavaCommand,
        [long]$BaselinePrivateBytes = 0L
    )

    $safeLabel = $StrategyLabel -replace "[^a-zA-Z0-9_.-]", "_"
    $stdout = Join-Path $PWD "target\$safeLabel.stdout.log"
    $stderr = Join-Path $PWD "target\$safeLabel.stderr.log"
    if (Test-Path $stdout) { Remove-Item -LiteralPath $stdout }
    if (Test-Path $stderr) { Remove-Item -LiteralPath $stderr }

    $arguments = @(
        "-Xms256m", "-Xmx2g",
        "--add-opens", "java.base/java.lang=ALL-UNNAMED",
        "--add-opens", "java.base/java.util=ALL-UNNAMED",
        "--add-opens", "java.base/java.time=ALL-UNNAMED",
        "-cp", $Classpath, "Main", $StrategyMode
    )
    $process = Start-Process -FilePath $JavaCommand `
        -ArgumentList $arguments -NoNewWindow -PassThru `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr

    $peakPrivateMemory = 0L
    while (-not $process.HasExited) {
        try {
            $s = Get-Process -Id $process.Id -ErrorAction Stop
            if ($s.PrivateMemorySize64 -gt $peakPrivateMemory) { $peakPrivateMemory = $s.PrivateMemorySize64 }
        } catch { break }
        Start-Sleep -Milliseconds $PollMilliseconds
        $process.Refresh()
    }
    $process.WaitForExit()
    $process.Refresh()
    try {
        if ($process.PrivateMemorySize64 -gt $peakPrivateMemory) { $peakPrivateMemory = $process.PrivateMemorySize64 }
    } catch {}

    $stdoutText = if (Test-Path $stdout) { Get-Content -LiteralPath $stdout } else { @() }
    $stderrText = if (Test-Path $stderr) { Get-Content -LiteralPath $stderr } else { @() }

    $meaningfulErr = $stderrText | Where-Object { $_ -notlike "WARNING:*" -and $_ -notlike "*jol*" -and $_ -ne "" }
    if ($meaningfulErr.Count -gt 0) {
        Write-Host "  [stderr]"
        $meaningfulErr | ForEach-Object { Write-Host "    $_" }
    }

    if ($null -ne $process.ExitCode -and $process.ExitCode -ne 0) {
        $stdoutText | ForEach-Object { Write-Host $_ }
        throw "Java process for '$StrategyLabel' exited with code $($process.ExitCode)."
    }

    $javaLine = $stdoutText | Where-Object { $_ -like "JAVA_RESULT,*" } | Select-Object -First 1
    if (-not $javaLine) {
        $stdoutText | ForEach-Object { Write-Host $_ }
        throw "No JAVA_RESULT line found for '$StrategyLabel'."
    }

    $javaResult = Parse-JavaResult $javaLine
    $netBytes = $peakPrivateMemory - $BaselinePrivateBytes
    Write-Host ("  net_private={0} MB  jol={1} MB  init={2}ms  cold={3}us  warm_p99={4}us  accuracy={5}%" -f `
        (Format-Mb $netBytes), $javaResult["jol_mb"], $javaResult["init_ms"],
        $javaResult["cold_avg_us"], $javaResult["warm_p99_us"], $javaResult["accuracy_pct"])

    return [pscustomobject]@{
        Label            = $StrategyLabel
        Java             = $javaResult
        PeakPrivateBytes = $peakPrivateMemory
        PeakPrivateMb    = Format-Mb $peakPrivateMemory
        NetPrivateMb     = Format-Mb $netBytes
    }
}

# ═══════════════════════════════════════════════════════════════════════════════
# MAIN
# ═══════════════════════════════════════════════════════════════════════════════

$javaCommand = Resolve-ProjectCommand "java" @(".tools\jdk-11\bin\java.exe")
$mvnCommand  = Resolve-ProjectCommand "mvn"  @(".tools\apache-maven-3.9.9\bin\mvn.cmd")

$localJavaHome = Join-Path $PSScriptRoot ".tools\jdk-11"
if (Test-Path (Join-Path $localJavaHome "bin\java.exe")) {
    $env:JAVA_HOME = (Resolve-Path $localJavaHome).Path
    $env:Path = (Join-Path $env:JAVA_HOME "bin") + [System.IO.Path]::PathSeparator + $env:Path
}

Write-Host "Using java : $javaCommand"
Write-Host "Using maven: $mvnCommand"

$mavenRepo = Join-Path $PSScriptRoot ".m2\repository"
New-Item -ItemType Directory -Force -Path $mavenRepo | Out-Null

Write-Host "Compiling and copying dependencies..."
& $mvnCommand "-Dmaven.repo.local=$mavenRepo" -q clean package dependency:copy-dependencies
if ($LASTEXITCODE -ne 0) { throw "Maven build failed with exit code $LASTEXITCODE." }

Write-Host ""
Write-Host "Library JAR sizes (default versions from pom.xml):"
$depDir = Join-Path $PWD "target\dependency"
foreach ($libKey in $libraryDefs.Keys) {
    $libDef = $libraryDefs[$libKey]
    Write-Host ("  {0,-20} = {1} MB" -f $libKey, (Get-JarSizeMb $depDir $libDef.Patterns))
}

# Pre-download all required library versions
Write-Host ""
Write-Host "Preparing versioned JARs..."
$versionedJarMap = @{}
$requiredPairs = [System.Collections.Generic.List[object]]::new()
foreach ($stratDef in $strategyDefs) {
    $libKey  = $stratDef.Library
    $versions = if ($stratDef.ContainsKey("Versions")) { $stratDef.Versions } else { $libraryDefs[$libKey].Versions }
    foreach ($v in $versions) { $requiredPairs.Add(@{ Lib = $libKey; Ver = $v }) }
}
$uniquePairs = $requiredPairs | Sort-Object { "$($_.Lib)@$($_.Ver)" } -Unique
foreach ($pair in $uniquePairs) {
    $key = "$($pair.Lib)|$($pair.Ver)"
    $versionedJarMap[$key] = Ensure-LibraryVersion $pair.Lib $pair.Ver
}

# Common classpath (no library JARs — those are swapped per version)
$commonJarPaths = @(Get-CommonJarPaths)
$commonClasspath = (@((Join-Path $PWD "target\classes")) + $commonJarPaths) -join [IO.Path]::PathSeparator

# JVM baseline via noop strategy (common classpath only)
Write-Host ""
Write-Host "Measuring JVM baseline (noop)..."
$noopResult = Run-Strategy -StrategyMode "noop" -StrategyLabel "noop" `
    -Classpath $commonClasspath -JavaCommand $javaCommand
$jvmBaselineBytes = $noopResult.PeakPrivateBytes
Write-Host "  Baseline: $($noopResult.PeakPrivateMb) MB private"

# Run strategies
Write-Host ""
$results = @()
foreach ($stratDef in $strategyDefs) {
    $libKey   = $stratDef.Library
    $libDef   = $libraryDefs[$libKey]
    $versions = if ($stratDef.ContainsKey("Versions")) { $stratDef.Versions } else { $libDef.Versions }

    foreach ($version in $versions) {
        $label = "$($stratDef.Mode)@$version"
        Write-Host "Running $label..."

        $mapKey  = "$libKey|$version"
        $libJars = $versionedJarMap[$mapKey]
        if (-not $libJars -or $libJars.Count -eq 0) { throw "No JARs found for $mapKey" }

        $classpath  = ($commonClasspath + [IO.Path]::PathSeparator + ($libJars -join [IO.Path]::PathSeparator))
        $jarSizeMb  = Format-Mb (($libJars | ForEach-Object { (Get-Item -LiteralPath $_).Length }) | Measure-Object -Sum).Sum

        $result = Run-Strategy -StrategyMode $stratDef.Mode -StrategyLabel $label `
            -Classpath $classpath -JavaCommand $javaCommand `
            -BaselinePrivateBytes $jvmBaselineBytes

        $result | Add-Member -NotePropertyName "Version"   -NotePropertyValue $version
        $result | Add-Member -NotePropertyName "JarSizeMb" -NotePropertyValue $jarSizeMb
        $results += $result
    }
}

# Write CSV
$csvColumns = @(
    "strategy", "version", "jar_size_mb",
    "init_ms", "cleanup_ms",
    "cold_avg_us", "warm_avg_us", "warm_p50_us", "warm_p95_us", "warm_p99_us",
    "lookup_total_ms",
    "heap_delta_mb", "jol_mb", "peak_private_memory_mb", "net_private_mb",
    "accuracy_pct", "accuracy_correct", "accuracy_attempted",
    "skipped_count",
    # Timezone borders
    "col_du_pourtalet_fr", "col_du_pourtalet_es",
    "blagoveshchensk_ru", "heihe_cn",
    "indiana_us", "arizona_us",
    # Small islands & enclaves
    "lord_howe_au", "chatham_nz", "reunion_fr", "canary_es", "llivia_es",
    # Coastal ambiguous
    "english_channel", "strait_of_malacca", "cape_town_offshore",
    # Open ocean
    "atlantic_equator", "north_pacific", "indian_ocean",
    "arctic", "southern_ocean", "north_sea"
)

$csvLines = New-Object System.Collections.Generic.List[string]
$csvLines.Add(($csvColumns -join ","))
foreach ($result in $results) {
    $row = [ordered]@{}
    $row["strategy"]               = $result.Label -replace "@.*$", ""
    $row["version"]                = $result.Version
    $row["jar_size_mb"]            = $result.JarSizeMb
    $row["peak_private_memory_mb"] = $result.PeakPrivateMb
    $row["net_private_mb"]         = $result.NetPrivateMb
    foreach ($k in $result.Java.Keys) { $row[$k] = $result.Java[$k] }
    $values = foreach ($col in $csvColumns) { Escape-Csv ([string]$row[$col]) }
    $csvLines.Add(($values -join ","))
}
$csvPath = Join-Path $PWD "benchmark-results.csv"
$csvLines | Set-Content -LiteralPath $csvPath -Encoding UTF8

# Summary table
Write-Host ""
Write-Host "Summary:"
$fmt = "{0,-42} {1,8} {2,10} {3,10} {4,10} {5,9} {6,12} {7,8}"
Write-Host ($fmt -f "strategy@version", "init_ms", "cold_us", "warm_p50", "warm_p99", "acc_%", "net_priv_mb", "skipped")
Write-Host ("-" * 115)
foreach ($result in $results) {
    $j = $result.Java
    Write-Host ($fmt -f $result.Label, $j["init_ms"], $j["cold_avg_us"],
        $j["warm_p50_us"], $j["warm_p99_us"], $j["accuracy_pct"],
        $result.NetPrivateMb, $j["skipped_count"])
}

Write-Host ""
Write-Host "CSV written to $csvPath"
