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

$rows = @(Import-Csv -LiteralPath $ManifestPath -ErrorAction Stop)

if ($rows.Count -eq 0) {
    Write-Host "No test cases found in manifest." -ForegroundColor Red
    exit 2
}

$results = foreach ($row in $rows) {
    $testFile = Join-Path $testsDir $row.File
    $expected = if ($row.Expected) { $row.Expected.Trim() } else { '' }
    $expectedPhase = if ($row.ErrorPhase) { $row.ErrorPhase.Trim() } else { '-' }
    $expectedLine = if ($row.ExpectedLine) { $row.ExpectedLine.Trim() } else { '' }
    $expectedText = if ($row.ExpectedText) { $row.ExpectedText.Trim() } else { '' }
    $expectedLineDisplay = if ($expectedLine) { $expectedLine } else { '-' }
    $expectedTextDisplay = if ($expectedText) { $expectedText } else { '-' }

    if (-not (Test-Path -LiteralPath $testFile)) {
        [pscustomobject]@{
            Test          = $row.File
            Expected      = $expected
            ExpectedPhase = $expectedPhase
            ExpectedLine  = $expectedLineDisplay
            ExpectedText  = $expectedTextDisplay
            Actual        = 'missing'
            ActualPhase   = 'missing'
            ActualLine    = '-'
            Result        = 'MISSING'
        }
        continue
    }

    $rawOutput = & $exe $testFile 2>&1
    $exitCode = $LASTEXITCODE
    $output = ($rawOutput | ForEach-Object { $_.ToString() }) -join "`n"

    $actual = ''
    $actualPhase = '-'
    $actualLine = ''
    $actualText = ''

    if ($exitCode -eq 0) {
        $actual = 'accept'
    }
    elseif ($exitCode -eq 1) {
        $actual = 'reject'

        if ($output -match '(?m)^(Lexical|Syntax|Semantic) error at line (\d+): (.+)$') {
            $actualPhase = $Matches[1].ToLower()
            $actualLine = $Matches[2]
            $actualText = $Matches[3]
        }
        else {
            $actualPhase = 'unknown'
        }
    }
    else {
        $actual = 'runtime-error'
        $actualPhase = 'unknown'
    }

    $actualLineDisplay = if ($actualLine) { $actualLine } else { '-' }

    $result = 'OK'

    if ($expected -ne $actual) {
        $result = 'MISMATCH'
    }
    if ($expectedPhase -ne $actualPhase) {
        $result = 'MISMATCH'
    }
    if ($expectedLine -and ($expectedLine -ne $actualLine)) {
        $result = 'MISMATCH'
    }
    if ($expectedText -and (-not $actualText.Contains($expectedText))) {
        $result = 'MISMATCH'
    }

    $diagnosticCount = [regex]::Matches(
        $output,
        '(?m)^(Lexical|Syntax|Semantic) error at line \d+: .+$'
    ).Count
    $hasSuccess = $output -match 'Compilation successful\.'
    $hasFailure = $output -match 'Compilation failed\.'

    if ($expected -eq 'accept') {
        if (-not $hasSuccess -or $hasFailure -or $diagnosticCount -ne 0) {
            $result = 'MISMATCH'
        }
    }
    elseif ($expected -eq 'reject') {
        if (-not $hasFailure -or $hasSuccess -or $diagnosticCount -ne 1) {
            $result = 'MISMATCH'
        }

        if ($expectedPhase -and $expectedPhase -ne '-') {
            $summary = [regex]::Match(
                $output,
                'Compilation failed\. \(lexical: (\d+), syntax: (\d+), semantic: (\d+)\)'
            )
            if (-not $summary.Success) {
                $result = 'MISMATCH'
            }
            else {
                $countByPhase = @{
                    lexical  = [int]$summary.Groups[1].Value
                    syntax   = [int]$summary.Groups[2].Value
                    semantic = [int]$summary.Groups[3].Value
                }
                foreach ($phase in @('lexical', 'syntax', 'semantic')) {
                    $expectedCount = if ($expectedPhase -eq $phase) { 1 } else { 0 }
                    if ($countByPhase[$phase] -ne $expectedCount) {
                        $result = 'MISMATCH'
                    }
                }
            }
        }
    }

    [pscustomobject]@{
        Test          = $row.File
        Expected      = $expected
        ExpectedPhase = $expectedPhase
        ExpectedLine  = $expectedLineDisplay
        ExpectedText  = $expectedTextDisplay
        Actual        = $actual
        ActualPhase   = $actualPhase
        ActualLine    = $actualLineDisplay
        Result        = $result
    }
}

$mismatch = @($results | Where-Object { $_.Result -ne 'OK' })

$results | Format-Table -AutoSize | Out-String -Width 300 | Write-Output
Write-Output "Total: $($results.Count), mismatches: $($mismatch.Count)"

if ($mismatch.Count -gt 0) {
    Write-Output "Mismatch details:"
    $mismatch |
        Format-List Test, Expected, ExpectedPhase, ExpectedLine, ExpectedText, Actual, ActualPhase, ActualLine, Result |
        Out-String -Width 300 |
        Write-Output
    exit 1
}
