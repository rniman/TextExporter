# Exercise the actual Python CLI with temporary outputs and no modal dialogs.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'TextExporter.ps1')

function Show-AtlasPreview($result) {
    if (-not (Test-Path -LiteralPath $result.atlas) -or $result.entry_count -ne 3) { throw 'Incomplete preview' }
    $script:outcome = 'preview'
    if ($script:generateFromPreview) { return [Windows.Forms.DialogResult]::OK }
    return [Windows.Forms.DialogResult]::Cancel
}
function Show-ExportResult($result, $directory, $count) {
    if (-not (Test-Path -LiteralPath $result.json) -or $count -ne 1) { throw 'Incomplete export' }
    $script:outcome = 'generated'
}
function Show-AtlasError($message, $title) { $script:outcome = $title; $script:details = $message }
function Confirm-AtlasWarnings($warnings) {
    if ($script:rejectWarnings) { $script:outcome = 'declined'; return $false }
    return $true
}

function Test-AtlasShortcut([string]$shortcut, [string]$expected) {
    $script:outcome = ''
    $script:details = ''
    Invoke-EditorShortcut ([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]$shortcut))
    $job = $script:atlasJob
    if (-not $job -or -not $progressBar.Visible -or $generateButton.Enabled) { throw "Job did not start: $script:details" }
    Start-AtlasJob
    if ($script:atlasJob -ne $job) { throw 'Concurrent job started' }
    while ($script:atlasJob) {
        [Windows.Forms.Application]::DoEvents()
        if ($job.Watch.Elapsed.TotalSeconds -gt 30) { throw 'Job timed out' }
        Start-Sleep -Milliseconds 20
    }
    if ($script:outcome -ne $expected) { throw "Expected $expected, received $script:outcome $script:details" }
    if ($progressBar.Visible -or -not $generateButton.Enabled -or $atlasTimer.Enabled) { throw 'Busy state not cleared' }
    if (Test-Path -LiteralPath $job.ConfigPath) { throw 'Config left behind' }
    if ($job.PreviewDir -and (Test-Path -LiteralPath $job.PreviewDir)) { throw 'Preview left behind' }
}

$testPath = Join-Path ([IO.Path]::GetTempPath()) ('atlas test ' + [guid]::NewGuid().ToString())
$settingsPath = "$testPath.json"
$outputBox.Text = $testPath
try {
    $form.TopLevel = $false
    $form.Visible = $true
    $searchBox.Text = 'menu_start'
    Update-EditorFilter
    Test-AtlasShortcut 'F5' 'preview'
    if (Test-Path -LiteralPath $testPath) { throw 'Closing preview wrote output' }
    $script:generateFromPreview = $true
    $script:rejectWarnings = $true
    $editor.Rows[0].Cells[1].Value = "Test $([char]0x0378)"
    Test-AtlasShortcut 'F5' 'declined'
    if (Test-Path -LiteralPath $testPath) { throw 'Preview bypassed warning confirmation' }
    $editor.Rows[0].Cells[1].Value = '게임 시작'
    $script:rejectWarnings = $false
    Test-AtlasShortcut 'F5' 'generated'
    if (-not (Test-Path -LiteralPath "$testPath\atlas_0.png")) { throw 'Preview did not generate output' }
    Test-AtlasShortcut 'Control,Enter' 'generated'
    $metadata = Get-Content -LiteralPath (Join-Path $testPath 'atlas.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($metadata.sprites.PSObject.Properties).Count -ne 3) { throw 'Filtered export omitted entries' }
    $editor.Rows[1].Cells[0].Value = 'menu_start'
    Test-AtlasShortcut 'Control,Enter' '검사 오류'
    $editor.Rows[1].Cells[0].Value = 'menu_options'
    $outputBox.Text = Join-Path $testPath 'atlas.json'
    Test-AtlasShortcut 'Control,Enter' '작업 실패'
    Write-Output 'Preview, generation, validation and CLI failure checks passed.'
} finally {
    $form.Dispose()
    foreach ($path in @($settingsPath, "$testPath\atlas_0.png", "$testPath\atlas.json", $testPath)) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
}
