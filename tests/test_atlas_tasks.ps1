# Exercise the actual Python CLI with temporary outputs and no modal dialogs.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TextExporter.ps1')

function Show-AtlasPreview($result) {
    if (-not (Test-Path -LiteralPath $result.atlas) -or $result.entry_count -ne 3) { throw 'Incomplete preview' }
    $script:outcome = 'preview'
    if ($script:editFromPreview) { return [PSCustomObject]@{ EditId = 'menu_exit' } }
    if ($script:generateFromPreview) { return [Windows.Forms.DialogResult]::OK }
    return [Windows.Forms.DialogResult]::Cancel
}
function Show-ExportResult($result, $directory, $count) {
    $script:backup = $result.backup
    if (-not (Test-Path -LiteralPath $result.json) -or $count -ne 1) { throw 'Incomplete export' }
    $script:outcome = 'generated'
}
function Confirm-AtlasOverwrite($directory, $files) {
    if ($directory -ne $testPath -or $files.Count -ne 1 -or $files[0] -ne 'atlas_0.png') { throw 'Unexpected collision' }
    $script:outcome = 'protected'
    return $script:approveOverwrite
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
    if ($expected -eq 'render error') {
        if ($script:outcome -or -not $script:resultsExpanded -or -not $script:renderIssues.Count) {
            throw "Expected an inline rendering error, got $script:outcome $script:details"
        }
    } elseif ($script:outcome -ne $expected) { throw "Expected $expected, received $script:outcome $script:details" }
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
    if ($script:renderState -ne 'passed') { throw 'Validation success was not shown' }
    if (Test-Path -LiteralPath $testPath) { throw 'Closing preview wrote output' }
    $script:editFromPreview = $true
    Test-AtlasShortcut 'F5' 'preview'
    if ($script:filterActive -or $editor.CurrentCell.RowIndex -ne 2 -or $editor.CurrentCell.ColumnIndex -ne 1 -or
        (Test-Path -LiteralPath $testPath)) { throw 'Preview edit did not return to the hidden text cell' }
    $script:editFromPreview = $false
    $searchBox.Text = 'menu_start'
    Update-EditorFilter
    $script:generateFromPreview = $true
    $script:rejectWarnings = $true
    $editor.Rows[0].Cells[1].Value = "Test $([char]0x0378)"
    Test-AtlasShortcut 'F5' 'declined'
    if ($script:renderIssues[0].severity -ne 'warning' -or $script:renderIssues[0].row -ne 1) { throw 'Missing glyph warning not linked' }
    if (Test-Path -LiteralPath $testPath) { throw 'Preview bypassed warning confirmation' }
    $editor.Rows[0].Cells[1].Value = '게임 시작'
    $script:rejectWarnings = $false
    Test-AtlasShortcut 'F5' 'generated'
    if (-not (Test-Path -LiteralPath "$testPath\atlas_0.png")) { throw 'Preview did not generate output' }
    Test-AtlasShortcut 'Control,Enter' 'generated'
    $metadata = Get-Content -LiteralPath (Join-Path $testPath 'atlas.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $example = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\output\example\atlas.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $script:appVersion -or -not $form.Text.EndsWith("v$script:appVersion") -or
        $metadata.generator.version -cne $script:appVersion) { throw 'Release version mismatch' }
    foreach ($field in 'rendering', 'font', 'individual_sprites') {
        if (($metadata.$field | ConvertTo-Json -Depth 5) -cne ($example.$field | ConvertTo-Json -Depth 5)) {
            throw "Bundled example differs from editor defaults: $field"
        }
    }
    if (@($metadata.sprites.PSObject.Properties).Count -ne 3) { throw 'Filtered export omitted entries' }
    [IO.File]::WriteAllText("$testPath\atlas_0.png", 'foreign')
    Test-AtlasShortcut 'Control,Enter' 'protected'
    if ([IO.File]::ReadAllText("$testPath\atlas_0.png") -ne 'foreign') { throw 'Decline lost original' }
    $script:approveOverwrite = $true
    Test-AtlasShortcut 'Control,Enter' 'generated'
    if (-not $script:backup -or [IO.File]::ReadAllText("$script:backup\atlas_0.png") -ne 'foreign') { throw 'Missing backup' }
    $colorBox.Text = 'red'
    if ($opacity.Enabled) { throw 'Invalid color accepted in editor' }
    Test-AtlasShortcut 'F5' 'render error'
    if ($script:renderIssues[0].field -ne 'text_color') { throw 'Wrong color diagnostic' }
    $colorBox.Text = '#a0Ff33'
    if (-not $opacity.Enabled -or $opacity.Value -ne 255) { throw 'RGB alpha mismatch' }
    foreach ($invalidId in 'menu_start', '#temp', 'menu=start') {
        $editor.Rows[1].Cells[0].Value = $invalidId
        Invoke-EditorShortcut ([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]'Control,Enter'))
        if ($script:atlasJob -or -not $resultsList.Items.Count) { throw "Invalid ID reached generation: $invalidId" }
    }
    $editor.Rows[1].Cells[0].Value = 'menu_options'
    $script:generateFromPreview = $false
    Reset-EditorFilter
    $editor.Rows.Insert(1, [object[]]@('',''))
    $atlasWidth.SelectedItem = '256'
    $editor.Rows[2].Cells[1].Value = '이미 저장된 데이터가 있습니다. 계속하시겠습니까?'
    $errorCountLabel.Checked = $true
    Test-AtlasShortcut 'F5' 'render error'
    if (-not $editor.Rows[2].Visible -or $editor.Rows[0].Visible -or $filterTimer.Enabled -or
        $status.Text -notlike '검사 결과*') { throw 'Error filter hid the diagnostic or replaced its message' }
    $errorCountLabel.Checked = $false
    $issue = $resultsList.Items[0].Tag
    if ($issue.row -ne 3 -or $issue.field -ne 'atlas_width' -or $script:inputIssues.Count) { throw 'Incorrect width error' }
    $searchBox.Text = 'menu_start'
    Update-EditorFilter
    if (-not $script:renderIssues.Count) { throw 'Filtering invalidated an inspection' }
    Set-SettingsCollapsed $true
    Show-DiagnosticTarget $issue
    if ($editor.CurrentCell.RowIndex -ne 2 -or $editor.CurrentCell.ColumnIndex -ne 1 -or
        -not $settingsTabs.Visible -or $settingsTabs.SelectedTab -ne $atlasTab) { throw 'Incorrect row or settings tab' }
    $atlasWidth.SelectedItem = '1024'
    if ($script:renderState -ne 'pending' -or $resultsList.Items.Count) { throw 'Stale rendering result' }
    $colorBleed.Value = 7
    Test-AtlasShortcut 'Control,Enter' 'render error'
    $issue = $resultsList.Items[0].Tag
    if ($issue.row -or $issue.field -ne 'color_bleed') { throw 'Incorrect settings error' }
    Show-DiagnosticTarget $issue
    if ($settingsTabs.SelectedTab -ne $qualityTab) { throw 'Wrong tab for color bleed' }
    $colorBleed.Value = 2
    Test-AtlasShortcut 'F5' 'preview'
    $editor.Rows[2].Cells[1].Value = '환경 설정'
    if ($script:renderState -ne 'pending') { throw 'Text edit did not invalidate inspection' }
    $outputBox.Text = Join-Path $testPath 'atlas.json'
    Test-AtlasShortcut 'Control,Enter' '작업 실패'
    Write-Output 'Preview, generation, validation and CLI failure checks passed.'
} finally {
    $form.Dispose()
    if ($script:backup -and [IO.Path]::GetDirectoryName($script:backup) -eq $testPath) {
        Remove-Item -LiteralPath $script:backup -Recurse -Force
    }
    foreach ($path in @($settingsPath, "$settingsPath.bak", "$testPath\atlas_0.png", "$testPath\atlas.json", $testPath)) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
}
