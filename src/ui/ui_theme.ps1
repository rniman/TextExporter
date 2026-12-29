function Get-UiPalette([bool]$dark) {
    $colors = if ($dark) {
        @{
            Surface='#161D2A'; Panel='#202A3A'; Bar='#29374B'; Field='#172233'
            Text='#E5ECF7'; Muted='#B6C5DD'; Border='#425470'; Button='#2B394F'
            Accent='#94C3FF'; Selection='#294F80'; SelectedText='#FFFFFF'
            Invalid='#622F40'; Duplicate='#754320'; Danger='#FFA6AB'; Success='#83E4B3'
            Warning='#FFC780'; Notice='#48371F'; Link='#8FDDFD'
        }
    } else {
        @{
            Surface='#F3F5F9'; Panel='#FFFFFF'; Bar='#E8EDF5'; Field='#FFFFFF'
            Text='#243047'; Muted='#52627B'; Border='#D4DBE5'; Button='#FFFFFF'
            Accent='#174BAE'; Selection='#DBEAFE'; SelectedText='#163D78'
            Invalid='#FFE4E1'; Duplicate='#FFA07A'; Danger='#B22222'; Success='#006400'
            Warning='#8B4513'; Notice='#FFF8DC'; Link='#036B94'
        }
    }
    foreach ($key in @($colors.Keys)) { $colors[$key] = [Drawing.ColorTranslator]::FromHtml($colors[$key]) }
    return $colors
}
$script:darkMode = $false
$script:palette = Get-UiPalette $false

# Native flat buttons otherwise render disabled captions in black on dark surfaces.
$script:paintDisabled = [Windows.Forms.PaintEventHandler]{
    param($sender, $e)
    if ($sender.Enabled -or -not $sender.Text) { return }
    $box = $sender.ClientRectangle
    $box.Inflate(-2,-2)
    $brush = [Drawing.SolidBrush]::new($palette.Panel)
    try {
        $e.Graphics.FillRectangle($brush, $box)
        [Windows.Forms.TextRenderer]::DrawText($e.Graphics, $sender.Text, $sender.Font, $box,
            [Drawing.ColorTranslator]::FromHtml('#8999AE'), [Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter,SingleLine')
    } finally { $brush.Dispose() }
}

$script:paintOption = [Windows.Forms.DrawItemEventHandler]{
    param($sender, $e)
    if ($e.Index -lt 0) { return }
    $selected = $e.State -band [Windows.Forms.DrawItemState]::Selected
    $bg = if ($selected) { $palette.Selection } else { $palette.Field }
    $fg = if ($sender.Enabled) { $palette.Text } else { $palette.Muted }
    $brush = [Drawing.SolidBrush]::new($bg)
    try {
        $e.Graphics.FillRectangle($brush, $e.Bounds)
        [Windows.Forms.TextRenderer]::DrawText($e.Graphics, $sender.GetItemText($sender.Items[$e.Index]),
            $sender.Font, $e.Bounds, $fg, [Windows.Forms.TextFormatFlags]'VerticalCenter,SingleLine,EndEllipsis,NoPrefix')
        $e.DrawFocusRectangle()
    } finally { $brush.Dispose() }
}

function Set-ControlColors($parent) {
    foreach ($control in $parent.Controls) {
        if ($control -is [Windows.Forms.DataGridView] -or $control -is [Windows.Forms.TabControl]) { continue }
        if ($control -is [Windows.Forms.Button]) {
            $control.FlatStyle = 'Flat'
            $control.BackColor = $palette.Button
            $control.ForeColor = $palette.Text
            $control.FlatAppearance.BorderColor = $palette.Border
            $control.FlatAppearance.MouseOverBackColor = $palette.Selection
            $control.Remove_Paint($script:paintDisabled)
            if ($script:darkMode) { $control.Add_Paint($script:paintDisabled) }
        } elseif ($control -is [Windows.Forms.TextBoxBase] -or $control -is [Windows.Forms.ListControl] -or
                  $control -is [Windows.Forms.NumericUpDown]) {
            if ($control -is [Windows.Forms.ComboBox]) {
                $control.Remove_DrawItem($script:paintOption)
                if ($script:darkMode) { $control.Add_DrawItem($script:paintOption) }
                $control.DrawMode = if ($script:darkMode) { 'OwnerDrawFixed' } else { 'Normal' }
                $control.FlatStyle = if ($script:darkMode) { 'Flat' } else { 'Standard' }
            }
            $control.BackColor = $palette.Field
            $control.ForeColor = $palette.Text
        } elseif ($control -is [Windows.Forms.Panel]) {
            Set-ControlColors $control
        }
    }
}

function Set-DialogTheme($window) {
    $window.BackColor = $palette.Surface
    $window.ForeColor = $palette.Text
    Set-ControlColors $window
}

function Set-UiTheme([bool]$dark) {
    $script:darkMode = $dark
    $script:palette = Get-UiPalette $dark
    $form.SuspendLayout()
    try {
        Set-DialogTheme $form
        foreach ($tab in $settingsTabs.TabPages) {
            $tab.BackColor = $palette.Panel
            $tab.ForeColor = $palette.Text
            Set-ControlColors $tab
        }
        $settingsTabs.DrawMode = if ($dark) { 'OwnerDrawFixed' } else { 'Normal' }
        $themeButton.Text = if ($dark) { '라이트 모드' } else { '다크 모드' }
        $themeButton.ForeColor = $palette.Accent
        $projectLabel.ForeColor = $palette.Muted
        $generateButton.BackColor = [Drawing.ColorTranslator]::FromHtml('#2563EB')
        $generateButton.ForeColor = [Drawing.Color]::White
        $generateButton.FlatAppearance.MouseOverBackColor = [Drawing.ColorTranslator]::FromHtml('#1D4ED8')
        $errorCountLabel.BackColor = $palette.Button
        $errorCountLabel.FlatAppearance.BorderColor = $palette.Border
        $errorCountLabel.FlatAppearance.CheckedBackColor = $palette.Invalid
        $editor.BackgroundColor = $palette.Field
        $editor.GridColor = $palette.Border
        foreach ($style in @($editor.DefaultCellStyle, $editor.ColumnHeadersDefaultCellStyle, $editor.RowHeadersDefaultCellStyle)) {
            $style.BackColor = $palette.Bar
            $style.ForeColor = $palette.Text
            $style.SelectionBackColor = $palette.Selection
            $style.SelectionForeColor = $palette.SelectedText
        }
        $editor.DefaultCellStyle.BackColor = $palette.Field
        $gridIndex.SetIssueColors($palette.Invalid, $palette.Duplicate)
        $emptyFilter.BackColor = $palette.Field
        $emptyFilter.ForeColor = $palette.Text
        Set-ControlColors $emptyFilter
        $resultsList.BackColor = $palette.Field
        $resultsList.ForeColor = $palette.Text
        $resultsPanel.BackColor = $palette.Bar
        $resultsToggle.BackColor = $palette.Bar
        $resultsToggle.ForeColor = $palette.Accent
        $exportMenu.BackColor = $palette.Panel
        $exportMenu.ForeColor = $palette.Text
        Update-ColorSample
        Update-CheckSummary
        $form.Invalidate($true)
    } finally { $form.ResumeLayout($true) }
}
