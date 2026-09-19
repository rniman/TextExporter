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
foreach ($height in @(68, 208, 0, 108)) {
    $style = New-Object System.Windows.Forms.RowStyle
    if ($height -eq 0) { $style.SizeType = 'Percent'; $style.Height = 100 }
    else { $style.SizeType = 'Absolute'; $style.Height = $height }
    [void]$root.RowStyles.Add($style)
}
$form.Controls.Add($root)

$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Fill'
$title = New-UiLabel 'Text Atlas Exporter' 400
$title.Font = New-Object System.Drawing.Font('Segoe UI', 19, [System.Drawing.FontStyle]::Bold)
$title.Height = 36
$header.Controls.Add($title)
$subtitle = New-UiLabel '문장을 편집하고, 게임에 사용할 PNG 텍스처와 UV 데이터를 만드세요.' 600
$subtitle.Top = 36
$subtitle.Height = 24
$subtitle.ForeColor = [System.Drawing.Color]::SlateGray
$header.Controls.Add($subtitle)
$headerActions = New-Object System.Windows.Forms.FlowLayoutPanel
$headerActions.Dock = 'Right'
$headerActions.Width = 340
$headerActions.Padding = New-Object System.Windows.Forms.Padding(0, 10, 0, 0)
Add-UiControl $headerActions $loadProjectButton 112
Add-UiControl $headerActions $saveProjectButton 112
Add-UiControl $headerActions $helpButton 86
$header.Controls.Add($headerActions)
$root.Controls.Add($header, 0, 0)

$settingsTabs = New-Object System.Windows.Forms.TabControl
$settingsTabs.Dock = 'Fill'
$settingsTabs.Margin = New-Object System.Windows.Forms.Padding(0, 6, 0, 12)
$settingsTabs.Padding = New-Object System.Drawing.Point(18, 7)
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
Add-UiField $row '크기 (px)' $fontSize 80
Add-UiControl $row $colorButton 80
Add-UiControl $row $colorBox 110
Add-UiField $row '문장 정렬' $textAlignment 130
Add-UiField $row '줄 간격 (px)' $lineSpacing 70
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
$root.Controls.Add($settingsTabs, 0, 1)

$editorPanel = New-Object System.Windows.Forms.Panel
$editorPanel.Dock = 'Fill'
$editorPanel.Margin = New-Object System.Windows.Forms.Padding(0)
$editor.Dock = 'Fill'
$editorPanel.Controls.Add($editor)
$editActions = New-UiRow $editorPanel
$editActions.Height = 42
Add-UiControl $editActions $addRowButton 88
Add-UiControl $editActions $deleteRowButton 98
Add-UiControl $editActions $loadButton 150
Add-UiControl $editActions $exportTxtButton 116
Add-UiControl $editActions $exportJsonButton 122
$editActions.Controls.Add((New-UiLabel '줄바꿈: Shift+Enter 또는 \n' 230))
$searchRow = New-UiRow $editorPanel
$searchRow.Height = 42
$editorTitle = New-UiLabel '문장 목록' 110
$editorTitle.Font = New-Object System.Drawing.Font('Malgun Gothic', 11, [System.Drawing.FontStyle]::Bold)
$searchRow.Controls.Add($editorTitle)
Add-UiField $searchRow 'ID / 문장 검색' $searchBox 240
Add-UiControl $searchRow $searchButton 100
$searchRow.SendToBack()
$editor.BringToFront()
$root.Controls.Add($editorPanel, 0, 2)

$footer = New-Object System.Windows.Forms.TableLayoutPanel
$footer.Dock = 'Fill'
$footer.Margin = New-Object System.Windows.Forms.Padding(0, 12, 0, 0)
$footer.ColumnCount = 4
$footer.RowCount = 2
foreach ($width in @(100, 0, 100, 130)) {
    $style = New-Object System.Windows.Forms.ColumnStyle
    if ($width -eq 0) { $style.SizeType = 'Percent'; $style.Width = 100 }
    else { $style.SizeType = 'Absolute'; $style.Width = $width }
    [void]$footer.ColumnStyles.Add($style)
}
$footer.Controls.Add((New-UiLabel '출력 폴더'), 0, 0)
$outputBox.Dock = 'Fill'
$outputBox.Margin = New-Object System.Windows.Forms.Padding(0, 4, 10, 0)
$footer.Controls.Add($outputBox, 1, 0)
$footer.Controls.Add($outputButton, 2, 0)
$footer.Controls.Add($openOutputButton, 3, 0)
$status.Dock = 'Fill'
$status.AutoEllipsis = $true
$status.Margin = New-Object System.Windows.Forms.Padding(0, 2, 12, 0)
$footer.Controls.Add($status, 0, 1)
$footer.SetColumnSpan($status, 2)
$actionRow = New-Object System.Windows.Forms.FlowLayoutPanel
$actionRow.Dock = 'Fill'
$actionRow.FlowDirection = 'RightToLeft'
$actionRow.WrapContents = $false
Add-UiControl $actionRow $generateButton 155
Add-UiControl $actionRow $previewButton 150
$footer.Controls.Add($actionRow, 2, 1)
$footer.SetColumnSpan($actionRow, 2)
# Give the primary actions enough room while keeping the path flexible.
$footer.ColumnStyles[2].Width = 165
$footer.ColumnStyles[3].Width = 170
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
