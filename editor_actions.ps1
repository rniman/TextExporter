# Editor history holds individual cell edits and snapshots for structural changes.
$script:undoHistory = New-Object 'System.Collections.Generic.List[object]'
$script:pendingEdit = $null
$script:filterActive = $false
$filterTimer = New-Object System.Windows.Forms.Timer
$filterTimer.Interval = 160
$form.Add_Disposed({ $filterTimer.Dispose() })

function Push-EditorUndo($change) {
    if ($script:undoHistory.Count -ge 30) { $script:undoHistory.RemoveAt(0) }
    $script:undoHistory.Add($change)
    $undoButton.Enabled = $true
}

function Get-EditorRowsSnapshot {
    # Preserve whitespace, blank rows and literal escape sequences exactly.
    foreach ($row in $editor.Rows) {
        if (-not $row.IsNewRow) {
            [PSCustomObject]@{ id = [string]$row.Cells[0].Value; text = [string]$row.Cells[1].Value }
        }
    }
}

function Save-EditorRows {
    Push-EditorUndo @{
        Rows = @(Get-EditorRowsSnapshot)
        Index = [int]$editor.CurrentCell.RowIndex
        Column = [int]$editor.CurrentCell.ColumnIndex
    }
}

function Undo-EditorChange {
    if (-not $editor.EndEdit() -or -not $script:undoHistory.Count) { return }
    Reset-EditorFilter
    $last = $script:undoHistory.Count - 1
    $change = $script:undoHistory[$last]
    if ($change.ContainsKey('Rows')) {
        Set-EditorEntries $change.Rows
    } elseif ($change.NewRow) {
        Invoke-EditorBatch { $editor.Rows.RemoveAt($change.Index) }
    } else {
        $editor.Rows[$change.Index].Cells[$change.Column].Value = $change.Value
    }
    $script:undoHistory.RemoveAt($last)
    $undoButton.Enabled = $script:undoHistory.Count -gt 0
    $editor.CurrentCell = $editor.Rows[$change.Index].Cells[$change.Column]
    [void]$editor.Focus()
    $status.Text = '마지막 문장 편집을 취소했습니다.'
}

$undoButton.Add_Click({ Undo-EditorChange })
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

function Update-EditorFilter([switch]$KeepStatus) {
    if ($script:atlasJob) { $filterTimer.Stop(); return }
    # Don't hide or move the current row while DataGridView is committing an edit.
    if ($editor.IsCurrentCellInEditMode) { $filterTimer.Start(); return }
    $filterTimer.Stop()
    $query = $searchBox.Text.Trim()
    $errorsOnly = $errorCountLabel.Checked
    $script:filterActive = [bool]($query -or $errorsOnly)
    $editor.SuspendLayout()
    try {
        # The placeholder row isn't an edit and must not invalidate a render check.
        $script:changingFilter = $true
        $editor.AllowUserToAddRows = -not $script:filterActive
        $matchesCount = 0
        $first = $null
        foreach ($row in $editor.Rows) {
            if ($row.IsNewRow) { continue }
            $visible = (-not $errorsOnly -or $script:invalidRows.Contains($row.Index)) -and (
                -not $query -or
                ([string]$row.Cells[0].Value).IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                ([string]$row.Cells[1].Value).IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -ge 0
            )
            if ($visible) {
                if (-not $first) { $first = $row }
                $matchesCount++
            } elseif ($row.Selected) { $row.Selected = $false }
            if ($row.Visible -ne $visible) { $row.Visible = $visible }
        }
        if ($first -and (-not $editor.CurrentRow -or -not $editor.CurrentRow.Visible)) {
            $editor.CurrentCell = $first.Cells[0]
        }
    } finally {
        $script:changingFilter = $false
        $editor.ResumeLayout($true)
    }
    $filterTimer.Stop()
    $searchButton.Enabled = $script:filterActive -and $matchesCount -gt 0
    $clearSearchButton.Enabled = $script:filterActive -or $searchBox.Text.Length -gt 0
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
    $rows = @($editor.Rows | Where-Object { $_.Visible -and -not $_.IsNewRow })
    if (-not $rows.Count) { return }
    $position = [array]::IndexOf($rows, $editor.CurrentRow)
    $position = ($position + $direction + $rows.Count) % $rows.Count
    $row = $rows[$position]
    $editor.ClearSelection()
    $editor.CurrentCell = $row.Cells[0]
    $row.Selected = $true
    $editor.FirstDisplayedScrollingRowIndex = $row.Index
    $status.Text = "검색 결과 $($position + 1)/$($rows.Count)  ·  $($row.Index + 1)행"
}

$filterTimer.Add_Tick({ Update-EditorFilter })
$searchBox.Add_TextChanged({ $filterTimer.Stop(); $filterTimer.Start() })
$errorCountLabel.Add_CheckedChanged({ Update-EditorFilter })
$clearSearchButton.Enabled = $false
$searchButton.Enabled = $false
$clearSearchButton.Add_Click({ Reset-EditorFilter; [void]$searchBox.Focus() })
$searchButton.Add_Click({ Find-NextEditorRow })
$searchBox.Add_KeyDown({
    param($sender, $e)
    if ($e.KeyCode -eq 'Enter' -and -not $e.Control) {
        if ($e.Shift) { Find-NextEditorRow -1 } else { Find-NextEditorRow }
        $e.SuppressKeyPress = $true
    } elseif ($e.KeyCode -eq 'Escape') {
        Reset-EditorFilter
        $e.SuppressKeyPress = $true
    }
})

function Invoke-EditorShortcut($e) {
    if ($script:atlasJob -or $e.Alt -or $e.Shift) { return }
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
                'Z' {
                    # Leave undo to native text controls while typing.
                    if ($editor.IsCurrentCellInEditMode -or $form.ActiveControl -is [Windows.Forms.TextBoxBase] -or
                        $form.ActiveControl -is [Windows.Forms.NumericUpDown]) { return }
                    $target = $undoButton
                }
                default { return }
            }
        }
    } else { return }
    $e.SuppressKeyPress = $true
    if (-not $editor.EndEdit()) { return }
    if ($target -eq $searchBox) {
        [void]$searchBox.Focus()
        $searchBox.SelectAll()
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
$toolTip.SetToolTip($saveProjectButton, '프로젝트 저장 (Ctrl+S)')
$toolTip.SetToolTip($loadProjectButton, '프로젝트 열기 (Ctrl+O)')
$toolTip.SetToolTip($previewButton, '전체 문장을 검사하고 아틀라스를 미리 봅니다 (F5).')
$toolTip.SetToolTip($generateButton, '전체 문장을 검사하고 PNG와 JSON을 생성합니다 (Ctrl+Enter).')
