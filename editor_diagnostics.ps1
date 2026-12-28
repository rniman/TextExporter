# Row numbers in diagnostics are 1-based grid positions, never filtered indices.
$script:inputIssues = @()
$script:renderIssues = @()
$script:renderState = 'pending'
$script:resultsExpanded = $false
$script:inputErrorRows = [Collections.Generic.HashSet[int]]::new()

$resultsPanel = New-Object Windows.Forms.Panel
$resultsPanel.Dock = 'Bottom'
$resultsPanel.Height = 34
$resultsPanel.BackColor = [Drawing.ColorTranslator]::FromHtml('#E8EDF5')
$editorPanel.Controls.Add($resultsPanel)
$editor.BringToFront()

$resultsHeader = New-Object Windows.Forms.Panel
$resultsHeader.Dock = 'Top'
$resultsHeader.Height = 34
$resultsPanel.Controls.Add($resultsHeader)
$inputSummary = New-UiLabel '' 145
$inputSummary.Left = 12
$renderSummary = New-UiLabel '' 310
$renderSummary.Left = 164
$resultsToggle = New-Object Windows.Forms.Button
$resultsToggle.Dock = 'Right'
$resultsToggle.Width = 150
$resultsToggle.FlatStyle = 'Flat'
$resultsToggle.FlatAppearance.BorderSize = 0
$resultsToggle.ForeColor = [Drawing.ColorTranslator]::FromHtml('#174BAE')
$resultsToggle.Cursor = [Windows.Forms.Cursors]::Hand
$resultsHeader.Controls.AddRange(@($inputSummary, $renderSummary, $resultsToggle))

$resultsList = New-Object Windows.Forms.ListView
$resultsList.AccessibleName = '검사 결과. 항목을 클릭하거나 Enter를 눌러 이동하세요.'
$resultsList.Dock = 'Fill'
$resultsList.View = 'Details'
$resultsList.HeaderStyle = 'None'
$resultsList.BorderStyle = 'None'
$resultsList.FullRowSelect = $true
$resultsList.HideSelection = $false
$resultsList.MultiSelect = $false
$resultsList.ShowItemToolTips = $true
$resultsList.UseCompatibleStateImageBehavior = $false
$resultIcons = New-Object Windows.Forms.ImageList
$resultIcons.ColorDepth = 'Depth32Bit'
$resultIcons.ImageSize = [Drawing.Size]::new(20, 20)
$resultIcons.Images.Add([Drawing.SystemIcons]::Error)
$resultIcons.Images.Add([Drawing.SystemIcons]::Warning)
$resultsList.SmallImageList = $resultIcons
$form.Add_Disposed({ $resultIcons.Dispose() })
[void]$resultsList.Columns.Add('구분', 112)
[void]$resultsList.Columns.Add('위치', 118)
[void]$resultsList.Columns.Add('ID', 160)
[void]$resultsList.Columns.Add('내용', 300)
$resultsPanel.Controls.Add($resultsList)
$resultsList.BringToFront()
function Resize-ResultsPanel {
    # Leave at least three single-line rows visible even at the minimum window size.
    $available = $editorPanel.Height - $editActions.Height - 140
    if ($searchRow.Visible) { $available -= $searchRow.Height }
    $capacity = [Math]::Max(1, [Math]::Min(5, [Math]::Floor(($available - 35) / 22)))
    $resultsPanel.Height = if ($script:resultsExpanded) {
        35 + 22 * [Math]::Min([int]$capacity, $resultsList.Items.Count)
    } else { 34 }
    if ($script:resultsExpanded) { $resultsList.Columns[3].Width = -2 }
}
$editorPanel.Add_Resize({ Resize-ResultsPanel })

# Keys match the renderer option names. A row-specific issue can also point to a tab.
$diagnosticFields = @{
    font_path = $fontCombo; font_size = $fontSize; text_color = $colorBox
    text_alignment = $textAlignment; line_spacing = $lineSpacing
    sprite_size_mode = $spriteSizeMode; sprite_width = $spriteWidth
    sprite_height = $spriteHeight; vertical_alignment = $verticalAlignment
    atlas_width = $atlasWidth; max_atlas_height = $maxAtlasHeight
    padding = $padding; layout_mode = $atlasLayout
    alpha_mode = $alphaMode; render_scale = $renderScale; color_bleed = $colorBleed
}

function Update-ResultsList {
    $issues = @($script:inputIssues) + @($script:renderIssues)
    $resultsToggle.Enabled = $issues.Count -gt 0
    if (-not $issues.Count) { $script:resultsExpanded = $false }
    $resultsToggle.Text = if ($script:resultsExpanded) { '검사 결과 접기  ▴' } else { '검사 결과 보기  ▾' }
    $resultsList.BeginUpdate()
    try {
        $resultsList.Items.Clear()
        $resultsList.Visible = $script:resultsExpanded
        if (-not $script:resultsExpanded) { return }
        foreach ($issue in $issues) {
            $warning = $issue.severity -eq 'warning'
            $label = if ($warning) { '경고' } elseif ($issue.field -in @('id','text')) { '입력 오류' } else { '렌더링 오류' }
            $item = [Windows.Forms.ListViewItem]::new($label, [int]$warning)
            $item.Tag = $issue
            $item.UseItemStyleForSubItems = $false
            $item.ForeColor = if ($warning) { [Drawing.Color]::SaddleBrown } else { [Drawing.Color]::Firebrick }
            $id = ''
            $location = '문장 목록'
            if ($issue.row) {
                $column = if ($issue.field -eq 'id') { 'ID' } else { '문장' }
                $location = "$($issue.row)행 · $column"
                $id = [string]$editor.Rows[$issue.row - 1].Cells['Id'].Value
            } elseif ($diagnosticFields.ContainsKey($issue.field)) {
                $location = $diagnosticFields[$issue.field].Parent.Parent.Text
            }
            [void]$item.SubItems.Add($location)
            [void]$item.SubItems.Add($id)
            [void]$item.SubItems.Add($issue.message)
            $item.ToolTipText = "$location  $id  $($issue.message)"
            [void]$resultsList.Items.Add($item)
        }
    } finally {
        $resultsList.EndUpdate()
        Resize-ResultsPanel
    }
}

function Update-CheckSummary {
    $inputSummary.Text = if ($script:inputIssues.Count) { "입력 오류 $($script:inputIssues.Count)건" } else { '입력 정상' }
    $inputSummary.ForeColor = if ($script:inputIssues.Count) { [Drawing.Color]::Firebrick } else { [Drawing.Color]::DarkGreen }
    $renderSummary.ForeColor = [Drawing.Color]::DarkSlateGray
    $renderSummary.Text = switch ($script:renderState) {
        'running' { '렌더링 검사 중…' }
        'passed' { $renderSummary.ForeColor = [Drawing.Color]::DarkGreen; '렌더링 검사 통과' }
        'failed' { $renderSummary.ForeColor = [Drawing.Color]::Firebrick; '렌더링 검사 실패' }
        'checked' {
            $warnings = @($script:renderIssues | Where-Object severity -eq 'warning').Count
            $errors = $script:renderIssues.Count - $warnings
            $renderSummary.ForeColor = if ($errors) { [Drawing.Color]::Firebrick } else { [Drawing.Color]::SaddleBrown }
            "렌더링 오류 $($errors)건   ·   경고 $($warnings)건"
        }
        default { '렌더링 검사 필요' }
    }
    $script:invalidRows = [Collections.Generic.HashSet[int]]::new($script:inputErrorRows)
    foreach ($issue in $script:renderIssues) {
        if ($issue.row -and $issue.severity -eq 'error') { [void]$script:invalidRows.Add($issue.row - 1) }
    }
    $errorCountLabel.Text = "오류 $($script:invalidRows.Count)행"
    $errorCountLabel.ForeColor = if ($script:invalidRows.Count) { [Drawing.Color]::Firebrick } else { [Drawing.Color]::DarkSlateGray }
    if ($script:filterActive -and -not $script:atlasJob) { $filterTimer.Start() }
    Update-ResultsList
}

function Reset-RenderCheck {
    Update-ProjectIndicator
    if ($script:renderState -in @('checked','passed','failed')) {
        $status.Text = '문장이나 설정이 바뀌었습니다. 미리보기 또는 생성으로 다시 검사하세요.'
    }
    $script:renderState = 'pending'
    $script:renderIssues = @()
    Update-CheckSummary
}

function Test-EditorInput {
    if (-not $editor.EndEdit()) { return $false }
    if (-not $script:inputIssues.Count) { return $true }
    $script:resultsExpanded = $true
    Update-ResultsList
    $status.Text = '입력 오류를 먼저 수정하세요. 검사 결과를 클릭하면 해당 위치로 이동합니다.'
    return $false
}

function Show-DiagnosticTarget($issue) {
    if (-not $issue -or $script:atlasJob) { return }
    $control = $diagnosticFields[$issue.field]
    if ($control) {
        Set-SettingsCollapsed $false
        $settingsTabs.SelectedTab = $control.Parent.Parent
        [void]$control.Focus()
    }
    if ($issue.row) {
        $row = $editor.Rows[$issue.row - 1]
        if (-not $row.Visible) { Reset-EditorFilter }
        $editor.ClearSelection()
        $column = if ($issue.field -eq 'id') { 'Id' } else { 'Text' }
        $editor.CurrentCell = $row.Cells[$column]
        $row.Selected = $true
        $editor.FirstDisplayedScrollingRowIndex = $row.Index
        [void]$editor.Focus()
    } elseif (-not $control) {
        Reset-EditorFilter
        $editor.CurrentCell = $editor.Rows[0].Cells['Id']
        [void]$editor.Focus()
    }
    $status.Text = $issue.message
}

$resultsToggle.Add_Click({
    $script:resultsExpanded = -not $script:resultsExpanded
    Update-ResultsList
})
$resultsList.Add_MouseClick({
    param($sender, $e)
    $item = $sender.GetItemAt($e.X, $e.Y)
    if ($item) { Show-DiagnosticTarget $item.Tag }
})
$resultsList.Add_KeyDown({
    param($sender, $e)
    if ($e.KeyCode -eq 'Enter' -and $sender.SelectedItems.Count) {
        $e.SuppressKeyPress = $true
        Show-DiagnosticTarget $sender.SelectedItems[0].Tag
    }
})

foreach ($fieldControl in $diagnosticFields.Values) {
    if ($fieldControl -is [Windows.Forms.NumericUpDown]) { $fieldControl.Add_ValueChanged({ Reset-RenderCheck }) }
    elseif ($fieldControl -is [Windows.Forms.ComboBox]) { $fieldControl.Add_SelectedIndexChanged({ Reset-RenderCheck }) }
    else { $fieldControl.Add_TextChanged({ Reset-RenderCheck }) }
}
foreach ($toggle in @($trimAtlasWidth, $powerOfTwo, $generateMipmaps, $individual)) {
    $toggle.Add_CheckedChanged({ Reset-RenderCheck })
}
