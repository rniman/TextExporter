# Editor history holds individual cell edits and snapshots for structural changes.
$script:undoHistory = New-Object 'System.Collections.Generic.List[object]'
$script:redoHistory = New-Object 'System.Collections.Generic.List[object]'
$script:pendingEdit = $null
$script:filterActive = $false
$filterTimer = New-Object System.Windows.Forms.Timer
$filterTimer.Interval = 160
$form.Add_Disposed({ $filterTimer.Dispose() })

function Update-HistoryButtons {
    $undoButton.Enabled = $script:undoHistory.Count -gt 0
    $redoButton.Enabled = $script:redoHistory.Count -gt 0
}

function Clear-EditorHistory {
    $script:undoHistory.Clear()
    $script:redoHistory.Clear()
    Update-HistoryButtons
}

function Push-EditorUndo($change) {
    if ($script:undoHistory.Count -ge 30) { $script:undoHistory.RemoveAt(0) }
    $script:undoHistory.Add($change)
    $script:redoHistory.Clear()
    Update-HistoryButtons
}
function Get-EditorRowsSnapshot {
    # Preserve whitespace, blank rows and literal escape sequences exactly.
    foreach ($row in $editor.Rows) {
        if (-not $row.IsNewRow) {
            [PSCustomObject]@{ id = [string]$row.Cells[0].Value; text = [string]$row.Cells[1].Value }
        }
    }
}

function Get-EditorSnapshot {
    return @{
        Rows = @(Get-EditorRowsSnapshot)
        Index = [int]$editor.CurrentCell.RowIndex
        Column = [int]$editor.CurrentCell.ColumnIndex
    }
}

function Save-EditorRows { Push-EditorUndo (Get-EditorSnapshot) }

function Restore-EditorChange($from, $to, [string]$message) {
    if (-not $editor.EndEdit() -or -not $from.Count) { return }
    Reset-EditorFilter
    $last = $from.Count - 1
    $change = $from[$last]
    if ($change.ContainsKey('Rows') -or $change.NewRow) {
        $inverse = Get-EditorSnapshot
        if ($change.NewRow) { Invoke-EditorBatch { $editor.Rows.RemoveAt($change.Index) } }
        else { Set-EditorEntries $change.Rows }
    } else {
        $cell = $editor.Rows[$change.Index].Cells[$change.Column]
        $inverse = @{ Index = $change.Index; Column = $change.Column; Value = $cell.Value }
        $cell.Value = $change.Value
    }
    $from.RemoveAt($last)
    $to.Add($inverse)
    Update-HistoryButtons
    $editor.CurrentCell = $editor.Rows[$change.Index].Cells[$change.Column]
    [void]$editor.Focus()
    $status.Text = $message
}

function Undo-EditorChange {
    Restore-EditorChange $script:undoHistory $script:redoHistory '마지막 문장 편집을 취소했습니다.'
}
function Redo-EditorChange {
    Restore-EditorChange $script:redoHistory $script:undoHistory '문장 편집을 다시 실행했습니다.'
}
$undoButton.Add_Click({ Undo-EditorChange })
$redoButton.Add_Click({ Redo-EditorChange })
$editor.Add_CellBeginEdit({
    param($sender, $e)
    $script:pendingEdit = @{
        Index = $e.RowIndex
        Column = $e.ColumnIndex
        NewRow = $editor.Rows[$e.RowIndex].IsNewRow
        Value = $editor.Rows[$e.RowIndex].Cells[$e.ColumnIndex].Value
    }
})
$editor.Add_CellEndEdit({
    param($sender, $e)
    $before = $script:pendingEdit
    $script:pendingEdit = $null
    if ($before -and -not $script:updatingRows -and $before.Index -eq $e.RowIndex -and
        $before.Column -eq $e.ColumnIndex -and
        [string]$before.Value -cne [string]$editor.Rows[$e.RowIndex].Cells[$e.ColumnIndex].Value) {
        Push-EditorUndo $before
    }
})

function Copy-EditorRows {
    if (-not $editor.EndEdit()) { return }
    $selected = @($editor.SelectedRows | Where-Object { $_.Visible -and -not $_.IsNewRow } | Sort-Object Index)
    if (-not $selected.Count) { $status.Text = '복제할 행을 선택하세요.'; return }
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($row in $editor.Rows) { [void]$ids.Add(([string]$row.Cells[0].Value).Trim()) }
    $copies = foreach ($row in $selected) {
        $base = (([string]$row.Cells[0].Value).Trim() -replace '[^a-zA-Z0-9_-]', '_') + '_copy'
        $id = $base
        $suffix = 2
        while (-not $ids.Add($id)) { $id = $base + $suffix; $suffix++ }
        [PSCustomObject]@{ id = $id; text = $row.Cells[1].Value }
    }
    Save-EditorRows
    Reset-EditorFilter
    $first = $selected[-1].Index + 1
    Invoke-EditorBatch {
        $index = $first
        foreach ($copy in $copies) {
            $editor.Rows.Insert($index, [object[]]@($copy.id, $copy.text))
            $index++
        }
    }
    $editor.CurrentCell = $editor.Rows[$first].Cells['Id']
    $editor.ClearSelection()
    for ($i = 0; $i -lt $selected.Count; $i++) { $editor.Rows[$first + $i].Selected = $true }
    [void]$editor.Focus()
    $status.Text = "문장 $($selected.Count)개를 새 ID로 복제했습니다."
}
$duplicateButton.Add_Click({ Copy-EditorRows })

function Get-EditorClipboardText { return [Windows.Forms.Clipboard]::GetText() }

# Keep native paste in cell editors, the search box and settings controls.
$editor.Add_KeyDown({
    param($sender, $e)
    if ($e.KeyData -ne [Windows.Forms.Keys]'Control,V' -or $editor.IsCurrentCellInEditMode) { return }
    $e.SuppressKeyPress = $true
    try { Paste-EditorRange (Get-EditorClipboardText) }
    catch { $status.Text = '붙여넣기 실패 · ' + $_.Exception.GetBaseException().Message }
})

function Paste-EditorRange([string]$text) {
    if (-not $text.Length -or $editor.IsCurrentCellInEditMode -or $script:atlasJob) { return }
    if ($filterTimer.Enabled) { Update-EditorFilter }
    if ($script:filterActive) {
        $status.Text = '숨겨진 행을 보호하려면 필터를 초기화한 뒤 붙여넣으세요.'
        return
    }
    if (-not $editor.CurrentCell) { $status.Text = '붙여넣기를 시작할 셀을 선택하세요.'; return }
    $start = $editor.CurrentCell.RowIndex
    $column = $editor.CurrentCell.ColumnIndex
    try { $range = [Spreadsheet]::Parse($text) }
    catch { $status.Text = '붙여넣기 실패 · ' + $_.Exception.GetBaseException().Message; return }
    if (-not $range.Length) { return }
    foreach ($cells in $range) {
        if ($cells.Length -gt (2 - $column)) {
            $status.Text = '두 열을 붙여넣으려면 ID 셀에서 시작하세요.'
            return
        }
    }
    Save-EditorRows
    Invoke-EditorBatch {
        for ($i = 0; $i -lt $range.Length; $i++) {
            $index = $start + $i
            if ($index -eq $editor.NewRowIndex) { [void]$editor.Rows.Add('', '') }
            $cells = $range[$i]
            for ($j = 0; $j -lt $cells.Length; $j++) {
                $editor.Rows[$index].Cells[$column + $j].Value = $cells[$j]
            }
        }
    }
    $editor.CurrentCell = $editor.Rows[$start].Cells[$column]
    $status.Text = "$($range.Length)행을 붙여넣었습니다. Ctrl+Z로 한 번에 취소할 수 있습니다."
}

function Set-SearchOpen([bool]$open) {
    $searchRow.Visible = $open
    $searchToggle.Text = if ($open) { '검색 닫기' } else { '검색  Ctrl+F' }
    Resize-ResultsPanel
}
function Show-EditorSearch {
    Set-SearchOpen $true
    [void]$searchBox.Focus()
    $searchBox.SelectAll()
}
$searchToggle.Add_Click({
    if ($searchRow.Visible) {
        Reset-EditorFilter
        Set-SearchOpen $false
        [void]$editor.Focus()
    } else { Show-EditorSearch }
})
$resetFilterButton.Add_Click({ Reset-EditorFilter; [void]$editor.Focus() })

function Update-EditorFilter([switch]$KeepStatus) {
    if ($script:atlasJob) { $filterTimer.Stop(); return }
    # Don't hide or move the current row while DataGridView is committing an edit.
    if ($editor.IsCurrentCellInEditMode) { $filterTimer.Start(); return }
    $filterTimer.Stop()
    $query = $searchBox.Text.Trim()
    $errorsOnly = $errorCountLabel.Checked
    $script:filterActive = [bool]($query -or $errorsOnly)
    $sizing = $editor.AutoSizeRowsMode
    $scrollBars = $editor.ScrollBars
    $editor.SuspendLayout()
    try {
        # The placeholder row isn't an edit and must not invalidate a render check.
        $script:changingFilter = $true
        # WinForms may measure the removed placeholder at its former index.
        $editor.AutoSizeRowsMode = 'None'
        if ($editor.Rows.Count -gt 200) { $editor.ScrollBars = 'None' }
        $editor.AllowUserToAddRows = -not $script:filterActive
        $rowFilter = $null
        if ($errorsOnly) { $rowFilter = $script:invalidRows }
        $matchesCount = $gridIndex.Filter($query, $rowFilter)
    } finally {
        $editor.ScrollBars = $scrollBars
        $editor.AutoSizeRowsMode = $sizing
        $script:changingFilter = $false
        $editor.ResumeLayout($true)
    }
    $filterTimer.Stop()
    $searchButton.Enabled = $script:filterActive -and $matchesCount -gt 0
    $previousButton.Enabled = $searchButton.Enabled
    $clearSearchButton.Enabled = $script:filterActive -or $searchBox.Text.Length -gt 0
    if ($script:filterActive) { Set-SearchOpen $true }
    $total = $editor.Rows.Count - [int]($editor.NewRowIndex -ge 0)
    $matchLabel.Text = "표시 $matchesCount / 전체 $total 행"
    $emptyMessage.Text = if ($errorsOnly -and -not $query) { '오류가 있는 행이 없습니다.' } else { '검색 결과가 없습니다.' }
    $emptyFilter.Visible = $script:filterActive -and $matchesCount -eq 0
    if ($emptyFilter.Visible) { $emptyFilter.BringToFront() }
    if ($KeepStatus) { return }
    if ($script:filterActive) {
        $status.Text = "필터 결과 $($matchesCount)행  ·  저장과 생성에는 전체 문장이 포함됩니다."
    } else {
        $status.Text = '전체 문장을 표시합니다.'
    }
}

function Reset-EditorFilter {
    if (-not ($script:filterActive -or $filterTimer.Enabled -or $searchBox.Text -or $errorCountLabel.Checked)) { return }
    $searchBox.Clear()
    if ($errorCountLabel.Checked) { $errorCountLabel.Checked = $false }
    else { Update-EditorFilter }
}

function Find-NextEditorRow([int]$direction = 1) {
    if ($filterTimer.Enabled) { Update-EditorFilter }
    if (-not $script:filterActive) { return }
    $visible = [Windows.Forms.DataGridViewElementStates]::Visible
    $rows = $editor.Rows
    $count = $rows.GetRowCount($visible)
    if (-not $count) { return }
    if ($direction -gt 0) {
        $index = $rows.GetNextRow([int]$editor.CurrentRow.Index, $visible)
        if ($index -lt 0) { $index = $rows.GetFirstRow($visible) }
    } else {
        $index = $rows.GetPreviousRow([int]$editor.CurrentRow.Index, $visible)
        if ($index -lt 0) { $index = $rows.GetLastRow($visible) }
    }
    $row = $rows[$index]
    $editor.ClearSelection()
    $editor.CurrentCell = $row.Cells[0]
    $row.Selected = $true
    $editor.FirstDisplayedScrollingRowIndex = $row.Index
    $status.Text = "검색 결과 $count 행  ·  현재 $($index + 1)행"
}

$filterTimer.Add_Tick({ Update-EditorFilter })
$searchBox.Add_TextChanged({ $filterTimer.Stop(); $filterTimer.Start() })
$errorCountLabel.Add_CheckedChanged({ Update-EditorFilter })
$clearSearchButton.Enabled = $false
$searchButton.Enabled = $false
$previousButton.Enabled = $false
$previousButton.Add_Click({ Find-NextEditorRow -1 })
$clearSearchButton.Add_Click({ Reset-EditorFilter; [void]$searchBox.Focus() })
$searchButton.Add_Click({ Find-NextEditorRow })
$searchBox.Add_KeyDown({
    param($sender, $e)
    if ($e.KeyCode -eq 'Enter' -and -not $e.Control) {
        if ($e.Shift) { Find-NextEditorRow -1 } else { Find-NextEditorRow }
        $e.SuppressKeyPress = $true
    } elseif ($e.KeyCode -eq 'Escape') {
        Reset-EditorFilter
        Set-SearchOpen $false
        [void]$editor.Focus()
        $e.SuppressKeyPress = $true
    }
})

function Invoke-EditorShortcut($e) {
    if ($script:atlasJob -or $e.Alt) { return }
    if ($e.Shift) {
        if ($e.Control -and $e.KeyCode -eq 'S') {
            $e.SuppressKeyPress = $true
            $saveAsButton.PerformClick()
        }
        return
    }
    if ($e.Modifiers -eq [Windows.Forms.Keys]::None -and $e.KeyCode -eq 'F5') {
        $target = $previewButton
    } elseif ($e.Control) {
        if ($e.KeyCode -eq 'Enter') {
            $target = $generateButton
        } else {
            switch ($e.KeyCode) {
                'S' { $target = $saveProjectButton }
                'O' { $target = $loadProjectButton }
                'F' { $target = $searchBox }
                'D' { $target = $duplicateButton }
                { $_ -in @('Z','Y') } {
                    # Leave text history to the focused editor.
                    if ($editor.IsCurrentCellInEditMode -or $form.ActiveControl -is [Windows.Forms.TextBoxBase] -or
                        $form.ActiveControl -is [Windows.Forms.NumericUpDown]) { return }
                    $target = if ($e.KeyCode -eq 'Z') { $undoButton } else { $redoButton }
                }
                default { return }
            }
        }
    } else { return }
    $e.SuppressKeyPress = $true
    if (-not $editor.EndEdit()) { return }
    if ($target -eq $searchBox) {
        Show-EditorSearch
    } else {
        $target.PerformClick()
    }
}

$form.KeyPreview = $true
$form.Add_KeyDown({ param($sender, $e) Invoke-EditorShortcut $e })
$previewShortcut = {
    param($sender, $e)
    if ($e.Control -and $e.KeyCode -eq 'Enter') { $e.IsInputKey = $true }
}
$editor.Add_PreviewKeyDown($previewShortcut)
$editor.Add_EditingControlShowing({
    param($sender, $e)
    $e.Control.Remove_PreviewKeyDown($previewShortcut)
    $e.Control.Add_PreviewKeyDown($previewShortcut)
})
$toolTip.SetToolTip($saveProjectButton, '현재 프로젝트 저장 (Ctrl+S)')
$toolTip.SetToolTip($saveAsButton, '다른 이름으로 저장 (Ctrl+Shift+S)')
$toolTip.SetToolTip($loadProjectButton, '프로젝트 열기 (Ctrl+O)')
$toolTip.SetToolTip($previewButton, '전체 문장을 검사하고 아틀라스를 미리 봅니다 (F5).')
$toolTip.SetToolTip($generateButton, '전체 문장을 검사하고 PNG와 JSON을 생성합니다 (Ctrl+Enter).')
