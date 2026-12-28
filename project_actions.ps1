# A restored session is a draft. Only an explicit open/save attaches a destination.
$script:projectPath = ''
$script:projectDirty = $false
$script:savedOptions = $null
$script:projectName = '새 프로젝트'
$projectLabel.UseMnemonic = $false

function Update-ProjectIndicator {
    if ($null -eq $script:savedOptions) { return }
    $script:projectDirty = $gridIndex.Modified -or
        -not [string]::Equals($script:savedOptions, (Get-ProjectOptions | ConvertTo-Json -Compress), [StringComparison]::Ordinal)
    $marker = if ($script:projectDirty) { '*' + [char]0x00A0 } else { '' }
    $projectLabel.Text = $marker + $script:projectName
    $form.Text = "$($projectLabel.Text) - DX12 Text Atlas Exporter"
    $hint = if ($script:projectPath) { $script:projectPath } else { '첫 저장 시 프로젝트 파일을 선택합니다.' }
    if ($script:projectDirty) { $hint = "저장하지 않은 변경 사항이 있습니다.`r`n$hint" }
    $toolTip.SetToolTip($projectLabel, $hint)
}

function Set-ProjectBaseline([string]$path, [string]$draftName = '새 프로젝트') {
    $script:projectPath = $path
    $script:projectName = if ($path) { [IO.Path]::GetFileName($path) } else { $draftName }
    $gridIndex.MarkSaved()
    $script:savedOptions = Get-ProjectOptions | ConvertTo-Json -Compress
    Update-ProjectIndicator
}
$outputBox.Add_TextChanged({ Update-ProjectIndicator })

function Select-ProjectDestination {
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    try {
        $dialog.Title = '프로젝트를 다른 이름으로 저장'
        $dialog.Filter = 'Text Atlas 프로젝트 (*.textatlas.json)|*.textatlas.json'
        $dialog.DefaultExt = 'textatlas.json'
        $dialog.AddExtension = $true
        $dialog.OverwritePrompt = $true
        $dialog.InitialDirectory = if ($script:projectPath) { [IO.Path]::GetDirectoryName($script:projectPath) } else { $scriptDir }
        $dialog.FileName = if ($script:projectPath) { $script:projectName } else { 'project.textatlas.json' }
        if ($dialog.ShowDialog($form) -eq 'OK') { return $dialog.FileName }
    } finally { $dialog.Dispose() }
}

function Write-ProjectFile([string]$path) {
    if ([IO.Path]::GetFullPath($path) -eq [IO.Path]::GetFullPath($settingsPath)) {
        throw '개인 설정과 다른 프로젝트 파일을 선택하세요.'
    }
    # Finish serialization in the same directory before replacing an existing project.
    $temp = Join-Path ([IO.Path]::GetDirectoryName($path)) ([IO.Path]::GetRandomFileName())
    try {
        Write-StateFile $temp
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp, $path, [NullString]::Value) }
        else { [IO.File]::Move($temp, $path) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Show-ProjectSaveError([string]$message) {
    [void][Windows.Forms.MessageBox]::Show($form, $message, '프로젝트 저장 실패', 'OK', 'Error')
}

function Save-EditorProject([switch]$SaveAs) {
    if (-not $editor.EndEdit()) { return $false }
    try {
        $path = $script:projectPath
        if ($SaveAs -or -not $path) { $path = Select-ProjectDestination }
        if (-not $path) { return $false }
        Write-ProjectFile $path
        Set-ProjectBaseline $path
        $status.Text = '프로젝트 저장 완료 · ' + $script:projectName
        return $true
    } catch {
        Show-ProjectSaveError $_.Exception.Message
        return $false
    }
}

$saveProjectButton.Add_Click({ [void](Save-EditorProject) })
$saveAsButton.Add_Click({ [void](Save-EditorProject -SaveAs) })

function Show-ProjectCloseChoice {
    return [Windows.Forms.MessageBox]::Show(
        $form, "'$script:projectName'에 변경 사항을 저장할까요?`r`n아니요를 선택하면 개인 설정에만 작업이 남습니다.",
        '프로젝트 닫기', 'YesNoCancel', 'Question'
    )
}

function Confirm-ProjectClose {
    if (-not $editor.EndEdit()) { return $false }
    if (-not $script:projectPath -or -not $script:projectDirty) { return $true }
    $choice = Show-ProjectCloseChoice
    if ($choice -eq 'Yes') { return Save-EditorProject }
    return $choice -eq 'No'
}
