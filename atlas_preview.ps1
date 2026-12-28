function New-PreviewControl($parent, $type, $text, $x, $y, $width, $height, $anchor = 'Top,Left') {
    $control = New-Object "System.Windows.Forms.$type"
    $control.Location = [Drawing.Point]::new($x, $y)
    $control.Size = [Drawing.Size]::new($width, $height)
    $control.Anchor = $anchor
    $control.Text = $text
    switch ($type) {
        'Label' {
            $control.TextAlign = 'MiddleLeft'
            $control.UseMnemonic = $false
            $control.AutoEllipsis = $true
        }
        'ComboBox' { $control.DropDownStyle = 'DropDownList' }
        'Button' {
            $control.FlatStyle = 'Flat'
            $control.FlatAppearance.BorderColor = [Drawing.ColorTranslator]::FromHtml('#C9D3E1')
            $control.BackColor = [Drawing.Color]::White
            $control.Cursor = [Windows.Forms.Cursors]::Hand
        }
    }
    $parent.Controls.Add($control)
    return $control
}

function Update-PreviewInfo($view) {
    $sprite = $view.Canvas.SelectedSprite
    if ($null -eq $sprite) {
        $view.Title.Text = '문장 위에 마우스를 올려 ID와 UV 좌표를 확인하세요.'
        $view.Info.Text = '클릭하면 정보 고정  ·  다시 클릭하면 해제'
        return
    }
    $prefix = if ($view.Canvas.Pinned) { '[고정]  ' } else { '' }
    $view.Title.Text = $prefix + $sprite.Id + '     ' + ($sprite.Text -replace '\r?\n', ' ↵ ')
    $r = $sprite.Bounds
    $uv = [string]::Format([Globalization.CultureInfo]::InvariantCulture,
        '({0:F6}, {1:F6}) → ({2:F6}, {3:F6})', [object[]]$sprite.UV)
    $view.Info.Text = "위치  $($r.X), $($r.Y) px     크기  $($r.Width) × $($r.Height) px     UV  $uv"
}

function Update-PreviewZoom($view) {
    $view.Adjusting = $true
    try {
        $percent = $view.Canvas.ZoomPercent
        $view.Zoom.SelectedIndex = if ($percent) { [array]::IndexOf([TextExporter.PreviewCanvas]::ZoomLevels, $percent) + 1 } else { 0 }
        $view.Fit.Visible = $percent -gt 0
        $view.Ratio.Visible = $percent -eq 0
        $view.Ratio.Text = '{0:0.#}%' -f ($view.Canvas.ViewScale * 100)
    } finally { $view.Adjusting = $false }
}

function Update-PreviewPage($view) {
    $index = $view.Pages.SelectedIndex
    if ($index -lt 0) { return }
    $texture = $view.Metadata.textures[$index]
    $items = $view.ByPage[$index]
    $view.Canvas.LoadPage($view.Paths[$index], $items.ToArray(), $view.Padding,
        ($view.Metadata.rendering.alpha_mode -eq 'premultiplied'))
    $view.Summary.Text = "$($texture.width) × $($texture.height) px     현재 $($items.Count)개  /  전체 $($view.Total)개"
    Update-PreviewInfo $view
    Update-PreviewZoom $view
}

function Set-PreviewBackground($view, [string]$mode) {
    $view.Canvas.GrayChecker = $mode -eq 'gray'
    $view.Canvas.Matte = switch ($mode) {
        'gray'    { [Drawing.Color]::Empty }
        'checker' { [Drawing.Color]::Empty }
        'green'   { [Drawing.Color]::FromArgb(0, 177, 64) }
        'black'   { [Drawing.Color]::Black }
        'white'   { [Drawing.Color]::White }
        default   { [Drawing.ColorTranslator]::FromHtml($mode) }
    }
    $script:previewBackground = $mode
    $view.Canvas.Invalidate()
    $view.Adjusting = $true
    try {
        $index = [array]::IndexOf($view.Modes, $mode.ToLowerInvariant())
        $view.Background.SelectedIndex = if ($index -lt 0) { $view.Modes.Count } else { $index }
        $view.Custom.BackColor = if ($index -lt 0) { $view.Canvas.Matte } else { [Drawing.Color]::White }
        $view.Custom.ForeColor = if ($view.Custom.BackColor.GetBrightness() -lt 0.55) { [Drawing.Color]::White } else { [Drawing.Color]::Black }
    } finally { $view.Adjusting = $false }
}

function Select-PreviewBackground($view) {
    $dialog = New-Object System.Windows.Forms.ColorDialog
    try {
        if (-not $view.Canvas.Matte.IsEmpty) { $dialog.Color = $view.Canvas.Matte }
        if ($dialog.ShowDialog($view.Window) -eq 'OK') {
            Set-PreviewBackground $view ('#{0:X2}{1:X2}{2:X2}' -f $dialog.Color.R, $dialog.Color.G, $dialog.Color.B)
        } else { Set-PreviewBackground $view $script:previewBackground }
    } finally { $dialog.Dispose() }
}

function New-AtlasPreview($result) {
    if (-not ('TextExporter.PreviewCanvas' -as [type])) {
        Add-Type -Path (Join-Path $scriptDir 'PreviewCanvas.cs') -ReferencedAssemblies System.Drawing,System.Windows.Forms -ErrorAction Stop
    }
    $metadata = Get-Content -LiteralPath $result.json -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    $paths = @($result.atlases)
    if (-not $paths.Count) { $paths = @($result.atlas) }
    $byPage = @{}
    for ($i = 0; $i -lt $paths.Count; $i++) {
        $byPage[$i] = New-Object 'System.Collections.Generic.List[TextExporter.PreviewSprite]'
    }
    foreach ($entry in $metadata.sprites.PSObject.Properties) {
        $item = $entry.Value
        $sprite = [TextExporter.PreviewSprite]::new()
        $sprite.Id = $entry.Name
        $sprite.Text = $item.text
        $sprite.UV = $item.uv
        $sprite.Bounds = [Drawing.Rectangle]::new($item.x, $item.y, $item.width, $item.height)
        $byPage[[int]$item.texture_index].Add($sprite)
    }

    $window = New-Object System.Windows.Forms.Form
    try {
        $window.Text = '아틀라스 미리보기'
        $window.StartPosition = 'CenterParent'
        $window.Font = $form.Font
        $window.BackColor = $form.BackColor
        $window.ForeColor = $form.ForeColor
        $window.ClientSize = [Drawing.Size]::new(1000, 640)
        $window.MinimumSize = [Drawing.Size]::new(800, 480)
        $view = @{
            Window = $window
            Paths = $paths
            Metadata = $metadata
            ByPage = $byPage
            Total = $result.entry_count
            Padding = [int]$result.rendered_padding
            Modes = @('gray','checker','black','white','green')
            Adjusting = $false
        }
        $window.Tag = $view
        $view.Pages = New-PreviewControl $window ComboBox '' 16 16 205 26
        $view.Pages.AccessibleName = '아틀라스 페이지'
        for ($i = 0; $i -lt $paths.Count; $i++) {
            [void]$view.Pages.Items.Add("페이지 $($i + 1)/$($paths.Count)   ·   " + [IO.Path]::GetFileName($paths[$i]))
        }
        $view.Summary = New-PreviewControl $window Label '' 236 12 465 30 'Top,Left,Right'
        [void](New-PreviewControl $window Label '배경' 724 12 38 30 'Top,Right')
        $view.Background = New-PreviewControl $window ComboBox '' 762 16 132 26 'Top,Right'
        $view.Background.AccessibleName = '미리보기 배경'
        $view.Background.Items.AddRange(@('회색 체크무늬','흑백 체크무늬','검정','흰색','초록 바탕','사용자 지정'))
        $view.Custom = New-PreviewControl $window Button '색 선택' 904 12 80 31 'Top,Right'

        $view.Minus = New-PreviewControl $window Button '−' 16 54 34 31
        $view.Minus.AccessibleName = '축소'
        $view.Zoom = New-PreviewControl $window ComboBox '' 56 58 106 26
        $view.Zoom.AccessibleName = '확대 배율'
        [void]$view.Zoom.Items.Add('화면 맞춤')
        foreach ($level in [TextExporter.PreviewCanvas]::ZoomLevels) { [void]$view.Zoom.Items.Add("$level%") }
        $view.Plus = New-PreviewControl $window Button '+' 168 54 34 31
        $view.Plus.AccessibleName = '확대'
        $view.Actual = New-PreviewControl $window Button '100%' 210 54 62 31
        $view.Ratio = New-PreviewControl $window Label '' 282 54 64 31
        $view.Fit = New-PreviewControl $window Button '맞춤' 280 54 62 31
        $view.UV = New-PreviewControl $window CheckBox 'UV 경계' 360 54 90 31
        $view.UV.ForeColor = [Drawing.ColorTranslator]::FromHtml('#036B94')
        $view.PaddingToggle = New-PreviewControl $window CheckBox "패딩 $($view.Padding)px" 456 54 116 31
        $view.PaddingToggle.Enabled = $view.Padding -gt 0
        $view.PaddingToggle.ForeColor = [Drawing.ColorTranslator]::FromHtml('#9A4E05')
        $hint = New-PreviewControl $window Label '휠로 확대·축소  ·  드래그로 이동' 576 54 408 31 'Top,Left,Right'
        $hint.TextAlign = 'MiddleRight'
        $hint.ForeColor = [Drawing.Color]::SlateGray

        $top = 96
        $warnings = Format-Diagnostics $result.warnings
        if ($warnings) {
            $notice = New-PreviewControl $window TextBox '' 16 $top 968 60 'Top,Left,Right'
            $notice.Multiline = $true
            $notice.ReadOnly = $true
            $notice.ScrollBars = 'Vertical'
            $notice.Height = 60
            $notice.BackColor = [Drawing.Color]::Cornsilk
            $notice.Text = "검사 경고`r`n$warnings"
            $top += 70
        }
        $view.Canvas = [TextExporter.PreviewCanvas]::new()
        $view.Canvas.AccessibleName = '아틀라스 이미지'
        $view.Canvas.Bounds = [Drawing.Rectangle]::new(16, $top, 968, (514 - $top))
        $view.Canvas.Anchor = 'Top,Bottom,Left,Right'
        $window.Controls.Add($view.Canvas)
        $view.Title = New-PreviewControl $window Label '' 16 522 968 24 'Bottom,Left,Right'
        $view.Title.Font = [Drawing.Font]::new($form.Font, [Drawing.FontStyle]::Bold)
        $view.Info = New-PreviewControl $window Label '' 16 546 968 24 'Bottom,Left,Right'
        $view.Info.ForeColor = [Drawing.ColorTranslator]::FromHtml('#41536E')
        $check = if ($warnings) { '경고 있음' } else { '검사 통과' }
        $destination = New-PreviewControl $window Label "$check    ·    출력 폴더   $($outputBox.Text)" 16 587 682 36 'Bottom,Left,Right'
        $view.Close = New-PreviewControl $window Button '닫기' 708 587 100 36 'Bottom,Right'
        $view.Close.DialogResult = 'Cancel'
        $window.CancelButton = $view.Close
        $view.Generate = New-PreviewControl $window Button 'PNG + JSON 생성' 818 587 166 36 'Bottom,Right'
        $view.Generate.BackColor = $generateButton.BackColor
        $view.Generate.ForeColor = [Drawing.Color]::White
        $view.Generate.FlatAppearance.BorderSize = 0
        $view.Generate.DialogResult = 'OK'
        $window.KeyPreview = $true
        $window.Add_KeyDown({
            param($s, $e)
            if ($e.Control -and $e.KeyCode -eq 'Enter' -and -not $e.Shift -and -not $e.Alt) {
                $e.SuppressKeyPress = $true
                $s.Tag.Generate.PerformClick()
            }
        })
        if ([string]::IsNullOrWhiteSpace($outputBox.Text)) {
            $destination.Text = '메인 창에서 출력 폴더를 먼저 지정하세요.'
            $view.Generate.Enabled = $false
        }

        $view.Pages.Add_SelectedIndexChanged({ param($s, $e) Update-PreviewPage $s.FindForm().Tag })
        $view.Canvas.Add_ViewChanged({ param($s, $e) Update-PreviewZoom $s.FindForm().Tag })
        $view.Canvas.Add_SelectionChanged({ param($s, $e) Update-PreviewInfo $s.FindForm().Tag })
        $view.Zoom.Add_SelectedIndexChanged({
            param($s, $e)
            $v = $s.FindForm().Tag
            if ($v.Adjusting -or $s.SelectedIndex -lt 0) { return }
            $percent = if ($s.SelectedIndex) { [TextExporter.PreviewCanvas]::ZoomLevels[$s.SelectedIndex - 1] } else { 0 }
            $v.Canvas.SetZoom($percent, [Drawing.Point]::new(($v.Canvas.Width / 2), ($v.Canvas.Height / 2)))
        })
        $view.Actual.Add_Click({ param($s, $e) $s.FindForm().Tag.Zoom.SelectedItem = '100%' })
        $view.Fit.Add_Click({ param($s, $e) $s.FindForm().Tag.Zoom.SelectedIndex = 0 })
        $step = {
            param($s, $e)
            $v = $s.FindForm().Tag
            $direction = if ($s -eq $v.Plus) { 1 } else { -1 }
            $v.Canvas.StepZoom($direction, [Drawing.Point]::new(($v.Canvas.Width / 2), ($v.Canvas.Height / 2)))
        }
        $view.Minus.Add_Click($step)
        $view.Plus.Add_Click($step)
        $guides = {
            param($s, $e)
            $v = $s.FindForm().Tag
            $v.Canvas.ShowUV = $v.UV.Checked
            $v.Canvas.ShowPadding = $v.PaddingToggle.Checked
            $v.Canvas.Invalidate()
        }
        $view.UV.Add_CheckedChanged($guides)
        $view.PaddingToggle.Add_CheckedChanged($guides)
        $view.Background.Add_SelectedIndexChanged({
            param($s, $e)
            $v = $s.FindForm().Tag
            if ($v.Adjusting -or $s.SelectedIndex -lt 0) { return }
            if ($s.SelectedIndex -eq $v.Modes.Count) { Select-PreviewBackground $v }
            else { Set-PreviewBackground $v $v.Modes[$s.SelectedIndex] }
        })
        $view.Custom.Add_Click({ param($s, $e) Select-PreviewBackground $s.FindForm().Tag })
        Set-PreviewBackground $view $script:previewBackground
        $view.Pages.SelectedIndex = 0
        return $view
    } catch {
        $window.Dispose()
        throw
    }
}

function Show-AtlasPreview($result) {
    $view = New-AtlasPreview $result
    try { return $view.Window.ShowDialog($form) }
    finally { $view.Window.Dispose() }
}
