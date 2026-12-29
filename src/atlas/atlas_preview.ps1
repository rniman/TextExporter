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

function Select-PreviewSprite($view, $sprite) {
    if ($sprite) { $view.Pages.SelectedIndex = $sprite.Page }
    $view.Canvas.Reveal($sprite, $false)
}

function Find-PreviewSprite($view, [int]$step = 0) {
    if (-not $step) {
        $query = $view.Search.Text.Trim()
        $view.Hits.Clear()
        $view.Position = 0
        if ($query) {
            foreach ($list in $view.ByPage) {
                foreach ($item in $list) {
                    if ($item.Id.IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $item.Text.IndexOf($query, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        $view.Hits.Add($item)
                    }
                }
            }
        }
        $view.Previous.Enabled = $view.Next.Enabled = $view.Hits.Count -gt 0
        $view.Clear.Enabled = $view.Search.Text.Length -gt 0
        if (-not $view.Hits.Count) {
            $view.Match.Text = if ($query) { '결과 없음' } else { '' }
            Select-PreviewSprite $view $null
            return
        }
    } elseif (-not $view.Hits.Count) { return }
    else {
        $view.Position = ($view.Position + $step + $view.Hits.Count) % $view.Hits.Count
    }
    $view.Match.Text = "$($view.Position + 1) / $($view.Hits.Count)"
    Select-PreviewSprite $view $view.Hits[$view.Position]
}

function Set-PreviewClipboard([string]$text) { [Windows.Forms.Clipboard]::SetText($text) }

function Copy-PreviewValue($view, [string]$field) {
    $sprite = $view.Canvas.SelectedSprite
    if (-not $sprite) { return }
    $value = $sprite.Id
    if ($field -eq 'UV') {
        # Copy the original JSON values, without the rounding used for the display or canvas.
        $value = ConvertTo-Json -InputObject $view.Metadata.sprites.PSObject.Properties[$sprite.Id].Value.uv -Compress
    }
    try {
        Set-PreviewClipboard $value
        $view.Feedback.Text = "$field 복사 완료"
    } catch { $view.Feedback.Text = '복사 실패 · 클립보드를 확인하세요.' }
}

function Request-PreviewEdit($view, $sprite) {
    if (-not $sprite) { return }
    $view.EditId = $sprite.Id
    $view.Window.DialogResult = 'Cancel'
}

function Show-EditorSprite([string]$id) {
    foreach ($row in $editor.Rows) {
        if ($row.IsNewRow -or $row.Cells[0].Value -cne $id) { continue }
        if (-not $row.Visible) { Reset-EditorFilter }
        $editor.ClearSelection()
        $editor.CurrentCell = $row.Cells['Text']
        $row.Selected = $true
        [void]$editor.Focus()
        $status.Text = "미리보기에서 이동 · $($row.Index + 1)행 · $id"
        return
    }
}

function Update-PreviewInfo($view) {
    $sprite = $view.Canvas.SelectedSprite
    $view.Feedback.Text = ''
    $view.CopyId.Enabled = $view.CopyUV.Enabled = $view.Edit.Enabled = $view.FocusSprite.Enabled = $view.Canvas.Pinned
    if ($null -eq $sprite) {
        $view.Title.Text = '문장 위에 마우스를 올려 ID와 UV 좌표를 확인하세요.'
        $view.Info.Text = '클릭으로 고정 또는 해제  ·  더블클릭으로 편집 표 이동'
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
        $view.Custom.BackColor = if ($index -lt 0) { $view.Canvas.Matte } else { $palette.Button }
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
        Add-Type -Path (Join-Path $PSScriptRoot 'PreviewCanvas.cs') -ReferencedAssemblies System.Drawing,System.Windows.Forms -ErrorAction Stop
    }
    $metadata = Get-Content -LiteralPath $result.json -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    $paths = @($result.atlases)
    if (-not $paths.Count) { $paths = @($result.atlas) }
    $byPage = @()
    for ($i = 0; $i -lt $paths.Count; $i++) {
        $byPage += ,([Collections.Generic.List[TextExporter.PreviewSprite]]::new())
    }
    $activeId = if ($editor.CurrentRow -and $editor.CurrentRow.Visible) { [string]$editor.CurrentRow.Cells['Id'].Value }
    $activeSprite = $null
    foreach ($entry in $metadata.sprites.PSObject.Properties) {
        $item = $entry.Value
        $sprite = [TextExporter.PreviewSprite]::new()
        $sprite.Id = $entry.Name
        $sprite.Text = $item.text
        $sprite.UV = $item.uv
        $sprite.Bounds = [Drawing.Rectangle]::new($item.x, $item.y, $item.width, $item.height)
        $sprite.Page = [int]$item.texture_index
        $byPage[$sprite.Page].Add($sprite)
        if ($sprite.Id -ceq $activeId) { $activeSprite = $sprite }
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
        $view.PaddingToggle = New-PreviewControl $window CheckBox "패딩 $($view.Padding)px" 456 54 116 31
        $view.PaddingToggle.Enabled = $view.Padding -gt 0
        $hint = New-PreviewControl $window Label '휠로 확대·축소  ·  드래그로 이동' 576 54 408 31 'Top,Left,Right'
        $hint.TextAlign = 'MiddleRight'

        [void](New-PreviewControl $window Label '검색' 16 94 38 30)
        $view.Search = New-PreviewControl $window TextBox '' 56 98 372 26 'Top,Left,Right'
        $view.Search.AccessibleName = '전체 페이지 ID 또는 문장 검색'
        $view.Clear = New-PreviewControl $window Button '×' 434 94 30 30 'Top,Right'
        $view.Clear.AccessibleName = '검색어 지우기'
        $view.Match = New-PreviewControl $window Label '' 468 94 92 30 'Top,Right'
        $view.Match.TextAlign = 'MiddleCenter'
        $view.Previous = New-PreviewControl $window Button '이전' 564 94 48 30 'Top,Right'
        $view.Next = New-PreviewControl $window Button '다음' 618 94 48 30 'Top,Right'
        $view.FocusSprite = New-PreviewControl $window Button '선택 맞춤' 684 94 78 30 'Top,Right'
        $view.CopyId = New-PreviewControl $window Button 'ID 복사' 768 94 64 30 'Top,Right'
        $view.CopyUV = New-PreviewControl $window Button 'UV 복사' 838 94 66 30 'Top,Right'
        $view.Edit = New-PreviewControl $window Button '표로 이동' 910 94 74 30 'Top,Right'
        $view.Hits = [Collections.Generic.List[TextExporter.PreviewSprite]]::new()
        $view.Clear.Enabled = $view.Next.Enabled = $view.Previous.Enabled = $false
        $top = 134
        $warnings = Format-Diagnostics $result.warnings
        if ($warnings) {
            $notice = New-PreviewControl $window TextBox '' 16 $top 968 60 'Top,Left,Right'
            $notice.Multiline = $true
            $notice.ReadOnly = $true
            $notice.ScrollBars = 'Vertical'
            $notice.Height = 60
            $notice.Text = "검사 경고`r`n$warnings"
            $top += 70
        }
        $view.Canvas = [TextExporter.PreviewCanvas]::new()
        $view.Canvas.AccessibleName = '아틀라스 이미지'
        $view.Canvas.Bounds = [Drawing.Rectangle]::new(16, $top, 968, (514 - $top))
        $view.Canvas.Anchor = 'Top,Bottom,Left,Right'
        $window.Controls.Add($view.Canvas)
        $view.Title = New-PreviewControl $window Label '' 16 522 740 24 'Bottom,Left,Right'
        $view.Feedback = New-PreviewControl $window Label '' 760 522 224 24 'Bottom,Right'
        $view.Feedback.TextAlign = 'MiddleRight'
        $view.Title.Font = [Drawing.Font]::new($form.Font, [Drawing.FontStyle]::Bold)
        $view.Info = New-PreviewControl $window Label '' 16 546 968 24 'Bottom,Left,Right'
        $check = if ($warnings) { '경고 있음' } else { '검사 통과' }
        $destination = New-PreviewControl $window Label "$check    ·    출력 폴더   $($outputBox.Text)" 16 587 682 36 'Bottom,Left,Right'
        $view.Close = New-PreviewControl $window Button '닫기' 708 587 100 36 'Bottom,Right'
        $view.Close.DialogResult = 'Cancel'
        $window.CancelButton = $view.Close
        $view.Generate = New-PreviewControl $window Button 'PNG + JSON 생성' 818 587 166 36 'Bottom,Right'
        $view.Generate.FlatAppearance.BorderSize = 0
        $view.Generate.DialogResult = 'OK'
        $window.KeyPreview = $true
        $window.Add_KeyDown({
            param($s, $e)
            if ($e.Control -and $e.KeyCode -eq 'F') {
                $e.SuppressKeyPress = $true
                [void]$s.Tag.Search.Focus()
                $s.Tag.Search.SelectAll()
            } elseif ($e.Control -and $e.KeyCode -eq 'Enter' -and -not $e.Shift -and -not $e.Alt) {
                $e.SuppressKeyPress = $true
                $s.Tag.Generate.PerformClick()
            }
        })
        if ([string]::IsNullOrWhiteSpace($outputBox.Text)) {
            $destination.Text = '메인 창에서 출력 폴더를 먼저 지정하세요.'
            $view.Generate.Enabled = $false
        }

        $view.Search.Add_TextChanged({ param($s,$e) Find-PreviewSprite $s.FindForm().Tag })
        $view.Search.Add_KeyDown({
            param($s,$e)
            if ($e.KeyCode -eq 'Enter' -and -not $e.Control) {
                $e.SuppressKeyPress = $true
                $step = if ($e.Shift) { -1 } else { 1 }
                Find-PreviewSprite $s.FindForm().Tag $step
            }
        })
        $view.Clear.Add_Click({ param($s,$e) $box = $s.FindForm().Tag.Search; $box.Clear(); [void]$box.Focus() })
        $view.Previous.Add_Click({ param($s,$e) Find-PreviewSprite $s.FindForm().Tag -1 })
        $view.Next.Add_Click({ param($s,$e) Find-PreviewSprite $s.FindForm().Tag 1 })
        $view.FocusSprite.Add_Click({ param($s,$e) $c = $s.FindForm().Tag.Canvas; $c.Reveal($c.SelectedSprite, $true) })
        $view.CopyId.Add_Click({ param($s,$e) Copy-PreviewValue $s.FindForm().Tag 'ID' })
        $view.CopyUV.Add_Click({ param($s,$e) Copy-PreviewValue $s.FindForm().Tag 'UV' })
        $view.Edit.Add_Click({ param($s,$e) $v = $s.FindForm().Tag; Request-PreviewEdit $v $v.Canvas.SelectedSprite })
        $view.Canvas.Add_MouseDoubleClick({
            param($s,$e)
            if ($e.Button -eq 'Left') { Request-PreviewEdit $s.FindForm().Tag $s.HitTest($e.Location) }
        })
        $view.Pages.Add_SelectionChangeCommitted({ param($s, $e) $s.FindForm().Tag.Search.Clear() })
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
        Set-DialogTheme $window
        $view.Info.ForeColor = $hint.ForeColor = $palette.Muted
        $view.UV.ForeColor = $palette.Link
        $view.PaddingToggle.ForeColor = $palette.Warning
        $view.Feedback.ForeColor = $palette.Accent
        $view.Generate.BackColor = $generateButton.BackColor
        $view.Generate.ForeColor = [Drawing.Color]::White
        $view.Generate.FlatAppearance.MouseOverBackColor = $generateButton.FlatAppearance.MouseOverBackColor
        if ($warnings) {
            $notice.BackColor = $palette.Notice
            $notice.ForeColor = $palette.Warning
        }
        Set-PreviewBackground $view $script:previewBackground
        if ($activeSprite) { Select-PreviewSprite $view $activeSprite }
        else { $view.Pages.SelectedIndex = 0 }
        return $view
    } catch {
        $window.Dispose()
        throw
    }
}

function Show-AtlasPreview($result) {
    $view = New-AtlasPreview $result
    try {
        $choice = $view.Window.ShowDialog($form)
        if ($view.EditId) { return [PSCustomObject]@{ EditId = $view.EditId } }
        return $choice
    }
    finally { $view.Window.Dispose() }
}
