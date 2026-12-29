# Run with Windows PowerShell 5.1 in STA mode. No user settings are loaded.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TextExporter.ps1')

function Assert-EditorTest([bool]$condition, [string]$message) {
    if (-not $condition) { throw $message }
}

# Supply the response without displaying a modal window.
function Show-ImportChoice([int]$currentCount, [int]$incomingCount) {
    Assert-EditorTest ($currentCount -gt 0 -and $incomingCount -gt 0) 'Empty import prompt'
    return $script:importChoice
}
function Confirm-ProjectReplacement { return $script:replaceProject }
function Confirm-RowDeletion { return $true }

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
    Invoke-EditorShortcut ([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]'Control,F'))
    Assert-EditorTest ($searchRow.Visible -and $searchBox.Width -ge 400 -and $searchButton.Right -le $editorPanel.Width) 'Clipped search'
    $searchToggle.PerformClick()
    $colorBox.Text = '#1459FE80'
    Assert-EditorTest ($colorButton.Tag.A -eq 128 -and $opacity.Value -eq 128) 'RGBA sample failed'
    $opacity.Value = 0
    Assert-EditorTest ($colorBox.Text -eq '#1459FE00' -and $colorButton.Tag.A -eq 0) 'Zero alpha lost'
    $colorBox.Text = '#14'
    Assert-EditorTest (-not $opacity.Enabled -and $null -eq $colorButton.Tag) 'Invalid color still displayed'
    $colorBox.Text = '#FFFFFFFF'

    $initial = Get-EditorSource
    $editor.CurrentCell = $editor.Rows[0].Cells[1]
    [void]$editor.BeginEdit($true)
    $editor.EditingControl.Text = '수정한 문장'
    [void]$editor.EndEdit()
    Assert-EditorTest ($undoButton.Enabled -and $editor.CurrentCell.Value -eq '수정한 문장') 'Cell edit was not recorded'
    $undoButton.PerformClick()
    Assert-EditorTest ((Get-EditorSource) -eq $initial) 'Cell undo failed'
    $editor.CurrentCell = $editor.Rows[$editor.NewRowIndex].Cells[0]
    [void]$editor.BeginEdit($true)
    $editor.EditingControl.Text = 'new'
    [void]$editor.EndEdit()
    Undo-EditorChange
    Assert-EditorTest ((Get-EditorSource) -eq $initial -and $editor.Rows.Count -eq 4) 'New row undo removed the wrong row'
    $editor.CurrentCell = $editor.Rows[0].Cells[0]
    $editor.Rows[1].Selected = $true
    Invoke-EditorShortcut ([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]'Control,D'))
    Assert-EditorTest ($editor.Rows[2].Cells[0].Value -eq 'menu_start_copy' -and $editorTitle.Text -eq '문장 5개') 'Multi-row copy failed'
    Invoke-EditorShortcut ([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]'Control,Z'))
    Assert-EditorTest ((Get-EditorSource) -eq $initial) 'Multi-row undo failed'

    Set-EditorEntries @(ConvertFrom-EditorSource "start=시작`nSTART=`nCON=종료`n=기타")
    [void]$editor.Rows.Add('', '')
    Assert-EditorTest ($editorTitle.Text -eq '문장 4개' -and $errorCountLabel.Text -eq '오류 4행') 'Invalid counts'
    $searchBox.Text = 'StArT'
    Update-EditorFilter
    Assert-EditorTest ($editor.Rows[1].Visible -and -not $editor.Rows[2].Visible) 'Case-insensitive search failed'
    Assert-EditorTest (@(Get-EditorEntries).Count -eq 4) 'Filtered rows missing from export'
    Find-NextEditorRow
    $next = $editor.CurrentRow.Index
    Find-NextEditorRow -1
    Assert-EditorTest ($editor.CurrentRow.Index -ne $next) 'Previous match failed'
    $editor.Rows[0].Selected = $true
    $editor.Rows[1].Selected = $true
    $deleteRowButton.PerformClick()
    Assert-EditorTest ($editorTitle.Text -eq '문장 2개') 'Filtered deletion failed'
    Undo-EditorChange
    Assert-EditorTest ($editorTitle.Text -eq '문장 4개' -and $editor.Rows.Count -eq 6) 'Delete undo lost rows'
    $searchBox.Text = 'StArT'
    Update-EditorFilter
    $editor.Rows[1].Cells['Id'].Value = 'next'
    Assert-EditorTest ($errorCountLabel.Text -eq '오류 3행') 'Edit did not refresh errors'
    $errorCountLabel.Checked = $true
    Assert-EditorTest (-not $editor.Rows[0].Visible -and -not $editor.Rows[1].Visible) 'Combined filters failed'
    $searchBox.Clear()
    Update-EditorFilter
    Assert-EditorTest ($editor.Rows[1].Visible -and -not $editor.Rows[0].Visible) 'Error filter failed'
    Reset-EditorFilter
    Assert-EditorTest ($editor.AllowUserToAddRows -and $editor.Rows[0].Visible) 'Filter reset failed'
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
    Undo-EditorChange
    Assert-EditorTest ((Get-EditorSource) -eq $original) 'Append undo failed'
    $script:importChoice = 'Replace'
    Import-TextEntries $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq 'start=첫 줄\n둘째 줄') 'Single-item JSON array failed'
    Import-TextEntries (Join-Path $PSScriptRoot '..\sample_texts.json')
    Assert-EditorTest ($editorTitle.Text -eq '문장 3개' -and $errorCountLabel.Text -eq '오류 0행') 'Object import failed'
    Undo-EditorChange
    Assert-EditorTest ((Get-EditorSource) -eq 'start=첫 줄\n둘째 줄') 'Replace undo lost line breaks'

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
    Assert-EditorTest ($editor.AutoSizeRowsMode -eq 'DisplayedCells' -and -not $script:updatingRows) 'Batch left editor suspended'
    $savedSource = Get-EditorSource
    Write-StateFile $jsonPath
    $project = Read-StateFile $jsonPath
    Assert-EditorTest ($null -eq $project.settings_collapsed -and $project.version -eq 3 -and $project.entries.Count -eq 200) 'Project round trip failed'
    Set-EditorEntries @(ConvertFrom-EditorSource 'current=유지')
    $script:replaceProject = $false
    Open-EditorProject $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq 'current=유지') 'Cancel replaced current project'
    $script:replaceProject = $true
    Open-EditorProject $jsonPath
    Assert-EditorTest ((Get-EditorSource) -eq $savedSource) 'Open did not restore saved project'
    Assert-EditorTest (-not $undoButton.Enabled -and -not $script:undoHistory.Count) 'History leaked across projects'
    $project.entries = @(@{id='changed'; text='변경'})
    $project.window_width = 'invalid'
    Write-StateFile $jsonPath $project
    $rejected = $false
    try { Open-EditorProject $jsonPath } catch { $rejected = $true }
    Assert-EditorTest ($rejected -and $editorTitle.Text -eq '문장 200개') 'Failed open lost existing entries'

    $rawRows = @(
        @{id='#temp'; text='  임시 문장  '},
        @{id=''; text=''},
        @{id='menu=start'; text='시작'},
        @{id='escaped'; text='하나\n둘'},
        @{id='multiline'; text="첫 줄`r`n다음 줄"},
        @{id=' menu '; text=''},
        @{id=''; text='끝'}
    )
    Set-EditorEntries $rawRows
    $before = ConvertTo-Json -InputObject @(Get-EditorRowsSnapshot)
    Write-StateFile $jsonPath
    Set-EditorEntries @()
    Open-EditorProject $jsonPath
    Assert-EditorTest ((ConvertTo-Json -InputObject @(Get-EditorRowsSnapshot)) -ceq $before) 'Raw project cells changed'
    Assert-EditorTest ($script:inputIssues.Count -eq 5 -and $script:invalidRows.Count -eq 4) 'Wrong issue or row count'
    $exportTxtButton.PerformClick()
    Assert-EditorTest ($status.Text -like 'TXT에서*' -and $script:resultsExpanded) 'Ambiguous TXT export not blocked'
    $searchBox.Text = 'escaped'
    Update-EditorFilter
    $previewButton.PerformClick()
    Assert-EditorTest (-not $script:atlasJob -and $resultsList.Items.Count -eq 5) 'Invalid input started preview'
    $target = $resultsList.Items[1].Tag
    Assert-EditorTest ($target.row -eq 3 -and $target.field -eq 'Id') 'Wrong input target'
    Show-DiagnosticTarget $target
    Assert-EditorTest ($editor.CurrentCell.RowIndex -eq 2 -and $editor.CurrentCell.ColumnIndex -eq 0 -and $editor.CurrentRow.Visible) 'Hidden cell not revealed'
    Assert-EditorTest ($editor.DisplayedRowCount($false) -ge 3) 'Results displaced grid'
    $editor.CurrentCell = $editor.Rows[2].Cells[1]
    [void]$editor.BeginEdit($true)
    $editor.EditingControl.Text = '편집 중'
    Save-UserSettings
    Set-EditorEntries @()
    Load-UserSettings
    Assert-EditorTest ($editor.Rows[2].Cells[1].Value -ceq '편집 중' -and $editor.Rows[0].Cells[0].Value -ceq '#temp') 'Automatic save lost pending edit'
    $badProject = @{format='DX12TextAtlasProject'; version=3; entries=@(@{id='bad'})}
    Write-StateFile $jsonPath $badProject
    $rejected = $false
    try { Open-EditorProject $jsonPath } catch { $rejected = $true }
    Assert-EditorTest ($rejected -and $editor.Rows[2].Cells[1].Value -ceq '편집 중') 'Invalid project replaced work'
    foreach ($count in 0,1) {
        if ($count) { Set-EditorEntries @($rawRows[3]) } else { Set-EditorEntries @() }
        Write-StateFile $jsonPath
        Open-EditorProject $jsonPath
        Assert-EditorTest ($editor.Rows.Count -eq ($count + 1)) 'Empty/single row project changed'
    }
    Write-StateFile $jsonPath @{format='DX12TextAtlasProject'; version=2; source="old=한 줄\n두 줄`nkey=a=b"}
    Open-EditorProject $jsonPath
    Assert-EditorTest ($editor.Rows[0].Cells[1].Value -ceq "한 줄`r`n두 줄" -and $editor.Rows[1].Cells[1].Value -ceq 'a=b') 'Legacy project import failed'
    Write-Output "Editor checks passed. 200-row TXT import took $([int]$duration.TotalMilliseconds) ms."
} finally {
    $form.Dispose()
    foreach ($file in @($settingsPath, "$settingsPath.bak", $jsonPath, $txtPath)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
}
