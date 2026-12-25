#requires -Version 3.0

param(
    [string]$ManifestPath
)

$root = Split-Path -Parent $PSScriptRoot

if (-not $ManifestPath) {
    $ManifestPath = Join-Path $root 'tests\manifest.csv'
}

$exe = Join-Path $root 'btl.exe'
$testsDir = Split-Path -Parent $ManifestPath

if (-not (Test-Path -LiteralPath $exe)) {
    Write-Host "btl.exe not found. Build it first." -ForegroundColor Red
    exit 2
}

if (-not (Test-Path -LiteralPath $ManifestPath)) {
    Write-Host "Manifest not found: $ManifestPath" -ForegroundColor Red
    exit 2
}

$rows = Import-Csv -LiteralPath $ManifestPath

$results = foreach ($row in $rows) {
    $testFile = Join-Path $testsDir $row.File
    $expected = if ($row.Expected) { $row.Expected.Trim() } else { '' }
    $expectedPhase = if ($row.ErrorPhase) { $row.ErrorPhase.Trim() } else { '-' }

    if (-not (Test-Path -LiteralPath $testFile)) {
        [pscustomobject]@{
            Test          = $row.File
            Expected      = $expected
            ExpectedPhase = $expectedPhase
            Actual        = 'missing'
            ActualPhase   = 'missing'
            Result        = 'MISSING'
        }
        continue
    }

    $rawOutput = & $exe $testFile 2>&1
    $exitCode = $LASTEXITCODE
    $output = ($rawOutput | ForEach-Object { $_.ToString() }) -join "`n"

    $actual = if ($exitCode -eq 0) { 'accept' } else { 'reject' }

    if ($exitCode -eq 0) {
        $actualPhase = '-'
    } elseif ($output -match 'Lexical error at line') {
        $actualPhase = 'lexical'
    } elseif ($output -match 'Syntax error at line') {
        $actualPhase = 'syntax'
    } elseif ($output -match 'Semantic error at line') {
        $actualPhase = 'semantic'
    } else {
        $actualPhase = 'unknown'
    }

    $result = if (($expected -eq $actual) -and ($expectedPhase -eq $actualPhase)) {
        'OK'
    } else {
        'MISMATCH'
    }

    [pscustomobject]@{
        Test          = $row.File
        Expected      = $expected
        ExpectedPhase = $expectedPhase
        Actual        = $actual
        ActualPhase   = $actualPhase
        Result        = $result
    }
}

$mismatch = @($results | Where-Object { $_.Result -ne 'OK' })

$results | Format-Table -AutoSize | Out-String | Write-Output
Write-Output "Total: $($results.Count), mismatches: $($mismatch.Count)"

if ($mismatch.Count -gt 0) {
    exit 1
}
