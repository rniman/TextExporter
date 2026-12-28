# Layout uses the existing controls so export, validation and saved settings share
# the same state. All dimensions below are WinForms logical layout units.
$form.SuspendLayout()
$form.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#F3F5F9')
$form.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#243047')
$originalControls = @($form.Controls)
$form.Controls.Clear()

function New-UiLabel([string]$text, [int]$width = 90) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $text
    $label.Size = New-Object System.Drawing.Size($width, 32)
    $label.TextAlign = 'MiddleLeft'
    $label.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    return $label
}

function New-UiRow($parent) {
    $row = New-Object System.Windows.Forms.FlowLayoutPanel
    $row.Dock = 'Top'
    $row.Height = 42
    $row.WrapContents = $false
    $row.Padding = New-Object System.Windows.Forms.Padding(0, 4, 0, 0)
    $parent.Controls.Add($row)
    $row.BringToFront()
    return $row
}

function Add-UiControl($parent, $control, [int]$width = 0) {
    $control.Dock = 'None'
    $control.Anchor = 'Top,Left'
    $control.Margin = New-Object System.Windows.Forms.Padding(0, 2, 10, 0)
    if ($width -gt 0) { $control.Width = $width }
    $parent.Controls.Add($control)
}

function Add-UiField($row, [string]$label, $control, [int]$width = 100) {
    $row.Controls.Add((New-UiLabel $label))
    Add-UiControl $row $control $width
}

$root = New-Object System.Windows.Forms.TableLayoutPanel
$root.Dock = 'Fill'
$root.Padding = New-Object System.Windows.Forms.Padding(20, 12, 20, 12)
$root.ColumnCount = 1
$root.RowCount = 4
$settingsHeight = 208
foreach ($height in @(48, $settingsHeight, 0, 96)) {
    $style = New-Object System.Windows.Forms.RowStyle
    if ($height -eq 0) { $style.SizeType = 'Percent'; $style.Height = 100 }
    else { $style.SizeType = 'Absolute'; $style.Height = $height }
    [void]$root.RowStyles.Add($style)
}
$form.Controls.Add($root)

$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Fill'
$title = New-UiLabel 'Text Atlas Exporter' 232
$title.Font = New-Object System.Drawing.Font('Segoe UI', 17, [System.Drawing.FontStyle]::Bold)
$title.Height = 36
$header.Controls.Add($title)
$projectLabel = New-UiLabel '새 프로젝트' 170
$projectLabel.Left = 238
$projectLabel.Top = 7
$projectLabel.Height = 24
$projectLabel.AutoEllipsis = $true
$projectLabel.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#52627B')
$header.Controls.Add($projectLabel)
$headerActions = New-Object System.Windows.Forms.FlowLayoutPanel
$headerActions.Dock = 'Right'
$saveAsButton = New-Object System.Windows.Forms.Button
$saveAsButton.Text = '다른 이름으로 저장'
$saveProjectButton.Text = '저장'
$loadProjectButton.Text = '열기'
$originalControls += $saveAsButton
$headerActions.Width = 474
$headerActions.WrapContents = $false
Add-UiControl $headerActions $settingsButton 94
Add-UiControl $headerActions $loadProjectButton 61
Add-UiControl $headerActions $saveProjectButton 61
Add-UiControl $headerActions $saveAsButton 128
Add-UiControl $headerActions $helpButton 80
$header.Controls.Add($headerActions)
$header.Add_Resize({ $projectLabel.Width = [Math]::Max(60, $header.Width - $headerActions.Width - $projectLabel.Left - 8) })
$root.Controls.Add($header, 0, 0)

$settingsHost = New-Object Windows.Forms.Panel
$settingsHost.Dock = 'Fill'
$settingsHost.Margin = [Windows.Forms.Padding]::new(0, 6, 0, 12)
$settingsTabs = New-Object System.Windows.Forms.TabControl
$settingsTabs.Dock = 'Fill'
$settingsHost.Controls.Add($settingsTabs)
$settingsTabs.Padding = New-Object System.Drawing.Point(18, 7)
$settingsTabs.Add_DrawItem({
    param($sender,$e)
    if ($e.Index -lt 0) { return }
    $selected = $sender.SelectedIndex -eq $e.Index
    $bg = if ($selected) { $palette.Panel } else { $palette.Bar }
    $fg = if ($selected) { $palette.Accent } else { $palette.Text }
    $brush = [Drawing.SolidBrush]::new($bg)
    try {
        $e.Graphics.FillRectangle($brush, $e.Bounds)
        [Windows.Forms.TextRenderer]::DrawText($e.Graphics, $sender.TabPages[$e.Index].Text, $sender.Font,
            $e.Bounds, $fg, [Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter')
    } finally { $brush.Dispose() }
})
function New-SettingsTab([string]$title) {
    $page = New-Object System.Windows.Forms.TabPage
    $page.Text = $title
    $page.BackColor = [System.Drawing.Color]::White
    $page.Padding = New-Object System.Windows.Forms.Padding(14, 8, 10, 8)
    $page.AutoScroll = $true
    [void]$settingsTabs.TabPages.Add($page)
    return $page
}
$textTab = New-SettingsTab '01  글꼴과 문장'
$row = New-UiRow $textTab
Add-UiField $row '폰트' $fontCombo 430
Add-UiControl $row $addFontButton 70
Add-UiControl $row $deleteFontButton 70
Add-UiControl $row $openFontsButton 100
$row = New-UiRow $textTab
Add-UiField $row '크기 (px)' $fontSize 66
$colorButton.TextAlign = 'MiddleLeft'
Add-UiControl $row $colorButton 88
Add-UiControl $row $colorBox 96
$opacity = New-Object System.Windows.Forms.NumericUpDown
$opacity.Maximum = 255
$opacity.Value = 255
$opacity.AccessibleName = '글자 불투명도'
$toolTip.SetToolTip($opacity, '불투명도는 0(투명)부터 255(불투명)까지입니다.')
$row.Controls.Add((New-UiLabel '알파' 32))
Add-UiControl $row $opacity 58
$row.Controls.Add((New-UiLabel '문장 정렬' 60))
Add-UiControl $row $textAlignment 95
$row.Controls.Add((New-UiLabel '줄 간격 (px)' 75))
Add-UiControl $row $lineSpacing 58
$row = New-UiRow $textTab
Add-UiField $row '문장 영역' $spriteSizeMode 130
Add-UiField $row '폭 (px)' $spriteWidth 80
Add-UiField $row '높이 (px)' $spriteHeight 80
Add-UiField $row '세로 정렬' $verticalAlignment 130

$atlasTab = New-SettingsTab '02  아틀라스 배치'
$row = New-UiRow $atlasTab
Add-UiField $row '아틀라스 폭' $atlasWidth 100
Add-UiField $row '최대 높이' $maxAtlasHeight 100
Add-UiField $row '패딩 (px)' $padding 80
$row = New-UiRow $atlasTab
Add-UiField $row '배치 방식' $atlasLayout 190
Add-UiControl $row $trimAtlasWidth 140
Add-UiControl $row $powerOfTwo 230
$row = New-UiRow $atlasTab
$row.Controls.Add((New-UiLabel '최대 높이를 넘으면 여러 페이지로 나누어 생성합니다. 패딩은 문장 사이의 투명 여백입니다.' 820))

$qualityTab = New-SettingsTab '03  렌더링과 출력'
$row = New-UiRow $qualityTab
Add-UiField $row '알파 방식' $alphaMode 190
Add-UiField $row '품질 배율' $renderScale 90
Add-UiField $row '색상 확장' $colorBleed 80
$row = New-UiRow $qualityTab
Add-UiControl $row $individual 220
Add-UiControl $row $generateMipmaps 220
$row = New-UiRow $qualityTab
$row.Controls.Add((New-UiLabel '알파 방식은 엔진의 블렌드 설정과 일치시켜 주세요. 품질 배율을 높이면 출력 해상도가 커집니다.' 850))
$root.Controls.Add($settingsHost, 0, 1)

$workspaceBar = New-Object Windows.Forms.FlowLayoutPanel
$workspaceBar.Size = [Drawing.Size]::new(445, 32)
$workspaceBar.WrapContents = $false
$settingsHost.Controls.Add($workspaceBar)
$workspaceBar.BringToFront()
$settingsHost.Add_Resize({ $workspaceBar.Left = $settingsHost.ClientSize.Width - $workspaceBar.Width })
$workspaceBar.Left = $settingsHost.ClientSize.Width - $workspaceBar.Width
$presetBox = New-Object Windows.Forms.ComboBox
$presetBox.DropDownStyle = 'DropDownList'
$presetBox.AccessibleName = '설정 프리셋'
$presetBox.DropDownWidth = 260
$presetBox.Width = 136
$presetBox.Margin = [Windows.Forms.Padding]::new(0,4,6,0)
$workspaceBar.Controls.Add($presetBox)
function New-WorkspaceButton([string]$caption, [int]$width, [string]$hint) {
    $button = New-Object Windows.Forms.Button
    $button.Text = $caption
    $button.Size = [Drawing.Size]::new($width, 30)
    $button.Margin = [Windows.Forms.Padding]::new(0,0,6,0)
    $button.Cursor = 'Hand'
    $button.FlatStyle = 'Flat'
    $toolTip.SetToolTip($button, $hint)
    $workspaceBar.Controls.Add($button)
    return $button
}
$applyPreset = New-WorkspaceButton '적용' 48 '선택한 프리셋의 글꼴, 배치, 렌더링 옵션을 적용합니다.'
$savePreset = New-WorkspaceButton '프리셋 저장' 90 '문장과 출력 폴더를 제외한 설정을 저장합니다.'
$deletePreset = New-WorkspaceButton '삭제' 48 '선택한 개인 프리셋을 삭제합니다.'
$themeButton = New-WorkspaceButton '다크 모드' 92 '화면 테마를 바꿉니다. 출력 색상에는 영향이 없습니다.'

function Set-SettingsCollapsed([bool]$collapsed) {
    $root.SuspendLayout()
    try {
        $settingsHost.Visible = -not $collapsed
        $root.RowStyles[1].Height = if ($collapsed) { 0 } else { $settingsHeight }
        $settingsButton.Text = if ($collapsed) { '설정 펼치기' } else { '설정 접기' }
    } finally {
        $root.ResumeLayout($true)
    }
}
$settingsButton.Add_Click({ Set-SettingsCollapsed ($root.RowStyles[1].Height -gt 0) })

$editorPanel = New-Object System.Windows.Forms.Panel
$editorPanel.Dock = 'Fill'
$editorPanel.Margin = New-Object System.Windows.Forms.Padding(0)
$editor.Dock = 'Fill'
$editorPanel.Controls.Add($editor)
$editActions = New-Object System.Windows.Forms.TableLayoutPanel
$editActions.Dock = 'Top'
$editActions.Height = 46
$editActions.RowCount = 1
$toolbarWidths = @(0, 99, 83, 83, 68, 60, 60, 81, 97, 102)
$editActions.ColumnCount = $toolbarWidths.Count
foreach ($width in $toolbarWidths) {
    $style = New-Object System.Windows.Forms.ColumnStyle
    if ($width -eq 0) { $style.SizeType = 'Percent'; $style.Width = 100 }
    else { $style.SizeType = 'Absolute'; $style.Width = $width }
    [void]$editActions.ColumnStyles.Add($style)
}
$editorPanel.Controls.Add($editActions)
$editorTitle = New-UiLabel '문장 0개' 110
$editorTitle.Font = New-Object System.Drawing.Font('Malgun Gothic', 11, [System.Drawing.FontStyle]::Bold)
$errorCountLabel = New-Object System.Windows.Forms.CheckBox
$errorCountLabel.Appearance = 'Button'
$errorCountLabel.FlatStyle = 'Flat'
$errorCountLabel.FlatAppearance.BorderColor = [Drawing.ColorTranslator]::FromHtml('#D4DBE5')
$errorCountLabel.FlatAppearance.CheckedBackColor = [Drawing.ColorTranslator]::FromHtml('#FFE2D9')
$errorCountLabel.BackColor = [Drawing.Color]::White
$errorCountLabel.TextAlign = 'MiddleCenter'
$errorCountLabel.Height = 32
$errorCountLabel.AccessibleName = '오류만 보기'
$toolTip.SetToolTip($errorCountLabel, '입력 또는 렌더링 오류가 있는 행만 봅니다. 다시 누르면 필터가 해제됩니다.')
function New-EditorButton([string]$text, [string]$hint) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $text
    $toolTip.SetToolTip($button, $hint)
    return $button
}
$undoButton = New-EditorButton '실행 취소' '마지막 문장 편집을 취소합니다 (Ctrl+Z).'
$undoButton.Enabled = $false
$duplicateButton = New-EditorButton '복제' '선택한 행을 새 ID로 복제합니다 (Ctrl+D).'
$clearSearchButton = New-EditorButton '×' '검색어와 오류 필터를 모두 지웁니다 (Esc).'
$clearSearchButton.AccessibleName = '검색과 필터 지우기'
$redoButton = New-EditorButton '다시 실행' '취소한 문장 편집을 다시 실행합니다 (Ctrl+Y).'
$redoButton.Enabled = $false
$searchToggle = New-EditorButton '검색  Ctrl+F' '검색창을 펼치거나 닫습니다.'
$previousButton = New-EditorButton '이전' '이전 검색 결과로 이동합니다 (Shift+Enter).'
$resetFilterButton = New-EditorButton '필터 초기화' '전체 문장을 다시 표시합니다.'
$originalControls += @($undoButton, $redoButton, $duplicateButton, $clearSearchButton, $previousButton, $searchToggle, $resetFilterButton)
$deleteRowButton.Text = '삭제'
$searchButton.Text = '다음'
foreach ($control in @($editorTitle, $errorCountLabel, $undoButton, $redoButton, $addRowButton, $duplicateButton, $deleteRowButton,
                        $loadButton, $exportButton, $searchToggle)) {
    $control.Anchor = 'Left,Right'
    $control.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 6)
    $editActions.Controls.Add($control)
}
$searchToggle.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 6)
$searchRow = New-Object Windows.Forms.TableLayoutPanel
$searchRow.Dock = 'Top'
$searchRow.Height = 40
$searchRow.Visible = $false
$searchRow.RowCount = 1
$searchRow.ColumnCount = 6
foreach ($width in @(100, 0, 42, 172, 66, 58)) {
    if ($width) { [void]$searchRow.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', $width)) }
    else { [void]$searchRow.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent', 100)) }
}
$searchLabel = New-UiLabel 'ID 또는 문장'
$matchLabel = New-UiLabel ''
$matchLabel.TextAlign = 'MiddleCenter'
foreach ($control in @($searchLabel, $searchBox, $clearSearchButton, $matchLabel, $previousButton, $searchButton)) {
    $control.Anchor = 'Left,Right'
    $control.Margin = [Windows.Forms.Padding]::new(0, 0, 8, 6)
    $searchRow.Controls.Add($control)
}
$searchButton.Margin = [Windows.Forms.Padding]::new(0, 0, 0, 6)
$editorPanel.Controls.Add($searchRow)
$searchRow.BringToFront()
$emptyFilter = New-Object Windows.Forms.FlowLayoutPanel
$emptyFilter.Size = [Drawing.Size]::new(320, 36)
$emptyFilter.BackColor = [Drawing.Color]::White
$emptyFilter.Visible = $false
$emptyMessage = New-UiLabel '검색 결과가 없습니다.' 194
$emptyMessage.TextAlign = 'MiddleCenter'
$resetFilterButton.Width = 108
$emptyFilter.Controls.AddRange(@($emptyMessage, $resetFilterButton))
$editor.Controls.Add($emptyFilter)
$editor.Add_Resize({
    $emptyFilter.Left = [Math]::Max(0, ($editor.Width - $emptyFilter.Width) / 2)
    $emptyFilter.Top = [Math]::Max($editor.ColumnHeadersHeight, ($editor.Height + $editor.ColumnHeadersHeight - $emptyFilter.Height) / 2)
})
$searchBox.AccessibleName = 'ID 또는 문장 검색'
$toolTip.SetToolTip($searchBox, 'ID 또는 문장으로 목록을 좁힙니다 (Ctrl+F). Enter는 다음, Shift+Enter는 이전 결과입니다.')
$toolTip.SetToolTip($searchButton, '다음 검색 결과로 이동합니다 (Enter).')
$editor.BringToFront()
$root.Controls.Add($editorPanel, 0, 2)

$footer = New-Object System.Windows.Forms.TableLayoutPanel
$footer.Dock = 'Fill'
$footer.Margin = New-Object System.Windows.Forms.Padding(0, 8, 0, 0)
$footer.ColumnCount = 4
$footer.RowCount = 2
[void]$footer.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute', 38))
[void]$footer.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100))
foreach ($width in @(86, 0, 165, 170)) {
    $style = New-Object System.Windows.Forms.ColumnStyle
    if ($width -eq 0) { $style.SizeType = 'Percent'; $style.Width = 100 }
    else { $style.SizeType = 'Absolute'; $style.Width = $width }
    [void]$footer.ColumnStyles.Add($style)
}
$folderLabel = New-UiLabel '출력 폴더'
$folderLabel.Anchor = 'Left'
$footer.Controls.Add($folderLabel, 0, 0)
$outputBox.Anchor = 'Left,Right'
$outputBox.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
$footer.Controls.Add($outputBox, 1, 0)
$footer.SetColumnSpan($outputBox, 2)
$folderActions = New-Object System.Windows.Forms.FlowLayoutPanel
$folderActions.Dock = 'Fill'
$folderActions.Margin = New-Object System.Windows.Forms.Padding(0)
Add-UiControl $folderActions $outputButton 75
Add-UiControl $folderActions $openOutputButton 85
$openOutputButton.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 0)
$footer.Controls.Add($folderActions, 3, 0)
$status.Dock = 'Fill'
$status.AutoEllipsis = $true
$status.Margin = New-Object System.Windows.Forms.Padding(0, 2, 12, 0)
$statusPanel = New-Object System.Windows.Forms.Panel
$statusPanel.Dock = 'Fill'
$progressBar = New-Object System.Windows.Forms.ProgressBar
$progressBar.Dock = 'Bottom'
$progressBar.Height = 7
$progressBar.Style = 'Marquee'
$progressBar.MarqueeAnimationSpeed = 0
$progressBar.Visible = $false
$statusPanel.Controls.Add($status)
$statusPanel.Controls.Add($progressBar)
$footer.Controls.Add($statusPanel, 0, 1)
$footer.SetColumnSpan($statusPanel, 2)
$actionRow = New-Object System.Windows.Forms.FlowLayoutPanel
$actionRow.Dock = 'Fill'
$actionRow.FlowDirection = 'RightToLeft'
$actionRow.WrapContents = $false
$actionRow.Margin = New-Object System.Windows.Forms.Padding(0)
$actionRow.Padding = New-Object System.Windows.Forms.Padding(0, 5, 0, 0)
Add-UiControl $actionRow $generateButton 155
$generateButton.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 0)
Add-UiControl $actionRow $previewButton 150
$footer.Controls.Add($actionRow, 2, 1)
$footer.SetColumnSpan($actionRow, 2)
$root.Controls.Add($footer, 0, 3)

foreach ($control in $originalControls) {
    if ($control -is [System.Windows.Forms.Button]) {
        $control.FlatStyle = 'Flat'
        $control.FlatAppearance.BorderColor = [System.Drawing.ColorTranslator]::FromHtml('#D4DBE5')
        $control.BackColor = [System.Drawing.Color]::White
        $control.Height = 32
        $control.Cursor = [System.Windows.Forms.Cursors]::Hand
    }
    if ($null -eq $control.Parent) { $control.Dispose() }
}
$generateButton.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#2563EB')
$generateButton.ForeColor = [System.Drawing.Color]::White
$generateButton.FlatAppearance.BorderSize = 0
$generateButton.Height = 36
$previewButton.Height = 36
$editor.BorderStyle = 'None'
$editor.EnableHeadersVisualStyles = $false
$editor.ColumnHeadersDefaultCellStyle.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#E8EDF5')
$editor.ColumnHeadersDefaultCellStyle.ForeColor = $form.ForeColor
$editor.RowHeadersDefaultCellStyle.BackColor = $editor.ColumnHeadersDefaultCellStyle.BackColor
$editor.RowHeadersDefaultCellStyle.ForeColor = $form.ForeColor
$editor.RowHeadersDefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(0)
$editor.ColumnHeadersDefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(10, 5, 10, 5)
$editor.ColumnHeadersHeightSizeMode = 'DisableResizing'
$editor.ColumnHeadersHeight = 38
$editor.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(10, 6, 10, 6)
$editor.DefaultCellStyle.SelectionBackColor = [System.Drawing.ColorTranslator]::FromHtml('#DBEAFE')
$editor.DefaultCellStyle.SelectionForeColor = [System.Drawing.ColorTranslator]::FromHtml('#163D78')
$editor.GridColor = [System.Drawing.ColorTranslator]::FromHtml('#E4E9F1')
$idColumn.FillWeight = 30
$textColumn.FillWeight = 70
$form.ResumeLayout($true)
