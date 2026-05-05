param(
    [int]$PollMilliseconds = 100,
    [int]$BenchmarkCpuCount = 2
)
$ErrorActionPreference = "Stop"

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# CONFIGURATION â€” edit these two sections to control what gets benchmarked
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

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

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# FUNCTIONS
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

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

function HtmlEncode {
    param([object]$Value)
    if ($null -eq $Value) { return "" }
    return [System.Net.WebUtility]::HtmlEncode([string]$Value)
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
        "-XX:ActiveProcessorCount=$BenchmarkCpuCount",
        "--add-opens", "java.base/java.lang=ALL-UNNAMED",
        "--add-opens", "java.base/java.util=ALL-UNNAMED",
        "--add-opens", "java.base/java.time=ALL-UNNAMED",
        "-cp", $Classpath, "Main", $StrategyMode
    )
    $process = Start-Process -FilePath $JavaCommand `
        -ArgumentList $arguments -NoNewWindow -PassThru `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr

    if ($cpuAffinityMask -ne [IntPtr]::Zero) {
        try {
            $process.ProcessorAffinity = $cpuAffinityMask
            $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::AboveNormal
        } catch {
            Write-Warning "Could not set CPU affinity: $_"
        }
    }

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
    Write-Host ("  net_private={0} MB  jol={1} MB  init={2}ms  cold={3}us  warm_p99={4}us  normal_acc={5}%" -f `
        (Format-Mb $netBytes), $javaResult["jol_mb"], $javaResult["init_ms"],
        $javaResult["cold_avg_us"], $javaResult["warm_p99_us"], $javaResult["normal_accuracy_pct"])

    return [pscustomobject]@{
        Label            = $StrategyLabel
        Java             = $javaResult
        PeakPrivateBytes = $peakPrivateMemory
        PeakPrivateMb    = Format-Mb $peakPrivateMemory
        NetPrivateMb     = Format-Mb $netBytes
    }
}

# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
# MAIN
# â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

$statusDocumentation = @(
    [pscustomobject]@{ Status = "OK";                  en = "EXACT mode: returned value matches the expected timezone.";                                               fr = "Mode EXACT: la valeur retournee correspond au fuseau attendu.";                                        it = "Modalita EXACT: il valore restituito corrisponde al fuso atteso." },
    [pscustomobject]@{ Status = "KO(expected=X actual=Y)"; en = "EXACT mode: a timezone was returned but differs from expected.";                                    fr = "Mode EXACT: un fuseau a ete retourne mais differe du fuseau attendu.";                              it = "Modalita EXACT: restituito un fuso diverso da quello atteso." },
    [pscustomobject]@{ Status = "NULL(expected=X)";    en = "EXACT mode: the library returned null where a specific timezone was expected.";                         fr = "Mode EXACT: la librairie a retourne null alors qu'un fuseau precis etait attendu.";                  it = "Modalita EXACT: la libreria ha restituito null dove era atteso un fuso specifico." },
    [pscustomobject]@{ Status = "NON_NULL(actual=Y)";  en = "NON_NULL mode: pass  -  the library returned a timezone (any non-null value is accepted for sea points)."; fr = "Mode NON_NULL: OK  -  la librairie a retourne un fuseau (toute valeur non-null est acceptee pour les points en mer)."; it = "Modalita NON_NULL: OK  -  la libreria ha restituito un fuso (qualsiasi valore non-null e accettato)." },
    [pscustomobject]@{ Status = "NULL";                en = "NON_NULL mode: fail  -  the library returned null where any timezone was expected.";                       fr = "Mode NON_NULL: echec  -  la librairie a retourne null alors qu'on attendait n'importe quel fuseau."; it = "Modalita NON_NULL: fallito  -  la libreria ha restituito null dove era atteso qualsiasi fuso." },
    [pscustomobject]@{ Status = "INFO(actual=Y)";      en = "INFO_ONLY mode: result logged but not scored (near-border point, correct answer is ambiguous).";        fr = "Mode INFO_ONLY: resultat logue sans score (point pres d'une frontiere, reponse correcte ambigue)."; it = "Modalita INFO_ONLY: risultato registrato senza punteggio (punto vicino al confine, risposta ambigua)." },
    [pscustomobject]@{ Status = "INFO(null)";          en = "INFO_ONLY mode: library returned null, logged but not scored.";                                         fr = "Mode INFO_ONLY: la librairie a retourne null, logue sans score.";                                    it = "Modalita INFO_ONLY: la libreria ha restituito null, registrato senza punteggio." },
    [pscustomobject]@{ Status = "SKIP_OUT_OF_REGION";  en = "Lookup not attempted: coordinate is outside the strategy bounding box.";                                fr = "Lookup non tente: la coordonnee est hors de la bounding box de la strategie.";                       it = "Lookup non tentato: la coordinata e fuori dalla bounding box della strategia." }
)

function Get-StatusClass {
    param([string]$Value)
    if ($Value -eq "OK")                  { return "status-ok" }
    if ($Value -eq "SKIP_OUT_OF_REGION")  { return "status-skip" }
    if ($Value -eq "NULL")                { return "status-null" }   # NON_NULL mode fail
    if ($Value -like "NULL(*)")           { return "status-null" }   # EXACT mode null
    if ($Value -like "NON_NULL(*)")       { return "status-ok" }     # NON_NULL mode pass
    if ($Value -like "INFO(*)")           { return "status-info" }   # INFO_ONLY, not scored
    if ($Value -like "KO(*)")             { return "status-ko" }
    return ""
}

function Format-Milliseconds {
    param([string]$Value, [double]$Divisor)
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -eq "unavailable") { return $Value }
    $number = 0.0
    if (-not [double]::TryParse($Value, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
        return $Value
    }
    return ($number / $Divisor).ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Format-Seconds {
    param([string]$Value, [double]$Divisor)
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -eq "unavailable") { return $Value }
    $number = 0.0
    if (-not [double]::TryParse($Value, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
        return $Value
    }
    return ($number / $Divisor).ToString("0.000", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-Number {
    param([object]$Value)
    if ($null -eq $Value) { return $null }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text) -or $text -eq "unavailable") { return $null }
    $number = 0.0
    if (-not [double]::TryParse($text, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
        return $null
    }
    return $number
}

function Get-SortNumber {
    param([object]$Value, [switch]$MissingLow)
    $number = Get-Number $Value
    if ($null -eq $number) {
        if ($MissingLow) { return [double]::NegativeInfinity }
        return [double]::PositiveInfinity
    }
    return $number
}

function Get-NumberKey {
    param([double]$Value)
    return $Value.ToString("R", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-RankedStyleMaps {
    param(
        [object[]]$TableRows,
        [hashtable]$Directions,
        [string[]]$NeutralZeroColumns = @()
    )
    $styles = @{}
    foreach ($col in $Directions.Keys) {
        $items = @()
        foreach ($tableRow in $TableRows) {
            $number = Get-Number $tableRow.Values[$col]
            if ($null -eq $number) { continue }
            if (($NeutralZeroColumns -contains $col) -and ([math]::Abs($number) -lt 0.0000001)) { continue }
            $items += [pscustomobject]@{ Index = $tableRow.Index; Value = $number }
        }
        $unique = @($items | Select-Object -ExpandProperty Value | Sort-Object -Unique)
        if ($unique.Count -le 1) { continue }

        $ordered = if ([bool]$Directions[$col]) { @($unique | Sort-Object) } else { @($unique | Sort-Object -Descending) }
        $rankByValue = @{}
        for ($i = 0; $i -lt $ordered.Count; $i++) {
            $rankByValue[(Get-NumberKey $ordered[$i])] = $i
        }

        foreach ($item in $items) {
            $rank = $rankByValue[(Get-NumberKey $item.Value)]
            $ratio = if ($ordered.Count -eq 1) { 0.0 } else { $rank / ($ordered.Count - 1) }
            $distanceFromMiddle = [math]::Abs((2.0 * $ratio) - 1.0)
            $hue = [math]::Round(130.0 - (130.0 * $ratio), 0)
            $saturation = [math]::Round(50.0 + (18.0 * $distanceFromMiddle), 0)
            $lightness = [math]::Round(90.0 - (8.0 * $distanceFromMiddle), 0)
            $styles["$($item.Index)|$col"] = "background-color: hsl($hue, $saturation%, $lightness%);"
        }
    }
    return $styles
}

function Get-TdAttributes {
    param([bool]$IsNumeric, [string]$Style)
    $classes = @()
    if ($IsNumeric) { $classes += "num" }
    if (-not [string]::IsNullOrWhiteSpace($Style)) { $classes += "ranked-cell" }
    $classAttr = if ($classes.Count -gt 0) { " class=""$($classes -join " ")""" } else { "" }
    $styleAttr = if (-not [string]::IsNullOrWhiteSpace($Style)) { " style=""$Style""" } else { "" }
    return "$classAttr$styleAttr"
}

function Get-LocalizedReportText {
    param([ValidateSet("en", "fr", "it")][string]$Culture)
    $text = @{
        en = @{
            Lang = "en"; Title = "GPS-to-Timezone Benchmark Metrics"; PrecisionTitle = "Accuracy Details";
            Subtitle = "A compact view of what each library costs once it is loaded: process memory, Java heap, initialization time, and lookup latency.";
            PrecisionSubtitle = "Per-case lookup results across two test sets. SET A (54 cases): land-based EU + East Asia precision, strict match required, primary metric. SET B (20 scored + 5 unscored): maritime coverage and small-island resolution.";
            MetricsLink = "Metrics page"; PrecisionLink = "Accuracy details"; Generated = "Generated"; Rows = "strategies"; Source = "Source";
            TableTitle = "Main metrics"; DocsTitle = "Column guide"; StatusTitle = "Status values"; ConditionsTitle = "Benchmark context"; ReadTitle = "How to read these metrics";
            AccuracySummary = "SET A precision ranking"; SetBSummaryTitle = "SET B secondary checks"; EuCentersTitle = "A1 - EU city centres (17)"; EuBordersTitle = "A2 - EU timezone borders (13)"; EaCentersTitle = "A3 - East Asia city centres (14)"; EaBordersTitle = "A4 - East Asia timezone borders (10)"; MaritimeTitle = "B1 - Maritime, NON_NULL (9)"; IslandsTitle = "B2 - Small islands, EXACT (6)"; NearBorderTitle = "B3 - Near-border, INFO_ONLY / not scored (5)";
            Column = "Column"; Meaning = "What it shows"; Status = "Status"; Case = "Case"; ConditionSetting = "Setting"; ConditionBenchmark = "Benchmark"; ConditionKubernetes = "Kubernetes / Tomcat context";
            Intro = "This table is sorted from lightest to heaviest by net_private_mb: the estimated RAM added by the library. Green cells are better for that column; red cells need the most attention.";
            BenchmarkContext = "This benchmark is meant to compare libraries as if they were loaded by a small Java service. Each library runs alone in its own JVM, so one result does not pollute another. The setup is close in spirit to a small Java/Tomcat pod, but it is not an exact Kubernetes reproduction.";
            ReadMemory = "For memory decisions, start with net_private_mb. It estimates how much extra RAM the library adds to the service. Then check peak_private_memory_mb for the largest total footprint, and heap_delta_mb for the part that stays on the Java heap. jol_mb is useful when available, but 0.000 can simply mean JOL cannot see that memory.";
            ReadLatency = "After memory, check startup and lookup time. init_s is startup cost. warm_p50_ms is a typical lookup once the service is warm. warm_p99_ms highlights slower calls. cold_avg_ms shows first-use cost just after startup.";
            PrecisionIntro = "This table is sorted from most precise to least precise using SET A only. SET A asks a simple question: did the library return the expected timezone for useful land-based cases?";
            SetADesc = "SET A is the main precision set: 54 land-based Europe and East Asia cases. Use these results for the main accuracy decision.";
            SetBDesc = "SET B is secondary. It shows how libraries behave on difficult, extreme, or unlikely cases such as sea points and small islands. It is useful context, but it never changes the main precision ranking.";
            ColorLegend = "Green is better for that column; red is worse.";
        }
        fr = @{
            Lang = "fr"; Title = "Metriques du benchmark GPS vers timezone"; PrecisionTitle = "Details de la precision";
            Subtitle = "Vue compacte de ce que coute chaque librairie une fois chargee: memoire du processus, heap Java, temps d'initialisation et latence de lookup.";
            PrecisionSubtitle = "Resultats par cas sur deux sets de test. SET A (54 cas): precision terrestre EU + Asie de l'Est, correspondance exacte requise, metrique principale. SET B (20 scores + 5 non scores): couverture maritime et resolution des petites iles.";
            MetricsLink = "Page metriques"; PrecisionLink = "Details precision"; Generated = "Genere"; Rows = "strategies"; Source = "Source";
            TableTitle = "Metriques principales"; DocsTitle = "Guide des colonnes"; StatusTitle = "Valeurs de statut"; ConditionsTitle = "Contexte du benchmark"; ReadTitle = "Comment lire ces metriques";
            AccuracySummary = "Classement de precision SET A"; SetBSummaryTitle = "SET B secondaire"; EuCentersTitle = "A1 - Villes EU (17)"; EuBordersTitle = "A2 - Frontieres EU (13)"; EaCentersTitle = "A3 - Villes Asie de l'Est (14)"; EaBordersTitle = "A4 - Frontieres Asie de l'Est (10)"; MaritimeTitle = "B1 - Maritime, NON_NULL (9)"; IslandsTitle = "B2 - Petites iles, EXACT (6)"; NearBorderTitle = "B3 - Frontieres exactes, INFO_ONLY / non score (5)";
            Column = "Colonne"; Meaning = "Ce que cela montre"; Status = "Statut"; Case = "Cas"; ConditionSetting = "Parametre"; ConditionBenchmark = "Benchmark actuel"; ConditionKubernetes = "Contexte Kubernetes / Tomcat";
            Intro = "Ce tableau est classe du moins lourd au plus lourd avec net_private_mb: la RAM estimee ajoutee par la librairie. Vert = meilleur pour la colonne; rouge = point le plus defavorable.";
            BenchmarkContext = "Ce benchmark sert a comparer les librairies comme si elles etaient chargees par un petit service Java. Chaque librairie tourne seule dans sa JVM, pour qu'un resultat ne pollue pas le suivant. Le cadre ressemble a un petit pod Java/Tomcat, sans etre une reproduction exacte de Kubernetes.";
            ReadMemory = "Pour decider cote memoire, commence par net_private_mb. Cette colonne estime la RAM ajoutee au service par la librairie. Regarde ensuite peak_private_memory_mb pour le plus gros footprint total, et heap_delta_mb pour la part qui reste dans le heap Java. jol_mb est utile quand disponible, mais 0.000 peut simplement vouloir dire que JOL ne voit pas cette memoire.";
            ReadLatency = "Apres la memoire, regarde le demarrage et le temps de lookup. init_s est le cout de demarrage. warm_p50_ms represente un lookup typique une fois le service chaud. warm_p99_ms fait ressortir les appels lents. cold_avg_ms montre le cout juste apres le demarrage.";
            PrecisionIntro = "Ce tableau est classe du plus precis au moins precis avec le SET A uniquement. Le SET A pose une question simple: est-ce que la librairie retourne le fuseau horaire attendu pour des cas terrestres utiles ?";
            SetADesc = "Le SET A est le jeu principal de precision: 54 cas terrestres en Europe et en Asie de l'Est. C'est ce resultat qu'il faut utiliser pour la decision principale sur la precision.";
            SetBDesc = "Le SET B est secondaire. Il montre comment les librairies reagissent sur des cas difficiles, extremes ou peu probables comme la mer et les petites iles. C'est un contexte utile, mais il ne change jamais le classement principal de precision.";
            ColorLegend = "Vert = meilleur pour cette colonne; rouge = moins bon.";
        }
        it = @{
            Lang = "it"; Title = "Metriche benchmark GPS verso timezone"; PrecisionTitle = "Dettagli accuratezza";
            Subtitle = "Vista compatta del costo di ogni libreria una volta caricata: memoria del processo, heap Java, tempo di inizializzazione e latenza dei lookup.";
            PrecisionSubtitle = "Risultati per caso su due set di test. SET A (54 casi): precisione terrestre EU + Asia orientale, corrispondenza esatta richiesta, metrica principale. SET B (20 valutati + 5 non valutati): copertura marittima e risoluzione delle piccole isole.";
            MetricsLink = "Pagina metriche"; PrecisionLink = "Dettagli accuratezza"; Generated = "Generato"; Rows = "strategie"; Source = "Sorgente";
            TableTitle = "Metriche principali"; DocsTitle = "Guida alle colonne"; StatusTitle = "Valori di stato"; ConditionsTitle = "Contesto del benchmark"; ReadTitle = "Come leggere queste metriche";
            AccuracySummary = "Classifica accuratezza SET A"; SetBSummaryTitle = "SET B secondario"; EuCentersTitle = "A1 - Citta EU (17)"; EuBordersTitle = "A2 - Confini EU (13)"; EaCentersTitle = "A3 - Citta Asia orientale (14)"; EaBordersTitle = "A4 - Confini Asia orientale (10)"; MaritimeTitle = "B1 - Marittimo, NON_NULL (9)"; IslandsTitle = "B2 - Piccole isole, EXACT (6)"; NearBorderTitle = "B3 - Confini esatti, INFO_ONLY / non valutato (5)";
            Column = "Colonna"; Meaning = "Cosa mostra"; Status = "Stato"; Case = "Caso"; ConditionSetting = "Parametro"; ConditionBenchmark = "Benchmark attuale"; ConditionKubernetes = "Contesto Kubernetes / Tomcat";
            Intro = "Questa tabella e ordinata dalla libreria piu leggera alla piu pesante usando net_private_mb: la RAM stimata aggiunta dalla libreria. Verde = migliore per la colonna; rosso = punto piu sfavorevole.";
            BenchmarkContext = "Questo benchmark serve a confrontare le librerie come se fossero caricate da un piccolo servizio Java. Ogni libreria gira da sola nella propria JVM, cosi un risultato non inquina il successivo. Il contesto somiglia a un piccolo pod Java/Tomcat, ma non e una riproduzione esatta di Kubernetes.";
            ReadMemory = "Per decidere sulla memoria, parti da net_private_mb. Questa colonna stima la RAM aggiunta al servizio dalla libreria. Poi guarda peak_private_memory_mb per il footprint totale massimo, e heap_delta_mb per la parte che resta nell'heap Java. jol_mb e utile quando disponibile, ma 0.000 puo semplicemente indicare che JOL non vede quella memoria.";
            ReadLatency = "Dopo la memoria, guarda avvio e lookup. init_s e il costo di avvio. warm_p50_ms rappresenta un lookup tipico quando il servizio e caldo. warm_p99_ms evidenzia le chiamate lente. cold_avg_ms mostra il costo subito dopo l'avvio.";
            PrecisionIntro = "Questa tabella e ordinata dal piu preciso al meno preciso usando solo il SET A. Il SET A fa una domanda semplice: la libreria restituisce il fuso orario atteso per casi terrestri utili?";
            SetADesc = "Il SET A e il set principale di accuratezza: 54 casi terrestri in Europa e Asia orientale. Usa questo risultato per la decisione principale sulla precisione.";
            SetBDesc = "Il SET B e secondario. Mostra come le librerie reagiscono a casi difficili, estremi o poco probabili, come mare e piccole isole. E contesto utile, ma non cambia mai la classifica principale di precisione.";
            ColorLegend = "Verde = migliore per questa colonna; rosso = peggiore.";
        }
    }
    return $text[$Culture]
}

function Get-ColumnDocs {
    param([ValidateSet("en", "fr", "it")][string]$Culture)
    $docs = @{
        en = @{
            strategy = "Strategy name: a library plus a geographic region, e.g. timeshape-world or timeshape-eu-ea."; version = "Library version used for this run.";
            net_private_mb = "Estimated extra RAM added by the library. Lower is better for a small service."; peak_private_memory_mb = "Largest total RAM footprint seen for the Java process. Lower leaves more headroom.";
            heap_delta_mb = "Extra Java heap kept after the library is loaded. Lower means fewer Java objects kept in memory."; jol_mb = "Object memory visible to JOL. 0.000 or unavailable means not comparable, not necessarily free.";
            init_s = "Startup time to load and prepare the library. Lower means faster service start.";
            warm_p99_ms = "Slow-call lookup time once the service is warm. Lower is better."; warm_p50_ms = "Typical lookup time once the service is warm. Lower is better.";
            cold_avg_ms = "First-use lookup time just after startup. Lower is better."; lookup_total_ms = "Total first-pass lookup time across the benchmark cases. Lower is better.";
            jar_size_mb = "Size of the downloaded library JAR file(s). Useful context for container image sizing, but much less important than RAM for runtime memory planning.";
            normal_total = "Number of useful land-based SET A cases."; normal_success = "SET A cases where the expected timezone was returned.";
            normal_failed = "SET A cases where the expected timezone was not returned. This is total minus success. Lower is better.";
            normal_failure = "SET A cases where the expected timezone was not returned. Lower is better."; normal_null = "SET A cases with no timezone result.";
            normal_skipped = "SET A cases not attempted."; normal_accuracy_pct = "Main precision score on SET A. Higher is better.";
            edge_total = "Number of secondary SET B cases used for this score."; edge_success = "SET B cases that passed.";
            edge_failure = "SET B cases that failed. Lower is better."; edge_skipped = "SET B cases not attempted.";
            edge_accuracy_pct = "Secondary score for difficult edge cases. Higher is better, but it does not change the SET A ranking.";
            info_only_total = "Number of SET B INFO_ONLY (near-border) cases attempted. These 5 cases sit very close to or on a timezone polygon boundary where polygon precision varies between libraries."; info_only_non_null = "INFO_ONLY cases where the library returned some timezone. Logged in the per-case column for inspection, never counted in any score.";
            info_only_null = "INFO_ONLY cases where the library returned null. Logged for inspection, never counted in any score."; info_only_skipped = "INFO_ONLY cases skipped (outside strategy bounding box).";
        }
        fr = @{
            strategy = "Nom de la strategie: une librairie plus une region geographique, ex. timeshape-world ou timeshape-eu-ea."; version = "Version de la librairie utilisee pour ce run.";
            net_private_mb = "RAM estimee ajoutee par la librairie. Plus bas = mieux pour un petit service."; peak_private_memory_mb = "Plus gros footprint total du processus Java. Plus bas laisse plus de marge.";
            heap_delta_mb = "Heap Java garde en plus apres chargement de la librairie. Plus bas signifie moins d'objets gardes en memoire."; jol_mb = "Memoire objet visible par JOL. 0.000 ou unavailable veut dire non comparable, pas forcement gratuit.";
            init_s = "Temps de demarrage pour charger et preparer la librairie. Plus bas = demarrage plus rapide.";
            warm_p99_ms = "Temps de lookup des appels lents quand le service est chaud. Plus bas = mieux."; warm_p50_ms = "Temps typique d'un lookup quand le service est chaud. Plus bas = mieux.";
            cold_avg_ms = "Temps de lookup juste apres le demarrage. Plus bas = mieux."; lookup_total_ms = "Temps total du premier passage sur les cas du benchmark. Plus bas = mieux.";
            jar_size_mb = "Taille des fichiers JAR de la librairie telecharges. Utile pour dimensionner l'image container, mais bien moins important que la RAM pour la planification memoire a l'execution.";
            normal_total = "Nombre de cas utiles terrestres du SET A."; normal_success = "Cas SET A ou le fuseau attendu a ete retourne.";
            normal_failed = "Cas SET A ou le fuseau attendu n'a pas ete retourne. C'est total moins succes. Plus bas = mieux.";
            normal_failure = "Cas SET A ou le fuseau attendu n'a pas ete retourne. Plus bas = mieux."; normal_null = "Cas SET A sans fuseau retourne.";
            normal_skipped = "Cas SET A non tentes."; normal_accuracy_pct = "Score principal de precision sur le SET A. Plus haut = mieux.";
            edge_total = "Nombre de cas secondaires SET B utilises pour ce score."; edge_success = "Cas SET B reussis.";
            edge_failure = "Cas SET B echoues. Plus bas = mieux."; edge_skipped = "Cas SET B non tentes.";
            edge_accuracy_pct = "Score secondaire sur des cas difficiles. Plus haut = mieux, mais cela ne change pas le classement SET A.";
            info_only_total = "Nombre de cas SET B INFO_ONLY (frontieres exactes) tentes. Ces 5 cas sont tres proches ou sur une frontiere de polygone de timezone ou la precision varie selon les librairies."; info_only_non_null = "Cas INFO_ONLY ou la librairie a retourne un fuseau. Logue dans la colonne par cas pour inspection, jamais compte dans un score.";
            info_only_null = "Cas INFO_ONLY ou la librairie a retourne null. Logue pour inspection, jamais compte dans un score."; info_only_skipped = "Cas INFO_ONLY ignores (hors bounding box de la strategie).";
        }
        it = @{
            strategy = "Nome della strategia: una libreria piu una regione geografica, es. timeshape-world o timeshape-eu-ea."; version = "Versione della libreria usata per questo run.";
            net_private_mb = "RAM stimata aggiunta dalla libreria. Piu basso = meglio per un piccolo servizio."; peak_private_memory_mb = "Massimo footprint totale del processo Java. Piu basso lascia piu margine.";
            heap_delta_mb = "Heap Java mantenuto in piu dopo il caricamento della libreria. Piu basso significa meno oggetti mantenuti in memoria."; jol_mb = "Memoria oggetti visibile a JOL. 0.000 o unavailable significa non comparabile, non necessariamente gratuito.";
            init_s = "Tempo di avvio per caricare e preparare la libreria. Piu basso = avvio piu rapido.";
            warm_p99_ms = "Latenza individuale al 99° percentile dopo 50 round di warm-up, misurata su 100 round x 74 casi. La coda alta: utile per stimare le chiamate piu lente che un servizio in esecuzione vedra."; warm_p50_ms = "Latenza individuale mediana nella fase di misurazione calda. Il costo tipico per chiamata una volta che la JVM ha compilato il percorso critico.";
            cold_avg_ms = "Tempo di lookup subito dopo l'avvio. Piu basso = meglio."; lookup_total_ms = "Tempo totale del primo passaggio sui casi del benchmark. Piu basso = meglio.";
            jar_size_mb = "Dimensione dei file JAR della libreria scaricati. Utile per il dimensionamento dell'immagine container, ma molto meno importante della RAM per la pianificazione della memoria a runtime.";
            normal_total = "Numero di casi terrestri utili del SET A."; normal_success = "Casi SET A in cui e stato restituito il fuso atteso.";
            normal_failed = "Casi SET A in cui il fuso atteso non e stato restituito. E totale meno successi. Piu basso = meglio.";
            normal_failure = "Casi SET A dove il fuso atteso non e stato restituito. Piu basso = meglio."; normal_null = "Casi SET A senza fuso restituito.";
            normal_skipped = "Casi SET A non tentati."; normal_accuracy_pct = "Punteggio principale di precisione sul SET A. Piu alto = meglio.";
            edge_total = "Numero di casi secondari SET B usati per questo punteggio."; edge_success = "Casi SET B riusciti.";
            edge_failure = "Casi SET B falliti. Piu basso = meglio."; edge_skipped = "Casi SET B non tentati.";
            edge_accuracy_pct = "Punteggio secondario su casi difficili. Piu alto = meglio, ma non cambia la classifica SET A.";
            info_only_total = "Numero di casi SET B INFO_ONLY (confini esatti) tentati. Questi 5 casi sono molto vicini o su un confine di poligono di fuso orario dove la precisione varia tra le librerie."; info_only_non_null = "Casi INFO_ONLY dove la libreria ha restituito un fuso. Registrato nella colonna per-caso per ispezione, mai contato in nessun punteggio.";
            info_only_null = "Casi INFO_ONLY dove la libreria ha restituito null. Registrato per ispezione, mai contato in nessun punteggio."; info_only_skipped = "Casi INFO_ONLY saltati (fuori bounding box della strategia).";
        }
    }
    return $docs[$Culture]
}

function Get-ReadableColumnDocs {
    param([ValidateSet("en", "fr", "it")][string]$Culture)
    $docs = @{
        en = @{
            strategy = "Strategy name."; version = "Library version.";
            net_private_mb = "Estimated extra RAM added by the library. Lower is better for a small service.";
            peak_private_memory_mb = "Largest total RAM footprint seen for the Java process. Lower leaves more headroom.";
            heap_delta_mb = "Extra Java heap kept after the library is loaded. Lower means fewer Java objects kept in memory.";
            jol_mb = "Object memory visible to JOL. 0.000 or unavailable means not comparable, not necessarily free.";
            init_s = "Startup time to load and prepare the library. Lower means faster service start.";
            warm_p99_ms = "Slow-call lookup time once the service is warm. Lower is better.";
            warm_p50_ms = "Typical lookup time once the service is warm. Lower is better.";
            cold_avg_ms = "First-use lookup time just after startup. Lower is better.";
            lookup_total_ms = "Total first-pass lookup time across the benchmark cases. Lower is better.";
            normal_accuracy_pct = "Main precision score on SET A. Higher is better.";
            normal_total = "Number of useful land-based SET A cases.";
            normal_success = "SET A cases where the expected timezone was returned.";
            normal_failed = "SET A cases where the expected timezone was not returned. This is total minus success. Lower is better.";
            edge_accuracy_pct = "Secondary score for difficult edge cases. Higher is better, but it does not change the SET A ranking.";
            edge_total = "Number of secondary SET B cases used for this score.";
            edge_success = "SET B cases that passed.";
            edge_failure = "SET B cases that failed. Lower is better.";
        }
        fr = @{
            strategy = "Nom de la strategie."; version = "Version de la librairie.";
            net_private_mb = "RAM estimee ajoutee par la librairie. Plus bas = mieux pour un petit service.";
            peak_private_memory_mb = "Plus gros footprint total du processus Java. Plus bas laisse plus de marge.";
            heap_delta_mb = "Heap Java garde en plus apres chargement de la librairie. Plus bas signifie moins d'objets gardes en memoire.";
            jol_mb = "Memoire objet visible par JOL. 0.000 ou unavailable veut dire non comparable, pas forcement gratuit.";
            init_s = "Temps de demarrage pour charger et preparer la librairie. Plus bas = demarrage plus rapide.";
            warm_p99_ms = "Temps de lookup des appels lents quand le service est chaud. Plus bas = mieux.";
            warm_p50_ms = "Temps typique d'un lookup quand le service est chaud. Plus bas = mieux.";
            cold_avg_ms = "Temps de lookup juste apres le demarrage. Plus bas = mieux.";
            lookup_total_ms = "Temps total du premier passage sur les cas du benchmark. Plus bas = mieux.";
            normal_accuracy_pct = "Score principal de precision sur le SET A. Plus haut = mieux.";
            normal_total = "Nombre de cas utiles terrestres du SET A.";
            normal_success = "Cas SET A ou le fuseau attendu a ete retourne.";
            normal_failed = "Cas SET A ou le fuseau attendu n'a pas ete retourne. C'est total moins succes. Plus bas = mieux.";
            edge_accuracy_pct = "Score secondaire sur des cas difficiles. Plus haut = mieux, mais cela ne change pas le classement SET A.";
            edge_total = "Nombre de cas secondaires SET B utilises pour ce score.";
            edge_success = "Cas SET B reussis.";
            edge_failure = "Cas SET B echoues. Plus bas = mieux.";
        }
        it = @{
            strategy = "Nome della strategia."; version = "Versione della libreria.";
            net_private_mb = "RAM stimata aggiunta dalla libreria. Piu basso = meglio per un piccolo servizio.";
            peak_private_memory_mb = "Massimo footprint totale del processo Java. Piu basso lascia piu margine.";
            heap_delta_mb = "Heap Java mantenuto in piu dopo il caricamento della libreria. Piu basso significa meno oggetti mantenuti in memoria.";
            jol_mb = "Memoria oggetti visibile a JOL. 0.000 o unavailable significa non comparabile, non necessariamente gratuito.";
            init_s = "Tempo di avvio per caricare e preparare la libreria. Piu basso = avvio piu rapido.";
            warm_p99_ms = "Tempo di lookup delle chiamate lente quando il servizio e caldo. Piu basso = meglio.";
            warm_p50_ms = "Tempo tipico di un lookup quando il servizio e caldo. Piu basso = meglio.";
            cold_avg_ms = "Tempo di lookup subito dopo l'avvio. Piu basso = meglio.";
            lookup_total_ms = "Tempo totale del primo passaggio sui casi del benchmark. Piu basso = meglio.";
            normal_accuracy_pct = "Punteggio principale di precisione sul SET A. Piu alto = meglio.";
            normal_total = "Numero di casi terrestri utili del SET A.";
            normal_success = "Casi SET A in cui e stato restituito il fuso atteso.";
            normal_failed = "Casi SET A in cui il fuso atteso non e stato restituito. E totale meno successi. Piu basso = meglio.";
            edge_accuracy_pct = "Punteggio secondario su casi difficili. Piu alto = meglio, ma non cambia la classifica SET A.";
            edge_total = "Numero di casi secondari SET B usati per questo punteggio.";
            edge_success = "Casi SET B riusciti.";
            edge_failure = "Casi SET B falliti. Piu basso = meglio.";
        }
    }
    return $docs[$Culture]
}

function Get-BenchmarkContext {
    param([ValidateSet("en", "fr", "it")][string]$Culture)
    $context = @{
        en = "This benchmark tries to approximate a small isolated Java service rather than a developer workstation run. Each library is loaded in its own JVM so memory does not leak from one strategy to the next. The JVM is limited to $BenchmarkCpuCount visible CPUs and runs with a 256 MB initial heap and a 2 GB maximum heap. That makes the results useful for thinking about a small Java/Tomcat pod, while still being a local Windows benchmark rather than an exact Kubernetes reproduction."
        fr = "Ce benchmark essaie de se rapprocher d'un petit service Java isole, pas d'un run de poste developpeur. Chaque librairie est chargee dans sa propre JVM pour eviter que la memoire d'une strategie contamine la suivante. La JVM voit $BenchmarkCpuCount CPU et tourne avec un heap de 256 Mo au depart, 2 Go au maximum. C'est utile pour raisonner sur un petit pod Java/Tomcat, tout en restant un benchmark Windows local, pas une reproduction exacte de Kubernetes."
        it = "Questo benchmark prova ad avvicinarsi a un piccolo servizio Java isolato, non a un run generico da workstation. Ogni libreria viene caricata nella propria JVM, cosi la memoria di una strategia non contamina la successiva. La JVM vede $BenchmarkCpuCount CPU e usa un heap iniziale di 256 MB, con massimo 2 GB. E utile per ragionare su un piccolo pod Java/Tomcat, pur restando un benchmark locale su Windows e non una riproduzione esatta di Kubernetes."
    }
    return $context[$Culture]
}

function Get-CaseDocs {
    param([ValidateSet("en", "fr", "it")][string]$Culture)
    $en = @{
        # A1 EU centres
        paris_center = "Paris (48.86N, 2.35E)  -  centre of France. Expected: Europe/Paris. Baseline reference case.";
        milan_center = "Milan (45.46N, 9.19E)  -  north Italy, close to Switzerland and France but clearly in Europe/Rome.";
        rome_center = "Rome (41.90N, 12.50E)  -  central Italy. Expected: Europe/Rome.";
        berlin_center = "Berlin (52.52N, 13.41E)  -  capital of Germany. Expected: Europe/Berlin.";
        warsaw_center = "Warsaw (52.23N, 21.01E)  -  capital of Poland. Expected: Europe/Warsaw.";
        london_center = "London (51.51N, 0.13W)  -  UK, different timezone from continental Europe. Expected: Europe/London.";
        dublin_center = "Dublin (53.35N, 6.26W)  -  Ireland. Expected: Europe/Dublin, distinct TZID from Europe/London despite same UTC offset.";
        madrid_center = "Madrid (40.42N, 3.70W)  -  continental Spain. Expected: Europe/Madrid.";
        lisbon_center = "Lisbon (38.72N, 9.14W)  -  Portugal. Geographically close to Spain but different timezone. Expected: Europe/Lisbon.";
        athens_center = "Athens (37.98N, 23.73E)  -  Greece, UTC+2. Expected: Europe/Athens.";
        helsinki_center = "Helsinki (60.17N, 24.94E)  -  Finland, close to Russia. Expected: Europe/Helsinki.";
        moscow_center = "Moscow (55.76N, 37.62E)  -  European Russia. Expected: Europe/Moscow. Different offset from Finland/Baltics.";
        zurich_center = "Zurich (47.38N, 8.54E)  -  Switzerland, close to Italy, France, and Germany. Expected: Europe/Zurich.";
        vienna_center = "Vienna (48.21N, 16.37E)  -  Austria. Expected: Europe/Vienna.";
        prague_center = "Prague (50.08N, 14.44E)  -  Czech Republic. Expected: Europe/Prague.";
        budapest_center = "Budapest (47.50N, 19.04E)  -  Hungary. Expected: Europe/Budapest.";
        bucharest_center = "Bucharest (44.43N, 26.10E)  -  Romania. Expected: Europe/Bucharest. Different UTC offset from central Europe.";
        # A2 EU borders
        como_it_5km_from_ch = "Como (45.81N, 9.09E)  -  Italy, ~5 km south of the Swiss border. Expected: Europe/Rome. A library using country-level lookup may return Europe/Zurich.";
        varese_it_15km_from_ch = "Varese (45.82N, 8.83E)  -  north Italy, ~15 km from Switzerland. Expected: Europe/Rome. Slightly further than Como, should be stable.";
        mendrisio_ch_10km_from_it = "Mendrisio (45.87N, 8.98E)  -  Switzerland, ~10 km north of Italy. Expected: Europe/Zurich. Mirror of Como; coarse polygons may bleed into Europe/Rome.";
        lugano_ch_25km_from_it = "Lugano (46.00N, 8.95E)  -  Italian-speaking Switzerland, ~25 km from Italy. Expected: Europe/Zurich. Further from the border, should be stable.";
        chiasso_ch_border_town = "Chiasso (45.83N, 9.03E)  -  Swiss town almost on the Italian border. Expected: Europe/Zurich. Very close to Europe/Rome territory.";
        badajoz_es_5km_from_pt = "Badajoz (38.88N, 6.97W)  -  Spain, ~5 km from Portugal. Expected: Europe/Madrid. Different timezone from the nearby Portuguese side.";
        elvas_pt_10km_from_es = "Elvas (38.88N, 7.16W)  -  Portugal, ~10 km from Spain. Expected: Europe/Lisbon. Mirror of Badajoz.";
        hendaye_fr_border_es = "Hendaye (43.36N, 1.77W)  -  France on the Atlantic coast at the Spanish border. Expected: Europe/Paris. ~3 km from Irun on the Spanish side.";
        irun_es_border_fr = "Irun (43.34N, 1.79W)  -  Spain on the Atlantic coast at the French border. Expected: Europe/Madrid. Mirror of Hendaye; coarse polygon data may return Europe/Paris.";
        lappeenranta_fi_30km_from_ru = "Lappeenranta (61.06N, 28.19E)  -  Finland, ~30 km from Russia. Expected: Europe/Helsinki. Different UTC offset from nearby Russia (Europe/Moscow).";
        vyborg_ru_30km_from_fi = "Vyborg (60.71N, 28.75E)  -  Russia, ~30 km from Finland. Expected: Europe/Moscow. Mirror of Lappeenranta.";
        frankfurt_oder_de_border_pl = "Frankfurt (Oder) (52.35N, 14.55E)  -  Germany on the Polish border. Expected: Europe/Berlin. Same UTC+1 offset as Poland, different TZID. A library that uses offset rather than polygon will fail.";
        slubice_pl_border_de = "Slubice (52.35N, 14.56E)  -  Poland on the German border, across the Oder river from Frankfurt. Expected: Europe/Warsaw. Mirror of Frankfurt (Oder).";
        # A3 EA centres
        tokyo_center = "Tokyo (35.68N, 139.65E)  -  capital of Japan. Expected: Asia/Tokyo.";
        osaka_center = "Osaka (34.69N, 135.50E)  -  western Japan. Expected: Asia/Tokyo. Same timezone as Tokyo.";
        sapporo_center = "Sapporo (43.06N, 141.35E)  -  northern Japan (Hokkaido). Expected: Asia/Tokyo. Tests archipelago coverage.";
        seoul_center = "Seoul (37.57N, 126.98E)  -  capital of South Korea. Expected: Asia/Seoul.";
        busan_center = "Busan (35.18N, 129.08E)  -  south-east Korea, close to Japan. Expected: Asia/Seoul.";
        beijing_center = "Beijing (39.90N, 116.41E)  -  capital of China. Expected: Asia/Shanghai. Mainland China uses a single timezone identifier.";
        shanghai_center = "Shanghai (31.23N, 121.47E)  -  eastern China. Expected: Asia/Shanghai.";
        shenzhen_center = "Shenzhen (22.54N, 114.06E)  -  mainland China, close to Hong Kong. Expected: Asia/Shanghai.";
        hong_kong_center = "Hong Kong (22.32N, 114.17E)  -  special administrative region. Expected: Asia/Hong_Kong, different TZID from Asia/Shanghai despite the same UTC+8 offset.";
        macau_center = "Macau (22.20N, 113.54E)  -  special administrative region. Expected: Asia/Macau, different TZID from Asia/Shanghai.";
        taipei_center = "Taipei (25.03N, 121.57E)  -  capital of Taiwan. Expected: Asia/Taipei.";
        kaohsiung_center = "Kaohsiung (22.63N, 120.30E)  -  southern Taiwan. Expected: Asia/Taipei.";
        ulaanbaatar_center = "Ulaanbaatar (47.89N, 106.91E)  -  capital of Mongolia. Expected: Asia/Ulaanbaatar. Useful check against nearby China and Russia.";
        vladivostok_center = "Vladivostok (43.12N, 131.89E)  -  Russian Far East. Expected: Asia/Vladivostok. Different timezone from China, Korea, and Japan.";
        # A4 EA borders
        shenzhen_cn_near_hk = "Shenzhen (22.54N, 114.06E)  -  mainland China, north side of the CN/HK administrative boundary. Expected: Asia/Shanghai. Coarse polygon data commonly bleeds into Asia/Hong_Kong here.";
        hong_kong_near_cn = "Hong Kong (22.32N, 114.17E)  -  south side of the CN/HK boundary. Expected: Asia/Hong_Kong. Mirror of shenzhen_cn_near_hk; the two points are very close.";
        zhuhai_cn_near_macau = "Zhuhai (22.27N, 113.58E)  -  mainland China adjacent to Macau. Expected: Asia/Shanghai.";
        macau_near_cn = "Macau (22.20N, 113.54E)  -  special region adjacent to Zhuhai. Expected: Asia/Macau. Mirror of Zhuhai; polygon detail determines which side of the boundary is resolved.";
        erenhot_cn_near_mn = "Erenhot (43.65N, 111.98E)  -  China close to the Mongolian border. Expected: Asia/Shanghai.";
        zamyn_uud_mn_near_cn = "Zamyn-Uud (43.72N, 111.90E)  -  Mongolia close to China. Expected: Asia/Ulaanbaatar. Mirror of Erenhot; the two towns are separated only by the border crossing.";
        suifenhe_cn_near_ru = "Suifenhe (44.42N, 131.15E)  -  China close to the Russian Far East border. Expected: Asia/Shanghai.";
        pogranichny_ru_near_cn = "Pogranichny (44.41N, 131.38E)  -  Russia close to China. Expected: Asia/Vladivostok. Mirror of Suifenhe.";
        dandong_cn_near_kp = "Dandong (40.12N, 124.40E)  -  China on the Yalu River, facing North Korea. Expected: Asia/Shanghai.";
        sinuiju_kp_near_cn = "Sinuiju (40.10N, 124.40E)  -  North Korea across the Yalu from Dandong. Expected: Asia/Pyongyang. Mirror of Dandong.";
        # B1 maritime NON_NULL
        mediterranean_between_fr_it = "Mediterranean Sea (42.8N, 7.8E), between France, Italy, and Corsica. NON_NULL mode: pass if any timezone is returned. A GPS tracker at sea should get a nearest-land timezone, not null.";
        adriatic_between_it_hr = "Adriatic Sea (43.2N, 14.0E), off the coast of Italy and Croatia. NON_NULL: any non-null result is a pass.";
        english_channel_mid = "English Channel (50.2N, 1.5W), between France and the UK. NON_NULL: both Europe/Paris and Europe/London are acceptable.";
        north_sea_mid = "North Sea (56.0N, 3.0E), between the UK, Norway, Denmark, and the Netherlands. NON_NULL: any non-null result accepted.";
        baltic_sea_mid = "Baltic Sea (58.0N, 20.0E), surrounded by several European timezone zones. NON_NULL.";
        east_china_sea_mid = "East China Sea (30.0N, 126.0E), between China, Japan, and Korea. NON_NULL.";
        sea_of_japan_mid = "Sea of Japan (39.0N, 135.0E), between Japan, Korea, and Russia. NON_NULL.";
        pacific_east_of_japan = "Pacific Ocean (35.0N, 150.0E), east of Japan. NON_NULL. Longitude 150 is outside the eu-ea bounding box (max lon 145), so timeshape-eu-ea skips this case (SKIP_OUT_OF_REGION).";
        south_china_sea_mid = "South China Sea (15.0N, 115.0E). NON_NULL. Latitude 15 is outside the eu-ea bounding box (min lat 20), so timeshape-eu-ea skips this case (SKIP_OUT_OF_REGION).";
        # B2 islands
        jersey_island = "Jersey (49.21N, 2.13W)  -  British Crown dependency. Expected: Europe/Jersey. Many libraries return Europe/London because they use UK country-level data; Jersey has its own IANA TZID.";
        guernsey_island = "Guernsey (49.45N, 2.58W)  -  British Crown dependency. Expected: Europe/Guernsey.";
        isle_of_man = "Isle of Man (54.24N, 4.55W)  -  British Crown dependency. Expected: Europe/Isle_of_Man.";
        okinawa_jp = "Okinawa (26.21N, 127.68E)  -  Japanese island far from the main archipelago. Expected: Asia/Tokyo. Tests that remote Japanese island coverage is correct.";
        jeju_kr = "Jeju (33.50N, 126.53E)  -  South Korean island. Expected: Asia/Seoul.";
        kinmen_tw_near_cn = "Kinmen (24.43N, 118.32E)  -  Taiwanese island ~5 km from mainland China. Expected: Asia/Taipei. Coarse polygon data commonly returns Asia/Shanghai because the island is geographically inside the Chinese coastline.";
        # B3 near-border INFO_ONLY
        italy_switzerland_exactish_border = "45.84N, 9.03E  -  on or very close to the IT/CH border. Result logged, not scored: simplified polygon data can legitimately place this point in either Europe/Rome or Europe/Zurich.";
        spain_portugal_exactish_border = "38.88N, 7.03W  -  on or very close to the ES/PT border. Result logged, not scored.";
        france_spain_exactish_border = "43.34N, 1.78W  -  on the FR/ES border near Hendaye/Irun. Result logged, not scored.";
        china_hongkong_exactish_border = "22.53N, 114.11E  -  near the CN/HK administrative boundary. Result logged, not scored.";
        china_mongolia_exactish_border = "43.68N, 111.95E  -  near the CN/MN border. Result logged, not scored.";
    }
    if ($Culture -eq "en") { return $en }
    # fr and it: reuse English descriptions (tooltip text, correctness matters more than language)
    return $en
}

function Get-ReportCss {
    return @'
:root { color-scheme: light; --bg: #f6f7f9; --panel: #ffffff; --text: #17202a; --muted: #5b6675; --border: #d7dde5; --header: #233142; --header-text: #ffffff; --stripe: #f1f4f8; --accent: #1f7a8c; --ok-bg: #d9f2e3; --ok-text: #126334; --ko-bg: #fde2e1; --ko-text: #9d1c18; --warn-bg: #fff1cc; --warn-text: #7a5200; --null-bg: #e6e7fb; --null-text: #37357a; --skip-bg: #e8eaee; --skip-text: #555f6d; }
* { box-sizing: border-box; } body { margin: 0; background: var(--bg); color: var(--text); font-family: "Segoe UI", system-ui, -apple-system, BlinkMacSystemFont, sans-serif; line-height: 1.45; }
header { background: var(--header); color: var(--header-text); padding: 32px max(24px, calc((100vw - 1180px) / 2)); } main { max-width: 1180px; margin: 0 auto; padding: 24px; }
h1, h2, h3 { margin: 0; } h1 { font-size: 31px; line-height: 1.15; } h2 { margin-top: 28px; font-size: 21px; } h3 { margin-top: 22px; font-size: 17px; }
p { color: var(--muted); max-width: 920px; } a { color: var(--accent); font-weight: 600; } .nav { display: flex; gap: 12px; flex-wrap: wrap; margin-top: 16px; }
.meta { display: flex; flex-wrap: wrap; gap: 10px; margin-top: 18px; } .pill { border: 1px solid rgba(255,255,255,.26); border-radius: 999px; padding: 6px 10px; color: #edf5fb; font-size: 13px; }
.panel { background: var(--panel); border: 1px solid var(--border); border-radius: 8px; padding: 18px; margin-top: 18px; box-shadow: 0 1px 2px rgba(15, 23, 42, .05); }
.table-wrap { overflow: auto; border: 1px solid var(--border); border-radius: 8px; background: var(--panel); } table { width: 100%; border-collapse: separate; border-spacing: 0; font-size: 13px; }
th, td { padding: 8px 10px; border-bottom: 1px solid var(--border); border-right: 1px solid var(--border); vertical-align: top; white-space: nowrap; } th:last-child, td:last-child { border-right: 0; } tr:last-child td { border-bottom: 0; }
thead th { position: sticky; top: 0; z-index: 1; background: #e8eef5; color: #1f2d3d; text-align: left; cursor: help; } tbody tr:nth-child(even) td { background: var(--stripe); }
td.num { text-align: right; font-variant-numeric: tabular-nums; } code { font-family: Consolas, "SFMono-Regular", Menlo, monospace; background: #eef2f6; border-radius: 4px; padding: 1px 4px; }
.ranked-cell { font-weight: 650; color: #142016; }
.legend { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; margin: 10px 0 14px; color: var(--muted); font-size: 13px; }
.legend-chip { display: inline-block; width: 34px; height: 12px; border-radius: 999px; border: 1px solid rgba(23,32,42,.12); vertical-align: -1px; }
.legend-good { background: hsl(130, 68%, 82%); } .legend-bad { background: hsl(0, 68%, 82%); }
.status { display: inline-block; max-width: 280px; overflow: hidden; text-overflow: ellipsis; border-radius: 999px; padding: 2px 7px; font-size: 12px; font-weight: 600; }
.status-ok { background: var(--ok-bg); color: var(--ok-text); } .status-ko { background: var(--ko-bg); color: var(--ko-text); } .status-null { background: var(--null-bg); color: var(--null-text); } .status-skip { background: var(--skip-bg); color: var(--skip-text); } .status-info { background: #f0f4f8; color: #4a5568; }
.doc-table td:nth-child(1), .doc-table td:nth-child(2) { white-space: nowrap; } .doc-table td:nth-child(3) { white-space: normal; min-width: 360px; }
@media (max-width: 720px) { header { padding: 24px 18px; } main { padding: 18px; } h1 { font-size: 25px; } th, td { padding: 7px 8px; } }
'@
}

function Write-ReportShell {
    param([System.Text.StringBuilder]$Html, [hashtable]$Text, [string]$Title, [string]$Subtitle, [string]$OtherPath, [string]$OtherLabel, [int]$RowCount)
    $generatedAt = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss zzz", [System.Globalization.CultureInfo]::InvariantCulture)
    [void]$Html.AppendLine("<!doctype html><html lang=""$(HtmlEncode $Text.Lang)""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width, initial-scale=1""><title>$(HtmlEncode $Title)</title><style>$(Get-ReportCss)</style></head><body>")
    [void]$Html.AppendLine("<header><h1>$(HtmlEncode $Title)</h1><p>$(HtmlEncode $Subtitle)</p><div class=""nav""><a href=""$(HtmlEncode $OtherPath)"">$(HtmlEncode $OtherLabel)</a></div><div class=""meta""><span class=""pill"">$(HtmlEncode $Text.Generated): $(HtmlEncode $generatedAt)</span><span class=""pill"">$RowCount $(HtmlEncode $Text.Rows)</span><span class=""pill"">$(HtmlEncode $Text.Source): benchmark-results.csv</span></div></header><main>")
}

function Write-HtmlReport {
    param(
        [ValidateSet("en", "fr", "it")]
        [string]$Culture,
        [object[]]$CsvRows,
        [string[]]$CsvColumns,
        [string]$OutputPath
    )

    $t = Get-LocalizedReportText $Culture
    $docs = Get-ReadableColumnDocs $Culture
    $precisionFile = "benchmark-results.$Culture.precision.html"
    $displayColumns = @(
        "strategy", "version",
        "net_private_mb", "peak_private_memory_mb", "heap_delta_mb", "jol_mb",
        "init_s",
        "warm_p99_ms", "warm_p50_ms", "cold_avg_ms", "lookup_total_ms"
    )
    $sortedCsvRows = @($CsvRows | Sort-Object `
        @{ Expression = { Get-SortNumber -Value $_.net_private_mb }; Ascending = $true },
        @{ Expression = { Get-SortNumber -Value $_.peak_private_memory_mb }; Ascending = $true },
        @{ Expression = { Get-SortNumber -Value $_.heap_delta_mb }; Ascending = $true },
        @{ Expression = { Get-SortNumber -Value $_.warm_p99_us }; Ascending = $true },
        @{ Expression = { $_.strategy }; Ascending = $true },
        @{ Expression = { $_.version }; Ascending = $true }
    )
    $tableRows = @()
    $rowIndex = 0
    foreach ($row in $sortedCsvRows) {
        $rowIndex++
        $values = [ordered]@{
            strategy = $row.strategy; version = $row.version; net_private_mb = $row.net_private_mb; peak_private_memory_mb = $row.peak_private_memory_mb;
            heap_delta_mb = $row.heap_delta_mb; jol_mb = $row.jol_mb; init_s = Format-Seconds $row.init_ms 1000.0;
            warm_p99_ms = Format-Milliseconds $row.warm_p99_us 1000.0; warm_p50_ms = Format-Milliseconds $row.warm_p50_us 1000.0;
            cold_avg_ms = Format-Milliseconds $row.cold_avg_us 1000.0; lookup_total_ms = Format-Milliseconds $row.lookup_total_ms 1.0
        }
        $tableRows += [pscustomobject]@{ Index = $rowIndex; Values = $values }
    }
    $metricDirections = @{
        net_private_mb = $true; peak_private_memory_mb = $true; heap_delta_mb = $true; jol_mb = $true;
        init_s = $true; warm_p99_ms = $true; warm_p50_ms = $true; cold_avg_ms = $true; lookup_total_ms = $true
    }
    $rankStyles = Get-RankedStyleMaps -TableRows $tableRows -Directions $metricDirections -NeutralZeroColumns @("jol_mb")
    $html = New-Object System.Text.StringBuilder
    Write-ReportShell -Html $html -Text $t -Title $t.Title -Subtitle $t.Subtitle -OtherPath $precisionFile -OtherLabel $t.PrecisionLink -RowCount @($CsvRows).Count
    [void]$html.AppendLine("<section class=""panel""><h2>$(HtmlEncode $t.ConditionsTitle)</h2><p>$(HtmlEncode $t.BenchmarkContext)</p></section>")
    [void]$html.AppendLine("<section class=""panel""><h2>$(HtmlEncode $t.TableTitle)</h2><p>$(HtmlEncode $t.Intro)</p><p>$(HtmlEncode $t.ReadMemory)</p><p>$(HtmlEncode $t.ReadLatency)</p><div class=""legend""><span class=""legend-chip legend-good""></span><span>$(HtmlEncode $t.ColorLegend)</span><span class=""legend-chip legend-bad""></span></div><div class=""table-wrap""><table><thead><tr>")
    foreach ($col in $displayColumns) { [void]$html.AppendLine("<th title=""$(HtmlEncode $docs[$col])""><code>$(HtmlEncode $col)</code></th>") }
    [void]$html.AppendLine("</tr></thead><tbody>")
    foreach ($tableRow in $tableRows) {
        $values = $tableRow.Values
        [void]$html.AppendLine("<tr>")
        foreach ($col in $displayColumns) {
            $isNumeric = $col -notin @("strategy", "version")
            $style = $rankStyles["$($tableRow.Index)|$col"]
            $attrs = Get-TdAttributes -IsNumeric $isNumeric -Style $style
            [void]$html.AppendLine("<td$attrs>$(HtmlEncode $values[$col])</td>")
        }
        [void]$html.AppendLine("</tr>")
    }
    [void]$html.AppendLine("</tbody></table></div><h3>$(HtmlEncode $t.DocsTitle)</h3><div class=""table-wrap""><table class=""doc-table""><thead><tr><th>$(HtmlEncode $t.Column)</th><th>$(HtmlEncode $t.Meaning)</th></tr></thead><tbody>")
    foreach ($col in $displayColumns) { [void]$html.AppendLine("<tr><td><code>$(HtmlEncode $col)</code></td><td>$(HtmlEncode $docs[$col])</td></tr>") }
    [void]$html.AppendLine("</tbody></table></div></section></main></body></html>")
    $html.ToString() | Set-Content -LiteralPath $OutputPath -Encoding UTF8
}

function Write-PrecisionHtmlReport {
    param(
        [ValidateSet("en", "fr", "it")]
        [string]$Culture,
        [object[]]$CsvRows,
        [string]$OutputPath
    )

    $t = Get-LocalizedReportText $Culture
    $docs = Get-ReadableColumnDocs $Culture
    $caseDocs = Get-CaseDocs $Culture
    $metricsFile = "benchmark-results.$Culture.html"
    $setASummaryCols = @(
        "strategy", "version", "normal_accuracy_pct", "normal_total", "normal_success", "normal_failed"
    )
    $setBSummaryCols = @(
        "strategy", "version", "edge_accuracy_pct", "edge_total", "edge_success", "edge_failure"
    )
    $sortedCsvRows = @($CsvRows | Sort-Object `
        @{ Expression = { Get-SortNumber -Value $_.normal_accuracy_pct -MissingLow }; Descending = $true },
        @{ Expression = { Get-SortNumber -Value $_.normal_success -MissingLow }; Descending = $true },
        @{ Expression = { (Get-SortNumber -Value $_.normal_total) - (Get-SortNumber -Value $_.normal_success) }; Ascending = $true },
        @{ Expression = { $_.strategy }; Ascending = $true },
        @{ Expression = { $_.version }; Ascending = $true }
    )
    $setATableRows = @()
    $setBTableRows = @()
    $rowIndex = 0
    foreach ($row in $sortedCsvRows) {
        $rowIndex++
        $aValues = [ordered]@{}
        foreach ($col in $setASummaryCols) {
            if ($col -eq "normal_failed") {
                $aValues[$col] = ((Get-SortNumber -Value $row.normal_total) - (Get-SortNumber -Value $row.normal_success)).ToString("0", [System.Globalization.CultureInfo]::InvariantCulture)
            } else {
                $aValues[$col] = $row.PSObject.Properties[$col].Value
            }
        }
        $bValues = [ordered]@{}
        foreach ($col in $setBSummaryCols) { $bValues[$col] = $row.PSObject.Properties[$col].Value }
        $setATableRows += [pscustomobject]@{ Index = $rowIndex; Values = $aValues }
        $setBTableRows += [pscustomobject]@{ Index = $rowIndex; Values = $bValues }
    }
    $setAStyles = Get-RankedStyleMaps -TableRows $setATableRows -Directions @{ normal_accuracy_pct = $false; normal_success = $false; normal_failed = $true }
    $setBStyles = Get-RankedStyleMaps -TableRows $setBTableRows -Directions @{ edge_accuracy_pct = $false; edge_success = $false; edge_failure = $true }
    $groups = @(
        @{ TitleKey = "EuCentersTitle";  Title = $t.EuCentersTitle;  Columns = @("paris_center","milan_center","rome_center","berlin_center","warsaw_center","london_center","dublin_center","madrid_center","lisbon_center","athens_center","helsinki_center","moscow_center","zurich_center","vienna_center","prague_center","budapest_center","bucharest_center") },
        @{ TitleKey = "EuBordersTitle";  Title = $t.EuBordersTitle;  Columns = @("como_it_5km_from_ch","varese_it_15km_from_ch","mendrisio_ch_10km_from_it","lugano_ch_25km_from_it","chiasso_ch_border_town","badajoz_es_5km_from_pt","elvas_pt_10km_from_es","hendaye_fr_border_es","irun_es_border_fr","lappeenranta_fi_30km_from_ru","vyborg_ru_30km_from_fi","frankfurt_oder_de_border_pl","slubice_pl_border_de") },
        @{ TitleKey = "EaCentersTitle";  Title = $t.EaCentersTitle;  Columns = @("tokyo_center","osaka_center","sapporo_center","seoul_center","busan_center","beijing_center","shanghai_center","shenzhen_center","hong_kong_center","macau_center","taipei_center","kaohsiung_center","ulaanbaatar_center","vladivostok_center") },
        @{ TitleKey = "EaBordersTitle";  Title = $t.EaBordersTitle;  Columns = @("shenzhen_cn_near_hk","hong_kong_near_cn","zhuhai_cn_near_macau","macau_near_cn","erenhot_cn_near_mn","zamyn_uud_mn_near_cn","suifenhe_cn_near_ru","pogranichny_ru_near_cn","dandong_cn_near_kp","sinuiju_kp_near_cn") },
        @{ TitleKey = "MaritimeTitle";   Title = $t.MaritimeTitle;   Columns = @("mediterranean_between_fr_it","adriatic_between_it_hr","english_channel_mid","north_sea_mid","baltic_sea_mid","east_china_sea_mid","sea_of_japan_mid","pacific_east_of_japan","south_china_sea_mid") },
        @{ TitleKey = "IslandsTitle";    Title = $t.IslandsTitle;    Columns = @("jersey_island","guernsey_island","isle_of_man","okinawa_jp","jeju_kr","kinmen_tw_near_cn") },
        @{ TitleKey = "NearBorderTitle"; Title = $t.NearBorderTitle; Columns = @("italy_switzerland_exactish_border","spain_portugal_exactish_border","france_spain_exactish_border","china_hongkong_exactish_border","china_mongolia_exactish_border") }
    )
    $html = New-Object System.Text.StringBuilder
    Write-ReportShell -Html $html -Text $t -Title $t.PrecisionTitle -Subtitle $t.PrecisionSubtitle -OtherPath $metricsFile -OtherLabel $t.MetricsLink -RowCount @($CsvRows).Count
    [void]$html.AppendLine("<section class=""panel""><h2>$(HtmlEncode $t.AccuracySummary)</h2><p>$(HtmlEncode $t.PrecisionIntro)</p><div class=""legend""><span class=""legend-chip legend-good""></span><span>$(HtmlEncode $t.ColorLegend)</span><span class=""legend-chip legend-bad""></span></div><div class=""table-wrap""><table><thead><tr>")
    foreach ($col in $setASummaryCols) { [void]$html.AppendLine("<th title=""$(HtmlEncode $docs[$col])""><code>$(HtmlEncode $col)</code></th>") }
    [void]$html.AppendLine("</tr></thead><tbody>")
    foreach ($tableRow in $setATableRows) {
        [void]$html.AppendLine("<tr>")
        foreach ($col in $setASummaryCols) {
            $isNumeric = $col -notin @("strategy", "version")
            $style = $setAStyles["$($tableRow.Index)|$col"]
            $attrs = Get-TdAttributes -IsNumeric $isNumeric -Style $style
            [void]$html.AppendLine("<td$attrs>$(HtmlEncode $tableRow.Values[$col])</td>")
        }
        [void]$html.AppendLine("</tr>")
    }
    [void]$html.AppendLine("</tbody></table></div></section>")

    $setAGroups = @("EuCentersTitle", "EuBordersTitle", "EaCentersTitle", "EaBordersTitle")
    $setBGroups = @("MaritimeTitle", "IslandsTitle", "NearBorderTitle")
    $setAHeaderWritten = $false
    $setBHeaderWritten = $false

    foreach ($group in $groups) {
        $isSetA = $setAGroups -contains $group.TitleKey
        $isSetB = $setBGroups -contains $group.TitleKey
        if ($isSetA -and -not $setAHeaderWritten) {
            [void]$html.AppendLine("<section class=""panel""><h2>SET A  -  precision_normal</h2><p>$(HtmlEncode $t.SetADesc)</p></section>")
            $setAHeaderWritten = $true
        }
        if ($isSetB -and -not $setBHeaderWritten) {
            [void]$html.AppendLine("<section class=""panel""><h2>$(HtmlEncode $t.SetBSummaryTitle)</h2><p>$(HtmlEncode $t.SetBDesc)</p><div class=""legend""><span class=""legend-chip legend-good""></span><span>$(HtmlEncode $t.ColorLegend)</span><span class=""legend-chip legend-bad""></span></div><div class=""table-wrap""><table><thead><tr>")
            foreach ($col in $setBSummaryCols) { [void]$html.AppendLine("<th title=""$(HtmlEncode $docs[$col])""><code>$(HtmlEncode $col)</code></th>") }
            [void]$html.AppendLine("</tr></thead><tbody>")
            foreach ($tableRow in $setBTableRows) {
                [void]$html.AppendLine("<tr>")
                foreach ($col in $setBSummaryCols) {
                    $isNumeric = $col -notin @("strategy", "version")
                    $style = $setBStyles["$($tableRow.Index)|$col"]
                    $attrs = Get-TdAttributes -IsNumeric $isNumeric -Style $style
                    [void]$html.AppendLine("<td$attrs>$(HtmlEncode $tableRow.Values[$col])</td>")
                }
                [void]$html.AppendLine("</tr>")
            }
            [void]$html.AppendLine("</tbody></table></div></section>")
            $setBHeaderWritten = $true
        }
        [void]$html.AppendLine("<section class=""panel""><h2>$(HtmlEncode $group.Title)</h2><div class=""table-wrap""><table><thead><tr><th><code>strategy</code></th><th><code>version</code></th>")
        foreach ($caseCol in $group.Columns) { [void]$html.AppendLine("<th title=""$(HtmlEncode $caseDocs[$caseCol])""><code>$(HtmlEncode $caseCol)</code></th>") }
        [void]$html.AppendLine("</tr></thead><tbody>")
        foreach ($row in $sortedCsvRows) {
            [void]$html.AppendLine("<tr><td>$(HtmlEncode $row.strategy)</td><td>$(HtmlEncode $row.version)</td>")
            foreach ($caseCol in $group.Columns) {
                $value = [string]$row.PSObject.Properties[$caseCol].Value
                $statusClass = Get-StatusClass $value
                [void]$html.AppendLine("<td><span class=""status $statusClass"" title=""$(HtmlEncode $value)"">$(HtmlEncode $value)</span></td>")
            }
            [void]$html.AppendLine("</tr>")
        }
        [void]$html.AppendLine("</tbody></table></div></section>")
    }

    [void]$html.AppendLine("<section class=""panel""><h2>$(HtmlEncode $t.StatusTitle)</h2><div class=""table-wrap""><table class=""doc-table""><thead><tr><th>$(HtmlEncode $t.Status)</th><th>$(HtmlEncode $t.Meaning)</th></tr></thead><tbody>")
    foreach ($doc in $statusDocumentation) {
        $meaning = $doc.PSObject.Properties[$Culture].Value
        $statusClass = Get-StatusClass $doc.Status
        [void]$html.AppendLine("<tr><td><span class=""status $statusClass"">$(HtmlEncode $doc.Status)</span></td><td>$(HtmlEncode $meaning)</td></tr>")
    }
    [void]$html.AppendLine("</tbody></table></div></section></main></body></html>")
    $html.ToString() | Set-Content -LiteralPath $OutputPath -Encoding UTF8
}

# CPU affinity mask: skip CPU 0 (handles IRQs on Windows), use CPUs 1..BenchmarkCpuCount
# e.g. BenchmarkCpuCount=2 â†’ mask=0b0110=0x06 (CPUs 1 and 2)
$maxCores = [System.Environment]::ProcessorCount
if ($BenchmarkCpuCount -ge $maxCores) {
    Write-Warning "BenchmarkCpuCount=$BenchmarkCpuCount >= machine cores=$maxCores. Affinity not applied."
    $cpuAffinityMask = [IntPtr]::Zero
} else {
    $cpuAffinityMask = [IntPtr]::new(((1L -shl $BenchmarkCpuCount) - 1L) -shl 1)
}

$javaCommand = Resolve-ProjectCommand "java" @(".tools\jdk-11\bin\java.exe")
$mvnCommand  = Resolve-ProjectCommand "mvn"  @(".tools\apache-maven-3.9.9\bin\mvn.cmd")

$localJavaHome = Join-Path $PSScriptRoot ".tools\jdk-11"
if (Test-Path (Join-Path $localJavaHome "bin\java.exe")) {
    $env:JAVA_HOME = (Resolve-Path $localJavaHome).Path
    $env:Path = (Join-Path $env:JAVA_HOME "bin") + [System.IO.Path]::PathSeparator + $env:Path
}

Write-Host "Using java : $javaCommand"
Write-Host "Using maven: $mvnCommand"
$affinityDisplay = if ($cpuAffinityMask -ne [IntPtr]::Zero) { "0x$([string]::Format('{0:X}', $cpuAffinityMask.ToInt64()))" } else { "none" }
Write-Host "CPU isolation: $BenchmarkCpuCount core(s), affinity=$affinityDisplay, ActiveProcessorCount=$BenchmarkCpuCount, priority=AboveNormal"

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

# Common classpath (no library JARs â€” those are swapped per version)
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
    # SET A  -  precision_normal scores
    "normal_total", "normal_success", "normal_failure", "normal_null", "normal_skipped", "normal_accuracy_pct",
    # SET B  -  edge_capability scores
    "edge_total", "edge_success", "edge_failure", "edge_skipped", "edge_accuracy_pct",
    # SET B  -  info_only (not scored)
    "info_only_total", "info_only_non_null", "info_only_null", "info_only_skipped",
    # SET A / A1  -  EU centres
    "paris_center", "milan_center", "rome_center", "berlin_center",
    "warsaw_center", "london_center", "dublin_center", "madrid_center",
    "lisbon_center", "athens_center", "helsinki_center", "moscow_center",
    "zurich_center", "vienna_center", "prague_center", "budapest_center", "bucharest_center",
    # SET A / A2  -  EU borders
    "como_it_5km_from_ch", "varese_it_15km_from_ch",
    "mendrisio_ch_10km_from_it", "lugano_ch_25km_from_it", "chiasso_ch_border_town",
    "badajoz_es_5km_from_pt", "elvas_pt_10km_from_es",
    "hendaye_fr_border_es", "irun_es_border_fr",
    "lappeenranta_fi_30km_from_ru", "vyborg_ru_30km_from_fi",
    "frankfurt_oder_de_border_pl", "slubice_pl_border_de",
    # SET A / A3  -  EA centres
    "tokyo_center", "osaka_center", "sapporo_center",
    "seoul_center", "busan_center",
    "beijing_center", "shanghai_center", "shenzhen_center",
    "hong_kong_center", "macau_center",
    "taipei_center", "kaohsiung_center",
    "ulaanbaatar_center", "vladivostok_center",
    # SET A / A4  -  EA borders
    "shenzhen_cn_near_hk", "hong_kong_near_cn",
    "zhuhai_cn_near_macau", "macau_near_cn",
    "erenhot_cn_near_mn", "zamyn_uud_mn_near_cn",
    "suifenhe_cn_near_ru", "pogranichny_ru_near_cn",
    "dandong_cn_near_kp", "sinuiju_kp_near_cn",
    # SET B / B1  -  maritime NON_NULL
    "mediterranean_between_fr_it", "adriatic_between_it_hr",
    "english_channel_mid", "north_sea_mid", "baltic_sea_mid",
    "east_china_sea_mid", "sea_of_japan_mid",
    "pacific_east_of_japan", "south_china_sea_mid",
    # SET B / B2  -  small islands EXACT
    "jersey_island", "guernsey_island", "isle_of_man",
    "okinawa_jp", "jeju_kr", "kinmen_tw_near_cn",
    # SET B / B3  -  near-border INFO_ONLY
    "italy_switzerland_exactish_border", "spain_portugal_exactish_border",
    "france_spain_exactish_border", "china_hongkong_exactish_border",
    "china_mongolia_exactish_border"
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

$csvRows = @(Import-Csv -LiteralPath $csvPath)
foreach ($culture in @("en", "fr", "it")) {
    $htmlPath = Join-Path $PWD "benchmark-results.$culture.html"
    Write-HtmlReport -Culture $culture -CsvRows $csvRows -CsvColumns $csvColumns -OutputPath $htmlPath
    Write-Host "HTML written to $htmlPath"

    $precisionHtmlPath = Join-Path $PWD "benchmark-results.$culture.precision.html"
    Write-PrecisionHtmlReport -Culture $culture -CsvRows $csvRows -OutputPath $precisionHtmlPath
    Write-Host "HTML written to $precisionHtmlPath"
}

# Summary table
Write-Host ""
Write-Host "Summary:"
$fmt = "{0,-42} {1,8} {2,10} {3,10} {4,10} {5,9} {6,12} {7,8}"
Write-Host ($fmt -f "strategy@version", "init_ms", "cold_us", "warm_p50", "warm_p99", "normal_%", "net_priv_mb", "n_skip")
Write-Host ("-" * 115)
foreach ($result in $results) {
    $j = $result.Java
    Write-Host ($fmt -f $result.Label, $j["init_ms"], $j["cold_avg_us"],
        $j["warm_p50_us"], $j["warm_p99_us"], $j["normal_accuracy_pct"],
        $result.NetPrivateMb, $j["normal_skipped"])
}

Write-Host ""
Write-Host "CSV written to $csvPath"
