# Presets contain rendering options only. Documents, paths and view preferences
# are never read from a preset.
function Get-PresetOptions {
    $options = Get-ProjectOptions
    $options.Remove('output_dir')
    return $options
}

$script:defaultOptions = Get-PresetOptions
$script:presets = [ordered]@{}
$script:defaultPresetName = '기본 설정'

function Update-PresetList([string]$name = '') {
    $presetBox.BeginUpdate()
    try {
        $presetBox.Items.Clear()
        [void]$presetBox.Items.Add('프리셋 선택')
        [void]$presetBox.Items.Add($script:defaultPresetName)
        foreach ($preset in $script:presets.psbase.Values) { [void]$presetBox.Items.Add($preset.name) }
        $presetBox.SelectedIndex = [Math]::Max(0, $presetBox.Items.IndexOf($name))
    } finally { $presetBox.EndUpdate() }
}

function Restore-Workspace($state) {
    $script:presets.Clear()
    foreach ($preset in $state.presets) {
        $name = ([string]$preset.name).Trim()
        if (-not $name -or $name -in @($script:defaultPresetName,'프리셋 선택') -or -not $preset.options) { continue }
        $script:presets[$name] = @{ name = $name; options = $preset.options }
    }
    Update-PresetList
    Set-UiTheme ([bool]$state.dark_mode)
}

function Get-PresetName {
    $dialog = New-Object Windows.Forms.Form
    try {
        $dialog.Font = $form.Font
        $dialog.Text = '프리셋 저장'
        $dialog.ClientSize = [Drawing.Size]::new(400, 148)
        $dialog.FormBorderStyle = 'FixedDialog'
        $dialog.StartPosition = 'CenterParent'
        $dialog.MinimizeBox = $dialog.MaximizeBox = $false
        [void](New-PreviewControl $dialog Label '프리셋 이름' 16 8 360 28)
        $box = New-PreviewControl $dialog TextBox '' 16 40 368 26
        $box.MaxLength = 48
        if ($presetBox.SelectedIndex -gt 1) { $box.Text = $presetBox.Text; $box.SelectAll() }
        $ok = New-PreviewControl $dialog Button '저장' 208 96 84 34
        $cancel = New-PreviewControl $dialog Button '취소' 300 96 84 34
        $ok.DialogResult = 'OK'
        $cancel.DialogResult = 'Cancel'
        $dialog.AcceptButton = $ok
        $dialog.CancelButton = $cancel
        $ok.Enabled = [bool]$box.Text.Trim()
        $box.Add_TextChanged({ $ok.Enabled = [bool]$box.Text.Trim() })
        Set-DialogTheme $dialog
        if ($dialog.ShowDialog($form) -eq 'OK') { return $box.Text.Trim() }
    } finally { $dialog.Dispose() }
}

function Confirm-PresetChange([string]$message) {
    return [Windows.Forms.MessageBox]::Show($form, $message, '설정 프리셋', 'YesNo', 'Question', 'Button2') -eq 'Yes'
}

function Save-EditorPreset([string]$name) {
    $name = $name.Trim()
    if (-not $name) { return }
    if ($name -in @($script:defaultPresetName,'프리셋 선택')) {
        $status.Text = '기본 항목과 다른 이름을 입력하세요.'
        return
    }
    if ($script:presets.Contains($name) -and -not (Confirm-PresetChange "'$name' 프리셋을 덮어쓸까요?")) { return }
    $script:presets[$name] = @{ name = $name; options = Get-PresetOptions }
    Update-PresetList $name
    $status.Text = "프리셋 저장 완료 · $name"
    Save-UserSettings
}

function Use-EditorPreset {
    if ($presetBox.SelectedIndex -le 0) { return }
    $name = $presetBox.Text
    $options = if ($presetBox.SelectedIndex -eq 1) { $script:defaultOptions } else { $script:presets[$name].options }
    $previous = Get-PresetOptions
    try {
        $missing = Set-RenderOptions $options
        $status.Text = if ($missing) { "프리셋 적용 · '$missing' 폰트가 없어 현재 글꼴을 유지했습니다." }
                       else { "프리셋 적용 완료 · $name" }
    } catch {
        [void](Set-RenderOptions $previous)
        $status.Text = '프리셋 설정을 확인하세요. 이전 설정을 복원했습니다.'
    }
}

$presetBox.Add_SelectedIndexChanged({
    $applyPreset.Enabled = $presetBox.SelectedIndex -gt 0
    $deletePreset.Enabled = $presetBox.SelectedIndex -gt 1
})
$savePreset.Add_Click({ Save-EditorPreset (Get-PresetName) })
$deletePreset.Add_Click({
    $name = $presetBox.Text
    if ($presetBox.SelectedIndex -le 1 -or -not (Confirm-PresetChange "'$name' 프리셋을 삭제할까요?")) { return }
    $script:presets.Remove($name)
    Update-PresetList
    $status.Text = "프리셋 삭제 완료 · $name"
    Save-UserSettings
})
$applyPreset.Add_Click({ Use-EditorPreset })
$themeButton.Add_Click({
    Set-UiTheme (-not $script:darkMode)
    Save-UserSettings
})
Update-PresetList
