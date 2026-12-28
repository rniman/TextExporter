Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$fontsDir = Join-Path $scriptDir "fonts"
$defaultFontName = "NotoSansKR-Variable.ttf"
$bundledFontNames = @(
    "NotoSansKR-Variable.ttf",
    "GowunBatang-Regular.ttf",
    "BlackHanSans-Regular.ttf"
)
$settingsPath = Join-Path $scriptDir "user_settings.json"
$script:lastSettingsSaveError = $null
$script:previewBackground = "checker"
$script:helpTopic = "빠른 시작"
$script:helpWindowWidth = 900
$script:helpWindowHeight = 620
New-Item -ItemType Directory -Force -Path $fontsDir | Out-Null

$form = New-Object System.Windows.Forms.Form
$form.Text = "DX12 Text Atlas Exporter"
$form.StartPosition = "CenterScreen"
$form.Size = New-Object System.Drawing.Size(1040, 820)
$form.MinimumSize = New-Object System.Drawing.Size(940, 720)
$form.Font = New-Object System.Drawing.Font("Malgun Gothic", 9)
$toolTip = New-Object System.Windows.Forms.ToolTip
$toolTip.AutoPopDelay = 12000
$toolTip.InitialDelay = 350
$toolTip.ReshowDelay = 100

function New-Label($text, $x, $y, $width = 90) {
    $control = New-Object System.Windows.Forms.Label
    $control.Text = $text
    $control.Location = New-Object System.Drawing.Point($x, $y)
    $control.Size = New-Object System.Drawing.Size($width, 25)
    $control.TextAlign = "MiddleLeft"
    $form.Controls.Add($control)
    return $control
}

New-Label "폰트" 15 15 | Out-Null
$fontCombo = New-Object System.Windows.Forms.ComboBox
$fontCombo.Location = New-Object System.Drawing.Point(105, 15)
$fontCombo.Size = New-Object System.Drawing.Size(420, 25)
$fontCombo.DropDownStyle = "DropDownList"
$fontCombo.DisplayMember = "DisplayName"
$fontCombo.Anchor = "Top,Left,Right"
$form.Controls.Add($fontCombo)
$toolTip.SetToolTip($fontCombo, "PNG 글자를 그릴 폰트입니다. '추가'로 등록한 폰트가 여기에 표시됩니다.")

$addFontButton = New-Object System.Windows.Forms.Button
$addFontButton.Text = "추가"
$addFontButton.Location = New-Object System.Drawing.Point(535, 14)
$addFontButton.Size = New-Object System.Drawing.Size(80, 28)
$addFontButton.Anchor = "Top,Right"
$form.Controls.Add($addFontButton)
$toolTip.SetToolTip($addFontButton, "TTF/OTF/TTC 파일을 fonts 폴더로 복사하고 선택합니다.")

$deleteFontButton = New-Object System.Windows.Forms.Button
$deleteFontButton.Text = "삭제"
$deleteFontButton.Location = New-Object System.Drawing.Point(620, 14)
$deleteFontButton.Size = New-Object System.Drawing.Size(80, 28)
$deleteFontButton.Anchor = "Top,Right"
$deleteFontButton.Enabled = $false
$form.Controls.Add($deleteFontButton)
$toolTip.SetToolTip($deleteFontButton, "사용자가 추가한 현재 폰트를 확인 후 삭제합니다. 기본 제공 폰트는 보호됩니다.")

$openFontsButton = New-Object System.Windows.Forms.Button
$openFontsButton.Text = "폴더 열기"
$openFontsButton.Location = New-Object System.Drawing.Point(705, 14)
$openFontsButton.Size = New-Object System.Drawing.Size(105, 28)
$openFontsButton.Anchor = "Top,Right"
$form.Controls.Add($openFontsButton)
$toolTip.SetToolTip($openFontsButton, "fonts 폴더를 Windows 탐색기에서 엽니다.")

New-Label "출력 폴더" 15 52 | Out-Null
$outputBox = New-Object System.Windows.Forms.TextBox
$outputBox.Location = New-Object System.Drawing.Point(105, 53)
$outputBox.Size = New-Object System.Drawing.Size(610, 25)
$outputBox.Text = Join-Path $scriptDir "output"
$outputBox.Anchor = "Top,Left,Right"
$form.Controls.Add($outputBox)

$outputButton = New-Object System.Windows.Forms.Button
$outputButton.Text = "찾아보기"
$outputButton.Location = New-Object System.Drawing.Point(725, 51)
$outputButton.Size = New-Object System.Drawing.Size(85, 28)
$outputButton.Anchor = "Top,Right"
$form.Controls.Add($outputButton)

New-Label "폰트 크기" 15 91 75 | Out-Null
$fontSize = New-Object System.Windows.Forms.NumericUpDown
$fontSize.Location = New-Object System.Drawing.Point(92, 92)
$fontSize.Size = New-Object System.Drawing.Size(70, 25)
$fontSize.Minimum = 8
$fontSize.Maximum = 256
$fontSize.Value = 36
$form.Controls.Add($fontSize)
$toolTip.SetToolTip($fontSize, "PNG에 그려질 글자의 기준 크기(px)입니다.")

New-Label "아틀라스 폭" 185 91 85 | Out-Null
$atlasWidth = New-Object System.Windows.Forms.ComboBox
$atlasWidth.Location = New-Object System.Drawing.Point(273, 92)
$atlasWidth.Size = New-Object System.Drawing.Size(90, 25)
$atlasWidth.DropDownStyle = "DropDownList"
[void]$atlasWidth.Items.AddRange(@("256", "512", "1024", "2048", "4096"))
$atlasWidth.SelectedItem = "1024"
$form.Controls.Add($atlasWidth)
$toolTip.SetToolTip($atlasWidth, "전체 PNG의 가로 크기(px)입니다. 보통 1024 또는 2048을 권장합니다.")

New-Label "패딩" 390 91 45 | Out-Null
$padding = New-Object System.Windows.Forms.NumericUpDown
$padding.Location = New-Object System.Drawing.Point(438, 92)
$padding.Size = New-Object System.Drawing.Size(65, 25)
$padding.Minimum = 0
$padding.Maximum = 64
$padding.Value = 6
$form.Controls.Add($padding)
$toolTip.SetToolTip($padding, "문장 사이에 넣는 투명 여백(px)입니다. 텍스처 필터링 시 옆 문장이 번지는 현상을 줄이며 4~8을 권장합니다.")

$colorButton = New-Object System.Windows.Forms.Button
$colorButton.Text = "글자색"
$colorButton.Location = New-Object System.Drawing.Point(535, 89)
$colorButton.Size = New-Object System.Drawing.Size(75, 28)
$form.Controls.Add($colorButton)

$colorBox = New-Object System.Windows.Forms.TextBox
$colorBox.Location = New-Object System.Drawing.Point(618, 92)
$colorBox.Size = New-Object System.Drawing.Size(100, 25)
$colorBox.Text = "#FFFFFFFF"
$form.Controls.Add($colorBox)
$toolTip.SetToolTip($colorBox, "글자색 RGBA 값입니다. #RRGGBBAA 형식이며 마지막 FF는 완전 불투명을 뜻합니다.")

$powerOfTwo = New-Object System.Windows.Forms.CheckBox
$powerOfTwo.Text = "높이를 2의 거듭제곱으로"
$powerOfTwo.Location = New-Object System.Drawing.Point(15, 132)
$powerOfTwo.Size = New-Object System.Drawing.Size(190, 25)
$powerOfTwo.Checked = $true
$form.Controls.Add($powerOfTwo)
$toolTip.SetToolTip($powerOfTwo, "PNG 높이를 64, 128, 256처럼 맞춥니다. GPU 호환성과 메모리 계산에 편리합니다.")

$individual = New-Object System.Windows.Forms.CheckBox
$individual.Text = "문장별 PNG도 생성"
$individual.Location = New-Object System.Drawing.Point(220, 132)
$individual.Size = New-Object System.Drawing.Size(170, 25)
$form.Controls.Add($individual)
$toolTip.SetToolTip($individual, "아틀라스 외에 각 문장을 별도의 투명 PNG로도 저장합니다.")

New-Label "페이지 최대 높이" 390 132 110 | Out-Null
$maxAtlasHeight = New-Object System.Windows.Forms.ComboBox
$maxAtlasHeight.Location = New-Object System.Drawing.Point(505, 132)
$maxAtlasHeight.Size = New-Object System.Drawing.Size(95, 25)
$maxAtlasHeight.DropDownStyle = "DropDownList"
[void]$maxAtlasHeight.Items.AddRange(@("256", "512", "1024", "2048", "4096", "8192", "16384"))
$maxAtlasHeight.SelectedItem = "4096"
$form.Controls.Add($maxAtlasHeight)
$toolTip.SetToolTip($maxAtlasHeight, "한 PNG 페이지의 최대 높이입니다. 넘으면 atlas_0.png, atlas_1.png처럼 자동 분할합니다.")

$trimAtlasWidth = New-Object System.Windows.Forms.CheckBox
$trimAtlasWidth.Text = "폭 자동 맞춤"
$trimAtlasWidth.Location = New-Object System.Drawing.Point(610, 132)
$trimAtlasWidth.Size = New-Object System.Drawing.Size(98, 25)
$form.Controls.Add($trimAtlasWidth)
$toolTip.SetToolTip($trimAtlasWidth, "아틀라스 폭을 최대 한도로 사용하고 실제 문장과 패딩이 차지한 폭까지만 PNG를 출력합니다.")

$helpButton = New-Object System.Windows.Forms.Button
$helpButton.Text = "? 도움말"
$helpButton.Location = New-Object System.Drawing.Point(710, 128)
$helpButton.Size = New-Object System.Drawing.Size(100, 28)
$helpButton.Anchor = "Top,Right"
$form.Controls.Add($helpButton)
$toolTip.SetToolTip($helpButton, "항목별 도움말 창을 열고 전체 README를 확인합니다.")

New-Label "알파 방식" 15 170 75 | Out-Null
$alphaMode = New-Object System.Windows.Forms.ComboBox
$alphaMode.Location = New-Object System.Drawing.Point(92, 170)
$alphaMode.Size = New-Object System.Drawing.Size(170, 25)
$alphaMode.DropDownStyle = "DropDownList"
[void]$alphaMode.Items.AddRange(@("Straight Alpha", "Premultiplied Alpha"))
$alphaMode.SelectedIndex = 0
$form.Controls.Add($alphaMode)
$toolTip.SetToolTip($alphaMode, "DX12 블렌드 상태와 일치해야 합니다. Straight는 SRC_ALPHA, Premultiplied는 ONE을 사용합니다.")

New-Label "색상 확장" 285 170 75 | Out-Null
$colorBleed = New-Object System.Windows.Forms.NumericUpDown
$colorBleed.Location = New-Object System.Drawing.Point(363, 171)
$colorBleed.Size = New-Object System.Drawing.Size(60, 25)
$colorBleed.Minimum = 0
$colorBleed.Maximum = 16
$colorBleed.Value = 2
$form.Controls.Add($colorBleed)
$toolTip.SetToolTip($colorBleed, "투명 픽셀 안쪽으로 글자 RGB를 확장해 선형 필터링의 검은 테두리를 줄입니다. 패딩 이하여야 합니다.")

$generateMipmaps = New-Object System.Windows.Forms.CheckBox
$generateMipmaps.Text = "PNG 밉맵 체인 생성"
$generateMipmaps.Location = New-Object System.Drawing.Point(455, 169)
$generateMipmaps.Size = New-Object System.Drawing.Size(175, 25)
$form.Controls.Add($generateMipmaps)
$toolTip.SetToolTip($generateMipmaps, "atlas_N_mip1.png부터 1×1까지 축소 레벨을 만들고 JSON에 파일 목록을 기록합니다.")

New-Label "품질 배율" 640 170 65 | Out-Null
$renderScale = New-Object System.Windows.Forms.ComboBox
$renderScale.Location = New-Object System.Drawing.Point(708, 170)
$renderScale.Size = New-Object System.Drawing.Size(90, 25)
$renderScale.DropDownStyle = "DropDownList"
[void]$renderScale.Items.AddRange(@("1x", "1.5x", "2x", "3x", "4x"))
$renderScale.SelectedItem = "1x"
$form.Controls.Add($renderScale)
$toolTip.SetToolTip($renderScale, "글자를 더 높은 해상도로 생성합니다. UI 표시 크기는 JSON의 logical_width/height를 사용하세요.")

New-Label "문장 정렬" 15 209 75 | Out-Null
$textAlignment = New-Object System.Windows.Forms.ComboBox
$textAlignment.Location = New-Object System.Drawing.Point(92, 209)
$textAlignment.Size = New-Object System.Drawing.Size(130, 25)
$textAlignment.DropDownStyle = "DropDownList"
[void]$textAlignment.Items.AddRange(@("왼쪽", "가운데", "오른쪽"))
$textAlignment.SelectedIndex = 0
$form.Controls.Add($textAlignment)
$toolTip.SetToolTip($textAlignment, "여러 줄을 정렬하고, 고정 크기에서는 영역 안의 글자 가로 위치도 정합니다.")

New-Label "줄 간격" 250 209 60 | Out-Null
$lineSpacing = New-Object System.Windows.Forms.NumericUpDown
$lineSpacing.Location = New-Object System.Drawing.Point(313, 210)
$lineSpacing.Size = New-Object System.Drawing.Size(65, 25)
$lineSpacing.Minimum = 0
$lineSpacing.Maximum = 64
$lineSpacing.Value = 4
$form.Controls.Add($lineSpacing)
$toolTip.SetToolTip($lineSpacing, "여러 줄 사이에 추가되는 세로 간격(px)입니다. 품질 배율에 맞춰 함께 확대됩니다.")

$multilineHint = New-Object System.Windows.Forms.Label
$multilineHint.Text = "줄바꿈: Shift+Enter 또는 \n"
$multilineHint.Location = New-Object System.Drawing.Point(400, 209)
$multilineHint.Size = New-Object System.Drawing.Size(185, 25)
$multilineHint.TextAlign = "MiddleLeft"
$form.Controls.Add($multilineHint)
$toolTip.SetToolTip($multilineHint, "한 문장 셀 안에서 줄을 나눕니다. TXT 파일에서는 줄바꿈을 문자 \n으로 저장합니다.")

New-Label "배치" 590 209 40 | Out-Null
$atlasLayout = New-Object System.Windows.Forms.ComboBox
$atlasLayout.Location = New-Object System.Drawing.Point(632, 209)
$atlasLayout.Size = New-Object System.Drawing.Size(178, 25)
$atlasLayout.DropDownStyle = "DropDownList"
[void]$atlasLayout.Items.AddRange(@("효율적 패킹", "가로 중앙 배치"))
$atlasLayout.SelectedIndex = 0
$atlasLayout.Anchor = "Top,Right"
$form.Controls.Add($atlasLayout)
$toolTip.SetToolTip($atlasLayout, "효율적 패킹은 공간을 절약합니다. 가로 중앙 배치는 각 문장을 별도 행에서 아틀라스 중앙에 놓습니다.")

New-Label "문장 영역" 15 248 75 | Out-Null
$spriteSizeMode = New-Object System.Windows.Forms.ComboBox
$spriteSizeMode.Location = New-Object System.Drawing.Point(92, 248)
$spriteSizeMode.Size = New-Object System.Drawing.Size(130, 25)
$spriteSizeMode.DropDownStyle = "DropDownList"
[void]$spriteSizeMode.Items.AddRange(@("글자 맞춤", "고정 크기"))
$spriteSizeMode.SelectedIndex = 0
$form.Controls.Add($spriteSizeMode)
$toolTip.SetToolTip($spriteSizeMode, "글자 맞춤은 글자 크기로 UV를 만들고, 고정 크기는 모든 문장에 같은 투명 영역을 사용합니다.")

New-Label "고정 폭" 242 248 65 | Out-Null
$spriteWidth = New-Object System.Windows.Forms.NumericUpDown
$spriteWidth.Location = New-Object System.Drawing.Point(310, 249)
$spriteWidth.Size = New-Object System.Drawing.Size(70, 25)
$spriteWidth.Minimum = 1
$spriteWidth.Maximum = 16384
$spriteWidth.Value = 512
$form.Controls.Add($spriteWidth)
$toolTip.SetToolTip($spriteWidth, "고정 문장 영역의 논리 폭입니다. 품질 배율만큼 확대해 출력합니다.")

New-Label "고정 높이" 400 248 65 | Out-Null
$spriteHeight = New-Object System.Windows.Forms.NumericUpDown
$spriteHeight.Location = New-Object System.Drawing.Point(468, 249)
$spriteHeight.Size = New-Object System.Drawing.Size(70, 25)
$spriteHeight.Minimum = 1
$spriteHeight.Maximum = 16384
$spriteHeight.Value = 128
$form.Controls.Add($spriteHeight)
$toolTip.SetToolTip($spriteHeight, "고정 문장 영역의 논리 높이입니다. 문장별 PNG는 이 크기로 출력됩니다.")

New-Label "세로 정렬" 560 248 65 | Out-Null
$verticalAlignment = New-Object System.Windows.Forms.ComboBox
$verticalAlignment.Location = New-Object System.Drawing.Point(628, 248)
$verticalAlignment.Size = New-Object System.Drawing.Size(170, 25)
$verticalAlignment.DropDownStyle = "DropDownList"
[void]$verticalAlignment.Items.AddRange(@("위", "가운데", "아래"))
$verticalAlignment.SelectedIndex = 1
$verticalAlignment.Anchor = "Top,Right"
$form.Controls.Add($verticalAlignment)
$toolTip.SetToolTip($verticalAlignment, "고정 영역 안에서 글자의 세로 위치를 정합니다. 가로 위치는 문장 정렬을 사용합니다.")

New-Label "문장 표" 15 287 70 | Out-Null
$searchBox = New-Object System.Windows.Forms.TextBox
$searchBox.Location = New-Object System.Drawing.Point(85, 288)
$searchBox.Size = New-Object System.Drawing.Size(220, 25)
$searchBox.Anchor = "Top,Left,Right"
$form.Controls.Add($searchBox)
$toolTip.SetToolTip($searchBox, "ID 또는 문장에 포함된 내용을 검색합니다.")

$searchButton = New-Object System.Windows.Forms.Button
$searchButton.Text = "다음 찾기"
$searchButton.Location = New-Object System.Drawing.Point(315, 284)
$searchButton.Size = New-Object System.Drawing.Size(95, 28)
$searchButton.Anchor = "Top,Right"
$form.Controls.Add($searchButton)

$saveProjectButton = New-Object System.Windows.Forms.Button
$saveProjectButton.Text = "프로젝트 저장"
$saveProjectButton.Location = New-Object System.Drawing.Point(440, 283)
$saveProjectButton.Size = New-Object System.Drawing.Size(105, 28)
$saveProjectButton.Anchor = "Top,Right"
$form.Controls.Add($saveProjectButton)

$loadProjectButton = New-Object System.Windows.Forms.Button
$loadProjectButton.Text = "프로젝트 열기"
$loadProjectButton.Location = New-Object System.Drawing.Point(550, 283)
$loadProjectButton.Size = New-Object System.Drawing.Size(105, 28)
$loadProjectButton.Anchor = "Top,Right"
$form.Controls.Add($loadProjectButton)

$loadButton = New-Object System.Windows.Forms.Button
$loadButton.Text = "가져오기"
$toolTip.SetToolTip($loadButton, "TXT 또는 JSON 파일의 문장을 추가하거나 목록을 교체합니다.")
$loadButton.Location = New-Object System.Drawing.Point(660, 283)
$loadButton.Size = New-Object System.Drawing.Size(150, 28)
$loadButton.Anchor = "Top,Right"
$form.Controls.Add($loadButton)

$addRowButton = New-Object System.Windows.Forms.Button
$addRowButton.Text = "행 추가"
$addRowButton.Location = New-Object System.Drawing.Point(15, 318)
$addRowButton.Size = New-Object System.Drawing.Size(85, 28)
$form.Controls.Add($addRowButton)

$deleteRowButton = New-Object System.Windows.Forms.Button
$deleteRowButton.Text = "선택 삭제"
$deleteRowButton.Location = New-Object System.Drawing.Point(105, 318)
$deleteRowButton.Size = New-Object System.Drawing.Size(95, 28)
$form.Controls.Add($deleteRowButton)

$exportButton = New-Object System.Windows.Forms.Button
$exportButton.Text = "내보내기 ▾"
$form.Controls.Add($exportButton)
$exportMenu = New-Object System.Windows.Forms.ContextMenuStrip
$exportTxtButton = $exportMenu.Items.Add("TXT 내보내기")
$exportJsonButton = $exportMenu.Items.Add("JSON 내보내기")
$exportButton.Add_Click({ $exportMenu.Show($exportButton, 0, $exportButton.Height) })
$form.Add_Disposed({ $exportMenu.Dispose() })

$settingsButton = New-Object System.Windows.Forms.Button
$settingsButton.Text = "설정 접기"
$form.Controls.Add($settingsButton)

$editor = New-Object System.Windows.Forms.DataGridView
$editor.Location = New-Object System.Drawing.Point(15, 351)
$editor.Size = New-Object System.Drawing.Size(795, 308)
$editor.AllowUserToAddRows = $true
$editor.AllowUserToDeleteRows = $false
$editor.AllowUserToResizeRows = $false
$editor.AutoSizeRowsMode = "AllCells"
$editor.RowHeadersWidth = 68
$editor.RowHeadersWidthSizeMode = "DisableResizing"
$editor.MultiSelect = $true
$editor.SelectionMode = "FullRowSelect"
$editor.AutoSizeColumnsMode = "Fill"
$editor.BackgroundColor = [System.Drawing.Color]::White
$editor.BorderStyle = "FixedSingle"
$editor.EditMode = "EditOnKeystrokeOrF2"
$idColumn = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$idColumn.Name = "Id"
$idColumn.HeaderText = "ID"
$idColumn.ToolTipText = "게임 코드에서 문장을 찾을 이름입니다."
$idColumn.FillWeight = 38
$idColumn.SortMode = "NotSortable"
$textColumn = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$textColumn.Name = "Text"
$textColumn.HeaderText = "문장     (줄바꿈은 Shift+Enter 또는 \n)"
$textColumn.FillWeight = 62
$textColumn.SortMode = "NotSortable"
$textColumn.DefaultCellStyle.WrapMode = "True"
[void]$editor.Columns.Add($idColumn)
[void]$editor.Columns.Add($textColumn)
[void]$editor.Rows.Add("menu_start", "게임 시작")
[void]$editor.Rows.Add("menu_options", "환경 설정")
[void]$editor.Rows.Add("menu_exit", "게임 종료")
$editor.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($editor)
$toolTip.SetToolTip($editor, "ID와 문장을 직접 편집합니다. 문장 셀에서 Shift+Enter 또는 \n으로 줄바꿈할 수 있습니다.")

$status = New-Object System.Windows.Forms.Label
$status.Location = New-Object System.Drawing.Point(15, 678)
$status.Size = New-Object System.Drawing.Size(330, 35)
$status.Text = "기본 폰트를 선택했습니다. 문장을 입력한 뒤 미리보기 또는 생성을 누르세요."
$status.Anchor = "Bottom,Left,Right"
$status.TextAlign = "MiddleLeft"
$form.Controls.Add($status)

$openOutputButton = New-Object System.Windows.Forms.Button
$openOutputButton.Text = "폴더 열기"
$openOutputButton.Location = New-Object System.Drawing.Point(355, 680)
$openOutputButton.Size = New-Object System.Drawing.Size(130, 34)
$openOutputButton.Anchor = "Bottom,Right"
$form.Controls.Add($openOutputButton)
$toolTip.SetToolTip($openOutputButton, "현재 설정된 출력 폴더를 Windows 탐색기에서 엽니다.")

$previewButton = New-Object System.Windows.Forms.Button
$previewButton.Text = "미리보기 + 검사"
$previewButton.Location = New-Object System.Drawing.Point(495, 680)
$previewButton.Size = New-Object System.Drawing.Size(150, 34)
$previewButton.Anchor = "Bottom,Right"
$form.Controls.Add($previewButton)
$toolTip.SetToolTip($previewButton, "오류와 지원되지 않는 문자를 검사하고 실제 아틀라스를 체크무늬 배경에서 보여줍니다.")

$generateButton = New-Object System.Windows.Forms.Button
$generateButton.Text = "PNG + JSON 생성"
$generateButton.Location = New-Object System.Drawing.Point(655, 680)
$generateButton.Size = New-Object System.Drawing.Size(155, 34)
$generateButton.Anchor = "Bottom,Right"
$form.Controls.Add($generateButton)

. (Join-Path $scriptDir "ui_layout.ps1")

function Get-SelectedFontName {
    if ($fontCombo.SelectedItem) { return [string]$fontCombo.SelectedItem.FileName }
    return ""
}

function Update-SpriteSizeControls {
    $fixedSize = $spriteSizeMode.SelectedIndex -eq 1
    $spriteWidth.Enabled = $fixedSize
    $spriteHeight.Enabled = $fixedSize
    $verticalAlignment.Enabled = $fixedSize
}

function Select-FontByName([string]$fontName) {
    for ($index = 0; $index -lt $fontCombo.Items.Count; $index++) {
        if ([string]$fontCombo.Items[$index].FileName -eq $fontName) {
            $fontCombo.SelectedIndex = $index
            return $true
        }
    }
    return $false
}

function Get-FontFamilyName([string]$fontPath) {
    $collection = New-Object System.Drawing.Text.PrivateFontCollection
    try {
        $collection.AddFontFile($fontPath)
        if ($collection.Families.Count -gt 0) { return [string]$collection.Families[0].Name }
    } catch {
        return "알 수 없는 폰트"
    } finally {
        $collection.Dispose()
    }
    return "알 수 없는 폰트"
}

function Update-FontButtons {
    $selectedName = Get-SelectedFontName
    $deleteFontButton.Enabled = [bool]($selectedName -and ($selectedName -notin $bundledFontNames))
}

function Refresh-Fonts([string]$selectName = "") {
    $current = if ($selectName) { $selectName } else { Get-SelectedFontName }
    $fontCombo.Items.Clear()
    Get-ChildItem -LiteralPath $fontsDir -File | Where-Object {
        $_.Extension.ToLowerInvariant() -in @(".ttf", ".otf", ".ttc")
    } | Sort-Object Name | ForEach-Object {
        $familyName = Get-FontFamilyName $_.FullName
        $item = [PSCustomObject]@{
            DisplayName = "$familyName  ($($_.Name))"
            FileName = $_.Name
            IsBundled = ($_.Name -in $bundledFontNames)
        }
        [void]$fontCombo.Items.Add($item)
    }
    if ($current -and (Select-FontByName $current)) {
        # 기존 선택 유지
    } elseif (Select-FontByName $defaultFontName) {
        # 기본 폰트 선택
    } elseif ($fontCombo.Items.Count -gt 0) {
        $fontCombo.SelectedIndex = 0
    }
    Update-FontButtons
}

function Expand-TextLineBreaks([string]$value) {
    if ($null -eq $value) { return "" }
    $normalized = $value.Replace("`r`n", "`n").Replace("`r", "`n")
    $normalized = $normalized.Replace('\n', "`n")
    return $normalized.Replace("`n", "`r`n")
}

function Collapse-TextLineBreaks([string]$value) {
    if ($null -eq $value) { return "" }
    return $value.Replace("`r`n", "`n").Replace("`r", "`n").Replace("`n", '\n')
}

function Get-EditorEntries {
    $entries = New-Object System.Collections.Generic.List[object]
    foreach ($row in $editor.Rows) {
        if ($row.IsNewRow) { continue }
        $id = if ($null -eq $row.Cells["Id"].Value) { "" } else { [string]$row.Cells["Id"].Value }
        $text = if ($null -eq $row.Cells["Text"].Value) { "" } else { Expand-TextLineBreaks ([string]$row.Cells["Text"].Value) }
        if ([string]::IsNullOrWhiteSpace($id) -and [string]::IsNullOrWhiteSpace($text)) { continue }
        $entries.Add([PSCustomObject]@{ id = $id.Trim(); text = $text.Trim() })
    }
    return $entries.ToArray()
}

function Get-EditorSource {
    $lines = @(Get-EditorEntries | ForEach-Object { "$($_.id)=$(Collapse-TextLineBreaks ($_.text))" })
    return ($lines -join "`r`n")
}

$script:updatingRows = $false
function Invoke-EditorBatch([scriptblock]$change) {
    $previousSizing = $editor.AutoSizeRowsMode
    $script:updatingRows = $true
    $editor.SuspendLayout()
    try {
        $editor.AutoSizeRowsMode = 'None'
        & $change
    } finally {
        $script:updatingRows = $false
        $editor.AutoSizeRowsMode = $previousSizing
        $editor.ResumeLayout($true)
        [void](Update-RowValidation)
    }
}

function Set-EditorEntries($entries, [switch]$Append) {
    Invoke-EditorBatch {
        if (-not $Append) { $editor.Rows.Clear() }
        foreach ($entry in $entries) {
            if ($null -eq $entry) { continue }
            [void]$editor.Rows.Add([string]$entry.id, [string]$entry.text)
        }
    }
}

function ConvertFrom-EditorSource([string]$source) {
    $entries = New-Object System.Collections.Generic.List[object]
    foreach ($rawLine in $source -split "`r?`n") {
        $line = $rawLine.Trim()
        if (-not $line -or $line.StartsWith("#")) { continue }
        if ($line.Contains("=")) {
            $parts = $line -split '=', 2
            $entries.Add([PSCustomObject]@{ id = $parts[0].Trim(); text = (Expand-TextLineBreaks ($parts[1].Trim())) })
        } else {
            $entries.Add([PSCustomObject]@{ id = $line; text = "" })
        }
    }
    return $entries.ToArray()
}

function Read-TextEntries([string]$path) {
    $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($raw)) { throw "파일이 비어 있습니다." }
    if ([IO.Path]::GetExtension($path) -ne ".json") {
        return ConvertFrom-EditorSource $raw
    }

    $data = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    # Windows PowerShell can unwrap a one-element JSON array.
    if ($raw.TrimStart().StartsWith("[")) {
        foreach ($item in $data) {
            if ($item.id -isnot [string] -or $item.text -isnot [string]) {
                throw "JSON 배열의 각 항목에는 문자열 id와 text가 필요합니다."
            }
            [PSCustomObject]@{ id = $item.id; text = (Expand-TextLineBreaks $item.text) }
        }
    } elseif ($data -is [PSCustomObject]) {
        if ($data.format -eq "DX12TextAtlasProject") { throw "프로젝트 파일은 '프로젝트 열기'로 열어 주세요." }
        foreach ($property in $data.PSObject.Properties) {
            if ($property.Value -isnot [string]) { throw "JSON 객체의 각 ID에는 문자열 값이 필요합니다." }
            [PSCustomObject]@{ id = $property.Name; text = (Expand-TextLineBreaks $property.Value) }
        }
    } else {
        throw "문장 목록은 JSON 객체 또는 배열이어야 합니다."
    }
}

function Show-ImportChoice([int]$currentCount, [int]$incomingCount) {
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = "문장 가져오기"
    $dialog.StartPosition = "CenterParent"
    $dialog.FormBorderStyle = "FixedDialog"
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.Font = $form.Font
    $dialog.ClientSize = [Drawing.Size]::new(440, 146)
    $message = New-UiLabel "현재 문장 $($currentCount)개   /   가져올 문장 $($incomingCount)개" 410
    $message.Location = [Drawing.Point]::new(16, 12)
    $message.Font = [Drawing.Font]::new($form.Font, [Drawing.FontStyle]::Bold)
    $dialog.Controls.Add($message)
    $hint = New-UiLabel "전체 교체를 선택하면 기존 문장이 모두 사라집니다." 410
    $hint.Location = [Drawing.Point]::new(16, 44)
    $dialog.Controls.Add($hint)
    $x = 76
    foreach ($option in @('목록에 추가', '전체 교체', '취소')) {
        $button = New-Object System.Windows.Forms.Button
        $button.Text = $option
        $button.Location = [Drawing.Point]::new($x, 94)
        $button.Size = [Drawing.Size]::new(108, 34)
        $dialog.Controls.Add($button)
        $x += 120
        switch ($option) {
            '목록에 추가' { $button.DialogResult = 'Yes'; $dialog.AcceptButton = $button }
            '전체 교체' { $button.DialogResult = 'No' }
            '취소' { $button.DialogResult = 'Cancel'; $dialog.CancelButton = $button }
        }
    }
    try {
        switch ($dialog.ShowDialog($form)) {
            'Yes' { return 'Append' }
            'No' { return 'Replace' }
            default { return 'Cancel' }
        }
    }
    finally { $dialog.Dispose() }
}

function Import-TextEntries([string]$path) {
    $entries = @(Read-TextEntries $path)
    if (-not $entries.Count) { throw "가져올 문장이 없습니다." }
    $currentCount = @(Get-EditorEntries).Count
    $append = $false
    if ($currentCount) {
        $choice = Show-ImportChoice $currentCount $entries.Count
        if ($choice -notin @('Append', 'Replace')) { return }
        $append = $choice -eq 'Append'
    }
    Set-EditorEntries $entries -Append:$append
    $status.Text = if ($append) { "문장 $($entries.Count)개를 추가했습니다." } else { "문장 $($entries.Count)개를 불러왔습니다." }
}

function Update-RowValidation {
    if ($script:updatingRows) { return }
    $idRows = New-Object 'System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[System.Int32]]' ([System.StringComparer]::OrdinalIgnoreCase)
    $reservedIds = @("CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9")
    $entryCount = 0
    $errorRows = New-Object 'System.Collections.Generic.HashSet[int]'
    foreach ($row in $editor.Rows) {
        if ($row.IsNewRow) { continue }
        $number = [string]($row.Index + 1)
        if ($row.HeaderCell.Value -ne $number) { $row.HeaderCell.Value = $number }
        $row.DefaultCellStyle.BackColor = [System.Drawing.Color]::White
        foreach ($cell in $row.Cells) {
            $cell.Style.BackColor = [System.Drawing.Color]::White
            $cell.ToolTipText = ""
        }
        $id = if ($null -eq $row.Cells["Id"].Value) { "" } else { ([string]$row.Cells["Id"].Value).Trim() }
        $text = (Expand-TextLineBreaks ([string]$row.Cells["Text"].Value)).Trim()
        if (-not $id -and -not $text) { continue }
        $entryCount++
        if (-not $id) {
            $row.Cells["Id"].Style.BackColor = [System.Drawing.Color]::MistyRose
            $row.Cells["Id"].ToolTipText = "ID가 비어 있습니다."
        } elseif ($id -notmatch '^[A-Za-z0-9_-]+$') {
            $row.Cells["Id"].Style.BackColor = [System.Drawing.Color]::MistyRose
            $row.Cells["Id"].ToolTipText = "영문, 숫자, 밑줄(_), 하이픈(-)만 사용할 수 있습니다."
        } elseif ($reservedIds -contains $id.ToUpperInvariant()) {
            $row.Cells["Id"].Style.BackColor = [System.Drawing.Color]::MistyRose
            $row.Cells["Id"].ToolTipText = "Windows에서 파일명으로 사용할 수 없는 예약어입니다."
        } else {
            if (-not $idRows.ContainsKey($id)) {
                $idRows.Add($id, (New-Object 'System.Collections.Generic.List[System.Int32]'))
            }
            $idRows[$id].Add($row.Index)
        }
        if (-not $text) {
            $row.Cells["Text"].Style.BackColor = [System.Drawing.Color]::MistyRose
            $row.Cells["Text"].ToolTipText = "문장이 비어 있습니다."
        }
        if ($row.Cells["Id"].ToolTipText -or -not $text) { [void]$errorRows.Add($row.Index) }
    }
    foreach ($pair in $idRows.GetEnumerator()) {
        if ($pair.Value.Count -lt 2) { continue }
        foreach ($rowIndex in $pair.Value) {
            [void]$errorRows.Add($rowIndex)
            $editor.Rows[$rowIndex].Cells["Id"].Style.BackColor = [System.Drawing.Color]::LightSalmon
            $editor.Rows[$rowIndex].Cells["Id"].ToolTipText = "중복 ID(대소문자 구분 없음): $($pair.Key)"
        }
    }
    $editorTitle.Text = "문장 $($entryCount)개"
    $errorCountLabel.Text = "오류 $($errorRows.Count)행"
    $errorCountLabel.ForeColor = if ($errorRows.Count) { [Drawing.Color]::Firebrick } else { [Drawing.Color]::DarkSlateGray }
    return $entryCount
}

function Find-NextEditorRow {
    $query = $searchBox.Text.Trim()
    if (-not $query) {
        $status.Text = "검색할 ID 또는 문장 일부를 입력하세요."
        return
    }
    $rows = @($editor.Rows | Where-Object { -not $_.IsNewRow })
    if ($rows.Count -eq 0) { return }
    $startIndex = 0
    if ($editor.CurrentRow -and -not $editor.CurrentRow.IsNewRow) {
        $startIndex = ($editor.CurrentRow.Index + 1) % $rows.Count
    }
    for ($offset = 0; $offset -lt $rows.Count; $offset++) {
        $row = $rows[($startIndex + $offset) % $rows.Count]
        $id = [string]$row.Cells["Id"].Value
        $text = [string]$row.Cells["Text"].Value
        if ($id.IndexOf($query, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            $text.IndexOf($query, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $editor.ClearSelection()
            $row.Selected = $true
            $editor.CurrentCell = $row.Cells["Id"]
            $editor.FirstDisplayedScrollingRowIndex = $row.Index
            $status.Text = "검색 결과: $($row.Index + 1)행"
            return
        }
    }
    $status.Text = "'$query' 검색 결과가 없습니다."
}

function Get-CurrentState {
    return [ordered]@{
        format = "DX12TextAtlasProject"
        version = 2
        selected_font = Get-SelectedFontName
        output_dir = $outputBox.Text
        font_size = [int]$fontSize.Value
        atlas_width = [int]$atlasWidth.SelectedItem
        max_atlas_height = [int]$maxAtlasHeight.SelectedItem
        padding = [int]$padding.Value
        text_color = $colorBox.Text
        power_of_two_height = $powerOfTwo.Checked
        export_individual = $individual.Checked
        alpha_mode = if ($alphaMode.SelectedIndex -eq 1) { "premultiplied" } else { "straight" }
        color_bleed = [int]$colorBleed.Value
        generate_mipmaps = $generateMipmaps.Checked
        render_scale = [double]::Parse(([string]$renderScale.SelectedItem).Replace("x", ""), [System.Globalization.CultureInfo]::InvariantCulture)
        text_alignment = switch ($textAlignment.SelectedIndex) { 1 { "center" } 2 { "right" } default { "left" } }
        line_spacing = [int]$lineSpacing.Value
        atlas_layout = if ($atlasLayout.SelectedIndex -eq 1) { "centered_rows" } else { "packed" }
        trim_atlas_width = $trimAtlasWidth.Checked
        sprite_size_mode = if ($spriteSizeMode.SelectedIndex -eq 1) { "fixed" } else { "tight" }
        sprite_width = [int]$spriteWidth.Value
        sprite_height = [int]$spriteHeight.Value
        vertical_alignment = switch ($verticalAlignment.SelectedIndex) { 0 { "top" } 2 { "bottom" } default { "center" } }
        preview_background = $script:previewBackground
        help_topic = $script:helpTopic
        help_window_width = $script:helpWindowWidth
        help_window_height = $script:helpWindowHeight
        source = Get-EditorSource
        window_width = $form.Width
        window_height = $form.Height
    }
}

function Set-NumericValue($control, $value) {
    if ($null -eq $value) { return }
    $number = [decimal]$value
    if ($number -lt $control.Minimum) { $number = $control.Minimum }
    if ($number -gt $control.Maximum) { $number = $control.Maximum }
    $control.Value = $number
}

function Apply-State($state) {
    if ($null -eq $state) { throw "설정 파일이 비어 있습니다." }
    if ($state.format -and $state.format -ne "DX12TextAtlasProject") {
        throw "지원하지 않는 프로젝트 파일입니다."
    }

    $missingFont = ""
    if ($state.selected_font) {
        $fontName = [string]$state.selected_font
        if (-not (Select-FontByName $fontName)) {
            $missingFont = $fontName
        }
    }
    if ($null -ne $state.output_dir -and -not [string]::IsNullOrWhiteSpace([string]$state.output_dir)) {
        $outputBox.Text = [string]$state.output_dir
    }
    Set-NumericValue $fontSize $state.font_size
    Set-NumericValue $padding $state.padding
    Set-NumericValue $colorBleed $state.color_bleed
    Set-NumericValue $lineSpacing $state.line_spacing
    Set-NumericValue $spriteWidth $state.sprite_width
    Set-NumericValue $spriteHeight $state.sprite_height
    if ($state.atlas_width -and $atlasWidth.Items.Contains([string]$state.atlas_width)) {
        $atlasWidth.SelectedItem = [string]$state.atlas_width
    }
    if ($state.max_atlas_height -and $maxAtlasHeight.Items.Contains([string]$state.max_atlas_height)) {
        $maxAtlasHeight.SelectedItem = [string]$state.max_atlas_height
    }
    if ($state.text_color -and ([string]$state.text_color -match '^#[0-9A-Fa-f]{8}$')) {
        $colorBox.Text = ([string]$state.text_color).ToUpperInvariant()
    }
    if ($null -ne $state.power_of_two_height) { $powerOfTwo.Checked = [bool]$state.power_of_two_height }
    if ($null -ne $state.export_individual) { $individual.Checked = [bool]$state.export_individual }
    if ($state.alpha_mode -eq "premultiplied") { $alphaMode.SelectedIndex = 1 } else { $alphaMode.SelectedIndex = 0 }
    if ($null -ne $state.generate_mipmaps) { $generateMipmaps.Checked = [bool]$state.generate_mipmaps }
    switch ([string]$state.text_alignment) {
        "center" { $textAlignment.SelectedIndex = 1 }
        "right" { $textAlignment.SelectedIndex = 2 }
        default { $textAlignment.SelectedIndex = 0 }
    }
    if ($state.atlas_layout -eq "centered_rows") { $atlasLayout.SelectedIndex = 1 } else { $atlasLayout.SelectedIndex = 0 }
    if ($null -ne $state.trim_atlas_width) { $trimAtlasWidth.Checked = [bool]$state.trim_atlas_width } else { $trimAtlasWidth.Checked = $false }
    if ($state.sprite_size_mode -eq "fixed") { $spriteSizeMode.SelectedIndex = 1 } else { $spriteSizeMode.SelectedIndex = 0 }
    switch ([string]$state.vertical_alignment) {
        "top" { $verticalAlignment.SelectedIndex = 0 }
        "bottom" { $verticalAlignment.SelectedIndex = 2 }
        default { $verticalAlignment.SelectedIndex = 1 }
    }
    Update-SpriteSizeControls
    if ($state.preview_background -eq "green") { $script:previewBackground = "green" } else { $script:previewBackground = "checker" }
    if (-not [string]::IsNullOrWhiteSpace([string]$state.help_topic)) { $script:helpTopic = [string]$state.help_topic }
    if ($state.help_window_width) { $script:helpWindowWidth = [Math]::Max(700, [int]$state.help_window_width) }
    if ($state.help_window_height) { $script:helpWindowHeight = [Math]::Max(450, [int]$state.help_window_height) }
    if ($state.render_scale) {
        $scaleName = ([double]$state.render_scale).ToString("0.#", [System.Globalization.CultureInfo]::InvariantCulture) + "x"
        if ($renderScale.Items.Contains($scaleName)) { $renderScale.SelectedItem = $scaleName }
    }
    if ($null -ne $state.source) { Set-EditorEntries @(ConvertFrom-EditorSource ([string]$state.source)) }

    if ($state.window_width -and $state.window_height) {
        $savedWidth = [Math]::Max($form.MinimumSize.Width, [int]$state.window_width)
        $savedHeight = [Math]::Max($form.MinimumSize.Height, [int]$state.window_height)
        $form.Size = New-Object System.Drawing.Size($savedWidth, $savedHeight)
    }
    return $missingFont
}

function Write-StateFile([string]$path, $state = (Get-CurrentState)) {
    $state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
}

function Read-StateFile([string]$path) {
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop)
}

function Save-UserSettings {
    try {
        $state = Get-CurrentState
        $state.settings_collapsed = ($root.RowStyles[1].Height -eq 0)
        Write-StateFile $settingsPath $state
        $script:lastSettingsSaveError = $null
    } catch {
        $reason = $_.Exception.Message
        $errorKey = "$settingsPath`n$reason"
        $status.Text = "자동 설정 저장 실패: $reason"
        if ($script:lastSettingsSaveError -ne $errorKey) {
            $script:lastSettingsSaveError = $errorKey
            [System.Windows.Forms.MessageBox]::Show(
                "현재 작업과 설정을 자동 저장하지 못했습니다.`r`n`r`n저장 위치:`r`n$settingsPath`r`n`r`n원인:`r`n$reason`r`n`r`n폴더의 쓰기 권한과 남은 디스크 공간을 확인하세요. 프로젝트 저장 기능으로 다른 위치에 작업을 보관할 수도 있습니다.",
                "자동 설정 저장 실패", "OK", "Error"
            ) | Out-Null
        }
    }
}

function Load-UserSettings {
    if (-not (Test-Path -LiteralPath $settingsPath)) { return }
    try {
        $state = Read-StateFile $settingsPath
        $missingFont = Apply-State $state
        Set-SettingsCollapsed ([bool]$state.settings_collapsed)
        $projectLabel.Text = "이전 작업"
        if ($missingFont) {
            $status.Text = "이전 폰트 '$missingFont'가 없어 기본 폰트를 선택했습니다."
        } else {
            $status.Text = "이전 작업과 설정을 복원했습니다."
        }
    } catch {
        $status.Text = "이전 설정을 읽지 못해 기본값으로 시작했습니다."
    }
}

function Get-ExportConfig([string]$targetOutput) {
    $selectedFontName = Get-SelectedFontName
    if (-not $selectedFontName) { throw "'추가' 버튼으로 폰트를 등록한 뒤 선택하세요." }
    if ([string]::IsNullOrWhiteSpace($targetOutput)) { throw "출력 폴더를 선택하세요." }
    return @{
        source = Get-EditorSource
        output_dir = $targetOutput
        options = @{
            font_path = Join-Path $fontsDir $selectedFontName
            font_size = [int]$fontSize.Value
            atlas_width = [int]$atlasWidth.SelectedItem
            max_atlas_height = [int]$maxAtlasHeight.SelectedItem
            padding = [int]$padding.Value
            text_color = $colorBox.Text
            power_of_two_height = $powerOfTwo.Checked
            export_individual = $individual.Checked
            alpha_mode = if ($alphaMode.SelectedIndex -eq 1) { "premultiplied" } else { "straight" }
            color_bleed = [int]$colorBleed.Value
            generate_mipmaps = $generateMipmaps.Checked
            render_scale = [double]::Parse(([string]$renderScale.SelectedItem).Replace("x", ""), [System.Globalization.CultureInfo]::InvariantCulture)
            text_alignment = switch ($textAlignment.SelectedIndex) { 1 { "center" } 2 { "right" } default { "left" } }
            line_spacing = [int]$lineSpacing.Value
            layout_mode = if ($atlasLayout.SelectedIndex -eq 1) { "centered_rows" } else { "packed" }
            trim_width = $trimAtlasWidth.Checked
            sprite_size_mode = if ($spriteSizeMode.SelectedIndex -eq 1) { "fixed" } else { "tight" }
            sprite_width = [int]$spriteWidth.Value
            sprite_height = [int]$spriteHeight.Value
            vertical_alignment = switch ($verticalAlignment.SelectedIndex) { 0 { "top" } 2 { "bottom" } default { "center" } }
        }
    }
}

function Invoke-AtlasCli($config) {
    $configPath = Join-Path ([IO.Path]::GetTempPath()) ("text-exporter-" + [guid]::NewGuid().ToString() + ".json")
    try {
        $config | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $configPath -Encoding UTF8
        $rawResult = & python (Join-Path $scriptDir "atlas_cli.py") --config $configPath 2>&1
        if ($LASTEXITCODE -ne 0) { throw ($rawResult -join "`r`n") }
        return (($rawResult -join "`n") | ConvertFrom-Json)
    } finally {
        if (Test-Path -LiteralPath $configPath) { Remove-Item -LiteralPath $configPath -Force }
    }
}

function Format-Diagnostics($items) {
    $lines = @($items) | Where-Object { $_ }
    if ($lines.Count -eq 0) { return "" }
    return (($lines | ForEach-Object { "• $_" }) -join "`r`n")
}

function Open-ExternalPath([string]$path, [bool]$isFolder = $false) {
    try {
        if ($isFolder) {
            if (-not (Test-Path -LiteralPath $path -PathType Container)) { throw "폴더를 찾을 수 없습니다: $path" }
            Start-Process -FilePath explorer.exe -ArgumentList @($path)
        } else {
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "파일을 찾을 수 없습니다: $path" }
            Start-Process -FilePath $path
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "결과 열기 실패", "OK", "Error") | Out-Null
    }
}

function Show-HelpWindow {
    try {
        $topicPath = Join-Path $scriptDir "help_topics.json"
        $topicData = Get-Content -LiteralPath $topicPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $topics = [ordered]@{}
        foreach ($property in $topicData.PSObject.Properties) {
            $topics[$property.Name] = [string]$property.Value
        }
        if ($topics.Count -eq 0) {
            throw "도움말 항목이 없습니다."
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "도움말 데이터를 읽지 못했습니다.`r`n$($_.Exception.Message)",
            "도움말 열기 실패", "OK", "Error"
        ) | Out-Null
        return
    }

    $helpForm = New-Object System.Windows.Forms.Form
    $helpForm.Text = "DX12 Text Atlas Exporter 도움말"
    $helpForm.StartPosition = "CenterParent"
    $helpForm.Size = New-Object System.Drawing.Size($script:helpWindowWidth, $script:helpWindowHeight)
    $helpForm.MinimumSize = New-Object System.Drawing.Size(700, 450)
    $helpForm.Font = New-Object System.Drawing.Font("Malgun Gothic", 9)

    $topicList = New-Object System.Windows.Forms.ListBox
    $topicList.Location = New-Object System.Drawing.Point(12, 12)
    $topicList.Size = New-Object System.Drawing.Size(190, 518)
    $topicList.Anchor = "Top,Bottom,Left"
    $topicList.IntegralHeight = $false
    foreach ($topic in $topics.Keys) { [void]$topicList.Items.Add($topic) }
    $helpForm.Controls.Add($topicList)

    $topicTitle = New-Object System.Windows.Forms.Label
    $topicTitle.Location = New-Object System.Drawing.Point(214, 12)
    $topicTitle.Size = New-Object System.Drawing.Size(662, 25)
    $topicTitle.Anchor = "Top,Left,Right"
    $topicTitle.Font = New-Object System.Drawing.Font("Malgun Gothic", 11, [System.Drawing.FontStyle]::Bold)
    $helpForm.Controls.Add($topicTitle)

    $content = New-Object System.Windows.Forms.RichTextBox
    $content.Location = New-Object System.Drawing.Point(214, 42)
    $content.Size = New-Object System.Drawing.Size(662, 488)
    $content.Anchor = "Top,Bottom,Left,Right"
    $content.ReadOnly = $true
    $content.BackColor = [System.Drawing.Color]::White
    $content.BorderStyle = "FixedSingle"
    $content.DetectUrls = $false
    $content.WordWrap = $true
    $content.ScrollBars = "Vertical"
    $helpForm.Controls.Add($content)

    $readmeButton = New-Object System.Windows.Forms.Button
    $readmeButton.Text = "README 열기"
    $readmeButton.Location = New-Object System.Drawing.Point(12, 542)
    $readmeButton.Size = New-Object System.Drawing.Size(130, 34)
    $readmeButton.Anchor = "Bottom,Left"
    $helpForm.Controls.Add($readmeButton)

    $closeHelpButton = New-Object System.Windows.Forms.Button
    $closeHelpButton.Text = "닫기"
    $closeHelpButton.Location = New-Object System.Drawing.Point(746, 542)
    $closeHelpButton.Size = New-Object System.Drawing.Size(130, 34)
    $closeHelpButton.Anchor = "Bottom,Right"
    $helpForm.Controls.Add($closeHelpButton)
    $helpForm.CancelButton = $closeHelpButton

    $topicList.Add_SelectedIndexChanged({
        if ($topicList.SelectedIndex -lt 0) { return }
        $selectedTopic = [string]$topicList.SelectedItem
        $script:helpTopic = $selectedTopic
        $topicTitle.Text = $selectedTopic
        $content.Text = [string]$topics[$selectedTopic]
        $content.SelectionStart = 0
        $content.ScrollToCaret()
    })
    $readmeButton.Add_Click({ Open-ExternalPath (Join-Path $scriptDir "README.md") $false })
    $closeHelpButton.Add_Click({ $helpForm.Close() })
    $helpForm.Add_FormClosing({
        $script:helpWindowWidth = $helpForm.Width
        $script:helpWindowHeight = $helpForm.Height
        if ($topicList.SelectedIndex -ge 0) { $script:helpTopic = [string]$topicList.SelectedItem }
    })

    $selectedIndex = $topicList.Items.IndexOf($script:helpTopic)
    $topicList.SelectedIndex = if ($selectedIndex -ge 0) { $selectedIndex } else { 0 }
    [void]$helpForm.ShowDialog($form)
    $helpForm.Dispose()
}

function Show-ExportResult($result, [string]$outputDirectory, [int]$pageCount) {
    $atlasPaths = @($result.atlases)
    if ($atlasPaths.Count -eq 0) { $atlasPaths = @([string]$result.atlas) }

    $resultForm = New-Object System.Windows.Forms.Form
    $resultForm.Text = "생성 완료"
    $resultForm.StartPosition = "CenterParent"
    $resultForm.FormBorderStyle = "FixedDialog"
    $resultForm.MaximizeBox = $false
    $resultForm.MinimizeBox = $false
    $resultForm.ClientSize = New-Object System.Drawing.Size(540, 190)
    $resultForm.Font = New-Object System.Drawing.Font("Malgun Gothic", 9)

    $summary = New-Object System.Windows.Forms.Label
    $summary.Location = New-Object System.Drawing.Point(18, 15)
    $summary.Size = New-Object System.Drawing.Size(505, 45)
    $summary.Text = "PNG와 JSON 생성이 완료되었습니다.`r`n아틀라스 $($pageCount)페이지  |  $outputDirectory"
    $resultForm.Controls.Add($summary)

    $pageCombo = New-Object System.Windows.Forms.ComboBox
    $pageCombo.Location = New-Object System.Drawing.Point(18, 67)
    $pageCombo.Size = New-Object System.Drawing.Size(300, 25)
    $pageCombo.DropDownStyle = "DropDownList"
    foreach ($atlasPath in $atlasPaths) { [void]$pageCombo.Items.Add([IO.Path]::GetFileName([string]$atlasPath)) }
    if ($pageCombo.Items.Count -gt 0) { $pageCombo.SelectedIndex = 0 }
    $resultForm.Controls.Add($pageCombo)

    $openAtlasButton = New-Object System.Windows.Forms.Button
    $openAtlasButton.Text = "선택 PNG 열기"
    $openAtlasButton.Location = New-Object System.Drawing.Point(330, 64)
    $openAtlasButton.Size = New-Object System.Drawing.Size(190, 32)
    $resultForm.Controls.Add($openAtlasButton)

    $openFolderButton = New-Object System.Windows.Forms.Button
    $openFolderButton.Text = "출력 폴더 열기"
    $openFolderButton.Location = New-Object System.Drawing.Point(18, 120)
    $openFolderButton.Size = New-Object System.Drawing.Size(150, 36)
    $resultForm.Controls.Add($openFolderButton)

    $openJsonButton = New-Object System.Windows.Forms.Button
    $openJsonButton.Text = "atlas.json 열기"
    $openJsonButton.Location = New-Object System.Drawing.Point(178, 120)
    $openJsonButton.Size = New-Object System.Drawing.Size(150, 36)
    $resultForm.Controls.Add($openJsonButton)

    $closeButton = New-Object System.Windows.Forms.Button
    $closeButton.Text = "닫기"
    $closeButton.Location = New-Object System.Drawing.Point(370, 120)
    $closeButton.Size = New-Object System.Drawing.Size(150, 36)
    $resultForm.Controls.Add($closeButton)
    $resultForm.CancelButton = $closeButton

    $openAtlasButton.Add_Click({
        if ($pageCombo.SelectedIndex -ge 0) {
            Open-ExternalPath ([string]$atlasPaths[$pageCombo.SelectedIndex]) $false
        }
    })
    $openFolderButton.Add_Click({ Open-ExternalPath $outputDirectory $true })
    $openJsonButton.Add_Click({ Open-ExternalPath ([string]$result.json) $false })
    $closeButton.Add_Click({ $resultForm.Close() })

    [void]$resultForm.ShowDialog($form)
    $resultForm.Dispose()
}

function New-PreviewComposite([string]$imagePath, [string]$backgroundMode = "checker") {
    $sourceImage = [System.Drawing.Image]::FromFile($imagePath)
    $composite = New-Object System.Drawing.Bitmap($sourceImage.Width, $sourceImage.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($composite)
    $tile = $null
    $tileGraphics = $null
    $lightBrush = $null
    $darkBrush = $null
    $textureBrush = $null
    if ($backgroundMode -eq "green") {
        $graphics.Clear([System.Drawing.Color]::FromArgb(0, 177, 64))
    } else {
        $tile = New-Object System.Drawing.Bitmap(32, 32)
        $tileGraphics = [System.Drawing.Graphics]::FromImage($tile)
        $lightBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $darkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Black)
        $tileGraphics.FillRectangle($lightBrush, 0, 0, 32, 32)
        $tileGraphics.FillRectangle($darkBrush, 0, 0, 16, 16)
        $tileGraphics.FillRectangle($darkBrush, 16, 16, 16, 16)
        $textureBrush = New-Object System.Drawing.TextureBrush($tile)
        $graphics.FillRectangle($textureBrush, 0, 0, $composite.Width, $composite.Height)
    }
    $graphics.DrawImageUnscaled($sourceImage, 0, 0)
    $sourceImage.Dispose()
    $graphics.Dispose()
    if ($textureBrush) { $textureBrush.Dispose() }
    if ($tileGraphics) { $tileGraphics.Dispose() }
    if ($lightBrush) { $lightBrush.Dispose() }
    if ($darkBrush) { $darkBrush.Dispose() }
    if ($tile) { $tile.Dispose() }
    return $composite
}

function Show-AtlasPreview($result) {
    $atlasPaths = @($result.atlases)
    if ($atlasPaths.Count -eq 0) { $atlasPaths = @([string]$result.atlas) }

    $previewForm = New-Object System.Windows.Forms.Form
    $previewForm.Text = "아틀라스 미리보기"
    $previewForm.StartPosition = "CenterParent"
    $previewForm.Size = New-Object System.Drawing.Size(1000, 720)
    $previewForm.MinimumSize = New-Object System.Drawing.Size(800, 480)
    $previewForm.Font = New-Object System.Drawing.Font("Malgun Gothic", 9)

    $summary = New-Object System.Windows.Forms.Label
    $summary.Location = New-Object System.Drawing.Point(12, 10)
    $summary.Size = New-Object System.Drawing.Size(440, 25)
    $summary.Anchor = "Top,Left,Right"
    $summary.Text = "문장 $($result.entry_count)개  |  아틀라스 $($result.page_count)페이지"
    $previewForm.Controls.Add($summary)

    $backgroundLabel = New-Object System.Windows.Forms.Label
    $backgroundLabel.Text = "배경"
    $backgroundLabel.Location = New-Object System.Drawing.Point(465, 9)
    $backgroundLabel.Size = New-Object System.Drawing.Size(42, 25)
    $backgroundLabel.TextAlign = "MiddleLeft"
    $backgroundLabel.Anchor = "Top,Right"
    $previewForm.Controls.Add($backgroundLabel)

    $backgroundCombo = New-Object System.Windows.Forms.ComboBox
    $backgroundCombo.Location = New-Object System.Drawing.Point(510, 8)
    $backgroundCombo.Size = New-Object System.Drawing.Size(180, 25)
    $backgroundCombo.Anchor = "Top,Right"
    $backgroundCombo.DropDownStyle = "DropDownList"
    [void]$backgroundCombo.Items.AddRange(@("흰색/검은색 체크무늬", "초록 바탕"))
    $previewForm.Controls.Add($backgroundCombo)

    $pageCombo = New-Object System.Windows.Forms.ComboBox
    $pageCombo.Location = New-Object System.Drawing.Point(700, 8)
    $pageCombo.Size = New-Object System.Drawing.Size(262, 25)
    $pageCombo.Anchor = "Top,Right"
    $pageCombo.DropDownStyle = "DropDownList"
    for ($index = 0; $index -lt $atlasPaths.Count; $index++) {
        [void]$pageCombo.Items.Add("페이지 $index - " + [IO.Path]::GetFileName([string]$atlasPaths[$index]))
    }
    $previewForm.Controls.Add($pageCombo)

    $warningBox = New-Object System.Windows.Forms.TextBox
    $warningBox.Location = New-Object System.Drawing.Point(12, 40)
    $warningBox.Size = New-Object System.Drawing.Size(950, 70)
    $warningBox.Multiline = $true
    $warningBox.ReadOnly = $true
    $warningBox.ScrollBars = "Vertical"
    $warningBox.Anchor = "Top,Left,Right"
    $warningText = Format-Diagnostics $result.warnings
    $warningBox.Text = if ($warningText) { "경고:`r`n$warningText" } else { "검사 결과: 오류나 경고가 없습니다." }
    $previewForm.Controls.Add($warningBox)

    $scrollPanel = New-Object System.Windows.Forms.Panel
    $scrollPanel.Location = New-Object System.Drawing.Point(12, 120)
    $scrollPanel.Size = New-Object System.Drawing.Size(950, 545)
    $scrollPanel.Anchor = "Top,Bottom,Left,Right"
    $scrollPanel.AutoScroll = $true
    $scrollPanel.BorderStyle = "FixedSingle"
    $previewForm.Controls.Add($scrollPanel)

    $picture = New-Object System.Windows.Forms.PictureBox
    $picture.Location = New-Object System.Drawing.Point(0, 0)
    $picture.SizeMode = "Normal"
    $scrollPanel.Controls.Add($picture)

    $updatePreview = {
        if ($pageCombo.SelectedIndex -lt 0) { return }
        if ($picture.Image) {
            $oldImage = $picture.Image
            $picture.Image = $null
            $oldImage.Dispose()
        }
        $backgroundMode = if ($backgroundCombo.SelectedIndex -eq 1) { "green" } else { "checker" }
        $script:previewBackground = $backgroundMode
        $pageImage = New-PreviewComposite ([string]$atlasPaths[$pageCombo.SelectedIndex]) $backgroundMode
        $picture.Image = $pageImage
        $picture.Size = New-Object System.Drawing.Size($pageImage.Width, $pageImage.Height)
        $currentPage = $pageCombo.SelectedIndex + 1
        $summary.Text = (
            "문장 $($result.entry_count)개  |  페이지 $currentPage/$($atlasPaths.Count)" +
            "  |  크기 $($pageImage.Width) × $($pageImage.Height)px"
        )
        $scrollPanel.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
    }
    $pageCombo.Add_SelectedIndexChanged($updatePreview)
    $backgroundCombo.Add_SelectedIndexChanged($updatePreview)
    $backgroundCombo.SelectedIndex = if ($script:previewBackground -eq "green") { 1 } else { 0 }
    $pageCombo.SelectedIndex = 0

    [void]$previewForm.ShowDialog($form)
    if ($picture.Image) {
        $oldImage = $picture.Image
        $picture.Image = $null
        $oldImage.Dispose()
    }
    $previewForm.Dispose()
}

$addFontButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = "추가할 폰트 선택"
    $dialog.Filter = "폰트 파일 (*.ttf;*.otf;*.ttc)|*.ttf;*.otf;*.ttc"
    if ($dialog.ShowDialog() -ne "OK") { return }
    try {
        $source = Get-Item -LiteralPath $dialog.FileName
        $destination = Join-Path $fontsDir $source.Name
        $counter = 2
        while ((Test-Path -LiteralPath $destination) -and
               ((Get-FileHash -LiteralPath $source.FullName).Hash -ne (Get-FileHash -LiteralPath $destination).Hash)) {
            $destination = Join-Path $fontsDir ("{0}_{1}{2}" -f $source.BaseName, $counter, $source.Extension.ToLowerInvariant())
            $counter++
        }
        if (-not (Test-Path -LiteralPath $destination)) {
            Copy-Item -LiteralPath $source.FullName -Destination $destination
        }
        Refresh-Fonts ([IO.Path]::GetFileName($destination))
        $status.Text = "폰트 추가됨: " + [IO.Path]::GetFileName($destination)
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "폰트 추가 실패", "OK", "Error") | Out-Null
    }
})

$fontCombo.Add_SelectedIndexChanged({ Update-FontButtons })

$deleteFontButton.Add_Click({
    $fontName = Get-SelectedFontName
    if (-not $fontName) { return }
    if ($fontName -in $bundledFontNames) {
        [System.Windows.Forms.MessageBox]::Show(
            "기본 제공 폰트는 프로그램에서 삭제할 수 없습니다.",
            "보호된 폰트", "OK", "Information"
        ) | Out-Null
        return
    }
    $choice = [System.Windows.Forms.MessageBox]::Show(
        "추가한 폰트 '$fontName'을 fonts 폴더에서 삭제할까요?`r`n이 작업은 되돌릴 수 없습니다.",
        "폰트 삭제", "YesNo", "Warning"
    )
    if ($choice -ne "Yes") { return }
    try {
        $fontPath = Join-Path $fontsDir $fontName
        if (-not (Test-Path -LiteralPath $fontPath -PathType Leaf)) { throw "폰트 파일을 찾을 수 없습니다." }
        Remove-Item -LiteralPath $fontPath -Force
        Refresh-Fonts
        $status.Text = "폰트 삭제됨: $fontName"
        Save-UserSettings
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "폰트 삭제 실패", "OK", "Error") | Out-Null
    }
})

$openFontsButton.Add_Click({
    try {
        Start-Process -FilePath explorer.exe -ArgumentList @($fontsDir)
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "폰트 폴더 열기 실패", "OK", "Error") | Out-Null
    }
})

$outputButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.SelectedPath = $outputBox.Text
    if ($dialog.ShowDialog() -eq "OK") { $outputBox.Text = $dialog.SelectedPath }
})

$openOutputButton.Add_Click({ Open-ExternalPath $outputBox.Text $true })

$alphaMode.Add_SelectedIndexChanged({
    $colorBleed.Enabled = ($alphaMode.SelectedIndex -eq 0)
})

$colorButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.ColorDialog
    if ($dialog.ShowDialog() -eq "OK") {
        $colorBox.Text = "#{0:X2}{1:X2}{2:X2}FF" -f $dialog.Color.R, $dialog.Color.G, $dialog.Color.B
    }
})

$helpButton.Add_Click({
    Show-HelpWindow
    Save-UserSettings
})

$editor.Add_CellValueChanged({
    param($sender, $eventArgs)
    if ($eventArgs.ColumnIndex -ge 0) { [void](Update-RowValidation) }
})
$editor.Add_RowsAdded({ [void](Update-RowValidation) })
$editor.Add_RowsRemoved({ [void](Update-RowValidation) })
$editor.Add_DataError({ param($sender, $eventArgs) $eventArgs.ThrowException = $false })
$multilineEditKeyDown = {
    param($sender, $eventArgs)
    if ($eventArgs.Shift -and $eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
        $sender.SelectedText = "`r`n"
        $eventArgs.SuppressKeyPress = $true
        $eventArgs.Handled = $true
    }
}
$editor.Add_EditingControlShowing({
    param($sender, $eventArgs)
    if ($eventArgs.Control -isnot [System.Windows.Forms.TextBox]) { return }
    $eventArgs.Control.Remove_KeyDown($multilineEditKeyDown)
    $isTextColumn = $editor.CurrentCell -and $editor.CurrentCell.OwningColumn.Name -eq "Text"
    $eventArgs.Control.Multiline = [bool]$isTextColumn
    $eventArgs.Control.AcceptsReturn = [bool]$isTextColumn
    $eventArgs.Control.WordWrap = $false
    if ($isTextColumn) { $eventArgs.Control.Add_KeyDown($multilineEditKeyDown) }
})

$addRowButton.Add_Click({
    $rowIndex = $editor.Rows.Add("", "")
    $editor.ClearSelection()
    $editor.CurrentCell = $editor.Rows[$rowIndex].Cells["Id"]
    $editor.Rows[$rowIndex].Selected = $true
    $editor.BeginEdit($true)
})

$deleteRowButton.Add_Click({
    $selectedRows = @($editor.SelectedRows | Where-Object { -not $_.IsNewRow } | Sort-Object Index -Descending)
    if ($selectedRows.Count -eq 0) {
        $status.Text = "삭제할 행을 선택하세요."
        return
    }
    $choice = [System.Windows.Forms.MessageBox]::Show(
        "선택한 $($selectedRows.Count)개 문장을 삭제할까요?",
        "문장 삭제", "YesNo", "Warning"
    )
    if ($choice -ne "Yes") { return }
    Invoke-EditorBatch {
        foreach ($row in $selectedRows) { $editor.Rows.RemoveAt($row.Index) }
    }
    $status.Text = "$($selectedRows.Count)개 문장을 삭제했습니다."
})
$editor.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq 'Delete' -and -not $editor.IsCurrentCellInEditMode) {
        $eventArgs.SuppressKeyPress = $true
        $deleteRowButton.PerformClick()
    }
})

$searchButton.Add_Click({ Find-NextEditorRow })
$searchBox.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
        Find-NextEditorRow
        $eventArgs.SuppressKeyPress = $true
    }
})

$exportTxtButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Title = "문장 목록 TXT 내보내기"
    $dialog.Filter = "텍스트 파일 (*.txt)|*.txt"
    $dialog.DefaultExt = "txt"
    $dialog.FileName = "texts.txt"
    if ($dialog.ShowDialog() -ne "OK") { return }
    try {
        Get-EditorSource | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8
        $status.Text = "TXT 내보내기 완료: " + [IO.Path]::GetFileName($dialog.FileName)
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "TXT 내보내기 실패", "OK", "Error") | Out-Null
    }
})

$exportJsonButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Title = "문장 목록 JSON 내보내기"
    $dialog.Filter = "JSON 파일 (*.json)|*.json"
    $dialog.DefaultExt = "json"
    $dialog.FileName = "texts.json"
    if ($dialog.ShowDialog() -ne "OK") { return }
    try {
        $entries = @(Get-EditorEntries)
        $json = ConvertTo-Json -InputObject $entries -Depth 3
        $json | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8
        $status.Text = "JSON 내보내기 완료: " + [IO.Path]::GetFileName($dialog.FileName)
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "JSON 내보내기 실패", "OK", "Error") | Out-Null
    }
})

$saveProjectButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Title = "텍스트 아틀라스 프로젝트 저장"
    $dialog.Filter = "Text Atlas 프로젝트 (*.textatlas.json)|*.textatlas.json"
    $dialog.DefaultExt = "textatlas.json"
    $dialog.AddExtension = $true
    $dialog.InitialDirectory = $scriptDir
    $dialog.FileName = "project.textatlas.json"
    if ($dialog.ShowDialog() -ne "OK") { return }
    try {
        Write-StateFile $dialog.FileName
        $projectLabel.Text = [IO.Path]::GetFileName($dialog.FileName)
        $status.Text = "프로젝트 저장됨: " + [IO.Path]::GetFileName($dialog.FileName)
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "프로젝트 저장 실패", "OK", "Error") | Out-Null
    }
})

function Confirm-ProjectReplacement {
    $choice = [System.Windows.Forms.MessageBox]::Show(
        $form, "현재 문장과 설정을 선택한 프로젝트로 교체할까요?`r`n저장하지 않은 변경 사항은 사라집니다.",
        "프로젝트 열기", "YesNo", "Warning", "Button2"
    )
    return $choice -eq "Yes"
}

function Open-EditorProject([string]$path) {
    $state = Read-StateFile $path
    if ($state.source -isnot [string] -or ($state.format -and $state.format -ne 'DX12TextAtlasProject')) {
        throw "텍스트 아틀라스 프로젝트 파일을 선택하세요. 문장 목록은 '가져오기'를 사용하세요."
    }
    if (-not (Confirm-ProjectReplacement)) { return }
    $previousState = Get-CurrentState
    try { $missingFont = Apply-State $state }
    catch {
        [void](Apply-State $previousState)
        throw
    }
    $projectLabel.Text = [IO.Path]::GetFileName($path)
    $status.Text = "프로젝트를 불러왔습니다: " + $projectLabel.Text
    if ($missingFont) {
        [System.Windows.Forms.MessageBox]::Show(
            "프로젝트의 폰트 '$missingFont'가 등록되어 있지 않아 현재 기본 폰트를 사용합니다.",
            "폰트 없음", "OK", "Warning"
        ) | Out-Null
    }
    Save-UserSettings
}

$loadProjectButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = "텍스트 아틀라스 프로젝트 열기"
    $dialog.Filter = "Text Atlas 프로젝트 (*.textatlas.json)|*.textatlas.json|JSON 파일 (*.json)|*.json"
    $dialog.InitialDirectory = $scriptDir
    if ($dialog.ShowDialog() -ne "OK") { return }
    try {
        Open-EditorProject $dialog.FileName
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "프로젝트 열기 실패", "OK", "Error") | Out-Null
    }
})

$loadButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Filter = "텍스트/JSON (*.txt;*.json)|*.txt;*.json|모든 파일 (*.*)|*.*"
    if ($dialog.ShowDialog() -ne "OK") { return }
    try {
        Import-TextEntries $dialog.FileName
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "불러오기 실패", "OK", "Error") | Out-Null
    }
})

$previewButton.Add_Click({
    $previewDir = Join-Path ([IO.Path]::GetTempPath()) ("text-exporter-preview-" + [guid]::NewGuid().ToString())
    try {
        $config = Get-ExportConfig $previewDir
        $config.action = "preview"
        $result = Invoke-AtlasCli $config
        $errors = Format-Diagnostics $result.errors
        if ($errors) {
            $status.Text = "검사 실패: 입력 내용을 확인하세요."
            [System.Windows.Forms.MessageBox]::Show($errors, "검사 오류", "OK", "Error") | Out-Null
            return
        }
        $status.Text = "검사 완료: 문장 $($result.entry_count)개, 아틀라스 $($result.page_count)페이지"
        Save-UserSettings
        Show-AtlasPreview $result
        Save-UserSettings
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "미리보기 실패", "OK", "Error") | Out-Null
    } finally {
        if (Test-Path -LiteralPath $previewDir) { Remove-Item -LiteralPath $previewDir -Recurse -Force }
    }
})

$generateButton.Add_Click({
    try {
        $config = Get-ExportConfig $outputBox.Text
        $config.action = "validate"
        $inspection = Invoke-AtlasCli $config
        $errors = Format-Diagnostics $inspection.errors
        if ($errors) {
            $status.Text = "생성 중단: 입력 오류가 있습니다."
            [System.Windows.Forms.MessageBox]::Show($errors, "생성 전 검사 오류", "OK", "Error") | Out-Null
            return
        }
        $warnings = Format-Diagnostics $inspection.warnings
        if ($warnings) {
            $choice = [System.Windows.Forms.MessageBox]::Show(
                "$warnings`r`n`r`n경고가 있지만 계속 생성할까요?",
                "생성 전 검사 경고", "YesNo", "Warning"
            )
            if ($choice -ne "Yes") { return }
        }
        $config.Remove("action")
        $result = Invoke-AtlasCli $config
        $status.Text = "완료: 아틀라스 $($inspection.page_count)페이지, atlas.json"
        Save-UserSettings
        Show-ExportResult $result $outputBox.Text ([int]$inspection.page_count)
    } catch {
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, "생성 실패", "OK", "Error") | Out-Null
    }
})

$spriteSizeMode.Add_SelectedIndexChanged({ Update-SpriteSizeControls })
Update-SpriteSizeControls
Refresh-Fonts
[void](Update-RowValidation)
if ($MyInvocation.InvocationName -ne '.') {
    $form.Add_FormClosing({ Save-UserSettings })
    Load-UserSettings
    [void]$form.ShowDialog()
}
