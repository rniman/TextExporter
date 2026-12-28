# Run with Windows PowerShell 5.1 in STA mode. No user settings are loaded.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'TextExporter.ps1')

function Assert-EditorTest([bool]$condition, [string]$message) {
    if (-not $condition) { throw $message }
}

# Supply the response without displaying a modal window.
function Show-ImportChoice([int]$currentCount, [int]$incomingCount) {
    Assert-EditorTest ($currentCount -gt 0 -and $incomingCount -gt 0) 'Empty import prompt'
    return $script:importChoice
}
function Confirm-ProjectReplacement { return $script:replaceProject }

$tempBase = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$settingsPath = "$tempBase.settings.json"
$jsonPath = "$tempBase.json"
$txtPath = "$tempBase.txt"
try {
    $form.TopLevel = $false
    $form.Visible = $true
    [Windows.Forms.Application]::DoEvents()
    $form.Size = $form.MinimumSize
    $settingsTabs.SelectedIndex = 1
    $expandedHeight = $editor.Height
    $settingsButton.PerformClick()
    Assert-EditorTest (-not $settingsTabs.Visible -and $editor.Height -gt $expandedHeight) 'Collapse failed'
    Save-UserSettings
    $settingsButton.PerformClick()
    Assert-EditorTest ($settingsTabs.Visible -and $settingsTabs.SelectedIndex -eq 1) 'Tab lost on expand'
    Load-UserSettings
    Assert-EditorTest (-not $settingsTabs.Visible) 'Collapse preference lost'
    Assert-EditorTest ($actionRow.Bottom -le $footer.Height -and $generateButton.Bottom -le $actionRow.Height) 'Clipped footer'

    Set-EditorEntries @(ConvertFrom-EditorSource "start=시작`nSTART=`nCON=종료`n=기타")
    [void]$editor.Rows.Add('', '')
    Assert-EditorTest ($editorTitle.Text -eq '문장 4개' -and $errorCountLabel.Text -eq '오류 4행') 'Invalid counts'
    $editor.Rows[1].Cells['Id'].Value = 'next'
    Assert-EditorTest ($errorCountLabel.Text -eq '오류 3행') 'Edit did not refresh errors'
    Invoke-EditorBatch { $editor.Rows.RemoveAt(2); $editor.Rows.RemoveAt(1) }
    Assert-EditorTest ($editor.Rows[1].HeaderCell.Value -eq '2' -and $errorCountLabel.Text -eq '오류 1행') 'Delete did not refresh rows'

    '[{"id":"start","text":"첫 줄\n둘째 줄"}]' | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $original = Get-EditorSource
    $script:importChoice = 'Cancel'
    Import-TextEntries $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq $original) 'Cancel changed the table'
    $script:importChoice = 'Append'
    Import-TextEntries $jsonPath
    Assert-EditorTest ($editorTitle.Text -eq '문장 3개' -and $errorCountLabel.Text -eq '오류 3행') 'Append failed'
    $script:importChoice = 'Replace'
    Import-TextEntries $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq 'start=첫 줄\n둘째 줄') 'Single-item JSON array failed'
    Import-TextEntries (Join-Path $PSScriptRoot 'sample_texts.json')
    Assert-EditorTest ($editorTitle.Text -eq '문장 3개' -and $errorCountLabel.Text -eq '오류 0행') 'Object import failed'

    $original = Get-EditorSource
    foreach ($badInput in @('', '[]', '{', '[{"id":"missing_text"}]', '{"format":"DX12TextAtlasProject"}')) {
        $badInput | Set-Content -LiteralPath $jsonPath -Encoding UTF8
        $rejected = $false
        try { Import-TextEntries $jsonPath } catch { $rejected = $true }
        Assert-EditorTest ($rejected -and (Get-EditorSource) -eq $original) 'Invalid import changed data'
    }

    1..200 | ForEach-Object { "menu_$_=테스트 문장 $_" } | Set-Content -LiteralPath $txtPath -Encoding UTF8
    $duration = Measure-Command { Import-TextEntries $txtPath }
    Assert-EditorTest ($editorTitle.Text -eq '문장 200개' -and $editor.Rows[199].HeaderCell.Value -eq '200') 'Bulk import failed'
    Assert-EditorTest ($editor.AutoSizeRowsMode -eq 'AllCells' -and -not $script:updatingRows) 'Batch left editor suspended'
    Write-StateFile $jsonPath
    $project = Read-StateFile $jsonPath
    Assert-EditorTest ($null -eq $project.settings_collapsed -and $project.source -eq (Get-EditorSource)) 'Project round trip failed'
    Set-EditorEntries @(ConvertFrom-EditorSource 'current=유지')
    $script:replaceProject = $false
    Open-EditorProject $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq 'current=유지') 'Cancel replaced current project'
    $script:replaceProject = $true
    Open-EditorProject $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq $project.source) 'Open did not restore saved project'
    $project.source = 'changed=변경'
    $project.window_width = 'invalid'
    Write-StateFile $jsonPath $project
    $rejected = $false
    try { Open-EditorProject $jsonPath } catch { $rejected = $true }
    Assert-EditorTest ($rejected -and $editorTitle.Text -eq '문장 200개') 'Failed open lost existing entries'
    Write-Output "Editor checks passed. 200-row TXT import took $([int]$duration.TotalMilliseconds) ms."
} finally {
    $form.Dispose()
    foreach ($file in @($settingsPath, $jsonPath, $txtPath)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
}
