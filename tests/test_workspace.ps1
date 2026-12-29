# Exercise preferences without opening dialogs or reading personal settings.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TextExporter.ps1')
$settingsPath = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
function Assert-Workspace([bool]$ok, [string]$message) {
    if (-not $ok) { throw $message }
}
function Confirm-PresetChange { return $script:confirmed }
function Get-PresetName { return '대화창' }

try {
    $topics = Get-HelpTopics
    Assert-Workspace (-not [string]::IsNullOrWhiteSpace($topics[$script:helpTopic])) 'Missing default help topic'
    $form.TopLevel = $false
    $form.Visible = $true
    $form.Size = $form.MinimumSize
    [Windows.Forms.Application]::DoEvents()
    $rightEdge = $settingsTabs.GetTabRect(2).Right
    Assert-Workspace ($workspaceBar.Left -ge $rightEdge -and $themeButton.Right -le $workspaceBar.Width -and
        $settingsHost.GetChildAtPoint([Drawing.Point]::new($workspaceBar.Left + 5, 10)) -eq $workspaceBar) 'Workspace buttons overlap tabs'
    $script:renderState = 'passed'
    $initial = Get-CurrentState | ConvertTo-Json -Depth 5
    $themeButton.PerformClick()
    Assert-Workspace ($script:darkMode -and $script:renderState -eq 'passed' -and -not $script:projectDirty) 'Theme invalidated document'
    Assert-Workspace ((Get-CurrentState | ConvertTo-Json -Depth 5) -ceq $initial) 'Project includes workspace preferences'
    Assert-Workspace ($editor.DefaultCellStyle.BackColor.GetBrightness() -lt 0.3 -and
        $editor.DefaultCellStyle.ForeColor.GetBrightness() -gt 0.7) 'Dark grid contrast'
    $fontSize.Value = 48
    $colorBox.Text = '#80C0F0AE'
    $spriteSizeMode.SelectedIndex = 1
    $spriteWidth.Value = 624
    $atlasWidth.SelectedItem = '512'
    $alphaMode.SelectedIndex = 1
    $renderScale.SelectedItem = '2x'
    $generateMipmaps.Checked = $true
    $before = Get-PresetOptions | ConvertTo-Json
    $savePreset.PerformClick()
    $state = Read-StateFile $settingsPath
    Assert-Workspace ($state.dark_mode -and $state.presets.Count -eq 1 -and $state.presets[0].name -eq '대화창') 'Preset not persisted'
    Assert-Workspace ($null -eq $state.presets[0].options.output_dir -and $null -eq $state.presets[0].options.entries -and
        $null -eq (Get-CurrentState).presets) 'Workspace and project data mixed'
    Set-UiTheme $false
    Load-UserSettings
    Assert-Workspace ($script:darkMode -and $presetBox.Items.Count -eq 3) 'Preferences not restored'
    $presetBox.SelectedIndex = 1
    $applyPreset.PerformClick()
    Assert-Workspace (-not $deletePreset.Enabled -and $fontSize.Value -eq 36 -and $script:projectDirty) 'Built-in preset did not reset options'
    $outputBox.Text = 'other-output'
    $editor.Rows[1].Cells[0].Value = '#invalid'
    $editor.Rows[2].Cells[0].Value = 'menu_start'
    $rows = Get-EditorSource
    $presetBox.SelectedIndex = 2
    $script:confirmed = $false
    $savePreset.PerformClick()
    $deletePreset.PerformClick()
    $applyPreset.PerformClick()
    Assert-Workspace ((Get-PresetOptions | ConvertTo-Json) -ceq $before) 'Restored options differ'
    Assert-Workspace ($outputBox.Text -eq 'other-output' -and (Get-EditorSource) -ceq $rows) 'Preset modified output directory or entries'
    Assert-Workspace ($editor.Rows[1].Cells[0].Style.BackColor -eq $palette.Invalid -and
        $editor.Rows[2].Cells[0].Style.BackColor -eq $palette.Duplicate) 'Dark validation colors missing'
    $themeButton.PerformClick()
    Assert-Workspace (-not $script:darkMode -and $editor.Rows[1].Cells[0].Style.BackColor -eq $palette.Invalid -and
        $editor.Rows[2].Cells[0].Style.BackColor -eq $palette.Duplicate) 'Validation colors did not follow theme'
    $script:confirmed = $true
    $fontSize.Value = 60
    $savePreset.PerformClick()
    Assert-Workspace ($script:presets.Count -eq 1 -and $script:presets['대화창'].options.font_size -eq 60) 'Preset overwrite failed'
    $deletePreset.PerformClick()
    Assert-Workspace (-not $script:presets.Count -and -not (Read-StateFile $settingsPath).presets.Count) 'Preset deletion failed'
    Write-Output 'Workspace layout, preset persistence, overwrite, deletion and theme checks passed.'
} finally {
    $form.Dispose()
    [IO.File]::Delete($settingsPath)
    [IO.File]::Delete("$settingsPath.bak")
}
