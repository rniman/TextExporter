# Use real files and WinForms controls, with no system clipboard or personal settings changes.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TextExporter.ps1')

function Assert-Result([bool]$ok, [string]$message) {
    if (-not $ok) { throw $message }
}
function Select-ProjectDestination {
    $script:prompts++
    return $script:destination
}
function Show-ProjectSaveError([string]$message) { $script:failure = $message }
function Confirm-ProjectReplacement { $script:replacements++; return $true }
function Show-ProjectCloseChoice { return $script:closeChoice }
function Get-EditorClipboardText { return "alpha`r`nbeta`r`n" }
function Invoke-TestKey([string]$keys) {
    Invoke-EditorShortcut ([Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]$keys))
}
function Edit-TestCell([int]$row, [int]$col, [string]$value) {
    $editor.CurrentCell = $editor.Rows[$row].Cells[$col]
    [void]$editor.BeginEdit($true)
    $editor.EditingControl.Text = $value
    [void]$editor.EndEdit()
}

$base = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$settingsPath = "$base.settings.json"
$first = "$base.first.textatlas.json"
$second = "$base.second.textatlas.json"
$other = "$base.strings.json"
$upgrade = "$base.upgrade.textatlas.json"
$script:prompts = 0
$script:replacements = 0
try {
    $form.TopLevel = $false
    $form.Visible = $true
    $form.Size = $form.MinimumSize
    [Windows.Forms.Application]::DoEvents()
    Assert-Result (-not $script:projectDirty -and -not $script:projectPath) 'Draft attached to a file'
    $script:destination = $first
    Invoke-TestKey 'Control,S'
    Assert-Result ($script:prompts -eq 1 -and $script:projectPath -eq $first) "First save failed $script:failure"
    Edit-TestCell 0 1 '수정'
    Assert-Result ($script:projectDirty -and $projectLabel.Text.StartsWith('*')) 'Missing dirty flag'
    Save-UserSettings
    Assert-Result ($script:projectDirty -and (Read-StateFile $first).entries[0].text -ne '수정') 'Automatic save changed project'
    Invoke-TestKey 'Control,S'
    Assert-Result ($script:prompts -eq 1 -and -not $script:projectDirty -and (Read-StateFile $first).entries[0].text -eq '수정') "Direct save failed $script:failure"
    Invoke-TestKey 'Control,Z'
    Assert-Result ($script:projectDirty -and $redoButton.Enabled) 'Undo to unsaved state failed'
    Invoke-TestKey 'Control,Y'
    Assert-Result (-not $script:projectDirty -and -not $redoButton.Enabled) 'Redo to saved state failed'
    $fontSize.Value++
    Assert-Result $script:projectDirty 'Ignored setting change'
    $fontSize.Value--
    Assert-Result (-not $script:projectDirty) 'Reverted settings still dirty'
    $outputBox.Text += '2'
    Assert-Result $script:projectDirty 'Ignored output path'
    $script:destination = ''
    Invoke-TestKey 'Control,Shift,S'
    Assert-Result ($script:projectPath -eq $first -and $script:projectDirty) 'Save As cancellation changed destination'
    $script:destination = $settingsPath
    Invoke-TestKey 'Control,Shift,S'
    Assert-Result ($script:failure -and $script:projectPath -eq $first -and $script:projectDirty) 'Failed save changed state'
    $script:destination = $second
    Invoke-TestKey 'Control,Shift,S'
    Assert-Result ($script:projectPath -eq $second -and -not $script:projectDirty -and $script:prompts -eq 4) 'Save As failed'
    Edit-TestCell 1 1 '두 번째'
    $script:closeChoice = 'Cancel'
    Assert-Result (-not (Confirm-ProjectClose) -and $script:projectDirty) 'Cancelled close lost edits'
    $script:closeChoice = 'No'
    Assert-Result ((Confirm-ProjectClose) -and (Read-StateFile $second).entries[1].text -ne '두 번째') 'Close without saving wrote to project'
    $script:closeChoice = 'Yes'
    Assert-Result ((Confirm-ProjectClose) -and -not $script:projectDirty) 'Save on close failed'
    Assert-Result ((Read-StateFile $first).entries[1].text -ne '두 번째' -and (Read-StateFile $second).entries[1].text -eq '두 번째') 'Save As still targeted old path'

    # "source" is also a valid localization ID. A rejected open must not retarget Ctrl+S.
    $settingsHash = (Get-FileHash -LiteralPath $settingsPath).Hash
    foreach ($json in @(
        '{"source":"출처","menu_start":"게임 시작","menu_exit":"게임 종료"}',
        '{"source":"key=value"}',
        '{"source":"출처","version":"2","menu_start":"시작"}'
    )) {
        $edit = $editor.Rows[0].Cells[1].Value + '!'
        Edit-TestCell 0 1 $edit
        Set-Content -LiteralPath $other -Value $json -Encoding UTF8
        $hash = (Get-FileHash -LiteralPath $other).Hash
        $rejected = $false
        try { Open-EditorProject $other } catch { $rejected = $_.Exception.Message -like '*가져오기*' }
        Assert-Result ($rejected -and $script:replacements -eq 0) 'Text dictionary accepted as a project'
        Assert-Result ($script:projectPath -eq $second -and $script:projectDirty -and $undoButton.Enabled -and
            $editor.Rows[0].Cells[1].Value -ceq $edit) 'Rejected open changed the active project'
        Assert-Result ((Get-FileHash -LiteralPath $settingsPath).Hash -eq $settingsHash) 'Rejected open changed settings'
        Invoke-TestKey 'Control,S'
        Assert-Result ((Get-FileHash -LiteralPath $other).Hash -eq $hash -and
            (Read-StateFile $second).entries[0].text -ceq $edit) 'Ctrl+S overwrote the text dictionary'
        $items = @(Read-TextEntries $other)
        Assert-Result ($items.Count -eq ($json | ConvertFrom-Json).PSObject.Properties.Name.Count -and
            $items[0].id -ceq 'source') 'Text import lost IDs'
    }
    foreach ($invalid in @(
        '[{"format":"DX12TextAtlasProject","version":2,"source":"old=이전"}]',
        '{"format":"DX12TextAtlasProject","version":0,"source":"old=이전"}',
        '{"format":"other","version":1,"source":"old=이전"}',
        '{"version":3,"entries":[]}'
    )) {
        Set-Content -LiteralPath $other -Value $invalid -Encoding UTF8
        $rejected = $false
        try { Open-EditorProject $other } catch { $rejected = $true }
        Assert-Result ($rejected -and $script:replacements -eq 0) 'Invalid project reached replacement prompt'
    }

    Write-StateFile $settingsPath @{source='old=이전 작업'}
    Load-UserSettings
    Assert-Result (-not $script:projectPath -and (Get-EditorSource) -eq 'old=이전 작업') 'Unmarked personal settings lost'
    foreach ($legacy in @(
        @{version=1; source='old=이전 문장'},
        @{format='DX12TextAtlasProject'; source='old=이전 문장'}
    )) {
        Write-StateFile $other $legacy
        $hash = (Get-FileHash -LiteralPath $other).Hash
        Open-EditorProject $other
        Assert-Result (-not $script:projectPath -and (Get-EditorSource) -eq 'old=이전 문장') 'Unverified legacy file attached'
        Edit-TestCell 0 1 '새 문장'
        $script:destination = ''
        Invoke-TestKey 'Control,S'
        Assert-Result ($script:projectDirty -and -not $script:projectPath) 'Cancelling legacy save lost edits'
        $script:destination = $upgrade
        Invoke-TestKey 'Control,S'
        Assert-Result ($script:projectPath -eq $upgrade -and (Read-StateFile $upgrade).entries[0].text -eq '새 문장' -and
            (Get-FileHash -LiteralPath $other).Hash -eq $hash) 'Legacy Save As changed its source'
    }
    Write-StateFile $other @{format='DX12TextAtlasProject'; version=2; source='old=이전 문장'}
    Open-EditorProject $other
    Invoke-TestKey 'Control,S'
    Assert-Result ($script:projectPath -eq $other -and (Read-StateFile $other).version -eq 3) 'Known v2 project did not upgrade in place'
    Open-EditorProject $first
    Assert-Result ($script:projectPath -eq $first -and -not $undoButton.Enabled -and -not $redoButton.Enabled) 'Project did not reset history'
    $editor.CurrentCell = $editor.Rows[2].Cells[0]
    $initial = Get-EditorSource
    Paste-EditorRange "ok`t`"첫 줄`r`n따옴표 `"`"두 번째`"`"`"`r`n`t`r`nOK`t  끝  `r`n"
    Assert-Result ($editor.Rows.Count -eq 6 -and $editor.Rows[2].Cells[1].Value -ceq "첫 줄`r`n따옴표 `"두 번째`"") 'Quoted cell lost'
    Assert-Result ($editor.Rows[4].Cells[1].Value -ceq '  끝  ' -and $script:invalidRows.Count -eq 2) 'Blank row or whitespace changed'
    Undo-EditorChange
    Assert-Result ((Get-EditorSource) -eq $initial -and -not $script:projectDirty) 'Paste undo failed'
    Redo-EditorChange
    Assert-Result ($editor.Rows.Count -eq 6 -and $script:invalidRows.Count -eq 2) 'Paste redo failed'
    Edit-TestCell 4 0 'next'
    Assert-Result (-not $script:invalidRows.Count -and -not $editor.Rows[2].Cells[0].ToolTipText) 'Stale duplicate error'
    Undo-EditorChange
    Assert-Result ($script:invalidRows.Count -eq 2) 'Undo did not restore duplicate'
    Edit-TestCell 4 0 'last'
    Assert-Result (-not $redoButton.Enabled) 'New edit kept redo history'
    $editor.CurrentCell = $editor.Rows[0].Cells[1]
    $press = $editor.GetType().GetMethod('OnKeyDown', [Reflection.BindingFlags]'NonPublic,Instance')
    $pasteKey = [Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]'Control,V')
    $press.Invoke($editor, @($pasteKey))
    Assert-Result $pasteKey.SuppressKeyPress 'Grid paste shortcut was ignored'
    Assert-Result ($editor.Rows[0].Cells[0].Value -eq 'menu_start' -and $editor.Rows[1].Cells[1].Value -eq 'beta') 'Single column paste overwrote ID'
    $before = Get-EditorSource
    Paste-EditorRange "id`ttext"
    $editor.CurrentCell = $editor.Rows[0].Cells[0]
    Paste-EditorRange "a`tb`r`nc`td`te"
    Paste-EditorRange "bad`t`"unclosed"
    Assert-Result ((Get-EditorSource) -eq $before) 'Invalid paste partially applied'
    Edit-TestCell $editor.NewRowIndex 0 'new'
    Undo-EditorChange
    Redo-EditorChange
    Assert-Result ($editor.Rows[5].Cells[0].Value -eq 'new') 'New row redo failed'
    Undo-EditorChange
    Save-UserSettings
    Load-UserSettings
    Assert-Result (-not $script:projectPath -and -not $redoButton.Enabled) 'Auto-restore attached project or kept history'

    $data = @(1..1000 | ForEach-Object { @{id="key_$_";text="테스트 문장 $_"} })
    $load = Measure-Command { Set-EditorEntries $data }
    $edit = Measure-Command { $editor.Rows[9].Cells[1].Value = '수정' }
    $editor.Rows[0].Cells[0].Value = 'key_15'
    Assert-Result ($script:invalidRows.Contains(14) -and $script:invalidRows.Contains(0)) 'Duplicate lookup failed'
    foreach ($pass in 1,2) {
        $filter = Measure-Command { $searchBox.Text = 'key_95'; Update-EditorFilter }
        Assert-Result ($matchLabel.Text -eq '표시 11 / 전체 1000 행' -and $searchRow.Visible) 'Bad match count'
        Paste-EditorRange "blocked`tfiltered"
        Assert-Result ($editor.Rows[94].Cells[0].Value -eq 'key_95') 'Filtered paste overwrote a row'
        $reset = Measure-Command { Reset-EditorFilter }
    }
    $searchBox.Text = '0matches'
    Update-EditorFilter
    Assert-Result ($emptyFilter.Visible -and -not $previousButton.Enabled) 'No empty state'
    $resetFilterButton.PerformClick()
    Assert-Result (-not $emptyFilter.Visible -and $editor.Rows[0].Visible -and $editor.AllowUserToAddRows) 'Reset button failed'
    Write-Output ("Productivity checks passed. 1000 rows, ms: load {0:N0}, edit {1:N1}, filter {2:N0}, reset {3:N0}" -f
        $load.TotalMilliseconds, $edit.TotalMilliseconds, $filter.TotalMilliseconds, $reset.TotalMilliseconds)
} finally {
    $form.Dispose()
    foreach ($file in $first, $second, $other, $upgrade, $settingsPath, "$settingsPath.bak") { [IO.File]::Delete($file) }
}
