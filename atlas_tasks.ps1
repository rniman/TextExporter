# Read both streams asynchronously. Only the WinForms timer touches the UI.
$script:atlasJob = $null
$atlasTimer = New-Object System.Windows.Forms.Timer
$atlasTimer.Interval = 100
$form.Add_Disposed({ $atlasTimer.Dispose() })

function Set-AtlasBusy([bool]$busy) {
    foreach ($control in @($header, $settingsHost, $editorPanel, $outputBox, $folderActions, $actionRow)) {
        $control.Enabled = -not $busy
    }
    $progressBar.Visible = $busy
    $progressBar.MarqueeAnimationSpeed = if ($busy) { 30 } else { 0 }
}

function Start-AtlasProcess($job, [string]$stage) {
    $job.Stage = $stage
    $job.Message = switch ($stage) {
        'preview' { '문장 검사 및 미리보기 준비 중' }
        'validate' { '1/2  전체 문장 검사 중' }
        'generate' { '2/2  PNG 및 JSON 생성 중' }
    }
    $status.Text = $job.Message
    if ($stage -eq 'generate') { $job.Config.Remove('action') }
    else { $job.Config.action = $stage }
    $job.Config | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $job.ConfigPath -Encoding UTF8 -ErrorAction Stop

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = 'python'
    $info.Arguments = '"{0}" --config "{1}"' -f (Join-Path $scriptDir 'atlas_cli.py'), $job.ConfigPath
    $info.CreateNoWindow = $true
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.EnvironmentVariables['PYTHONIOENCODING'] = 'utf-8'
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $job.Process = [Diagnostics.Process]::Start($info)
    $job.Output = $job.Process.StandardOutput.ReadToEndAsync()
    $job.Errors = $job.Process.StandardError.ReadToEndAsync()
    $atlasTimer.Start()
}

function Complete-AtlasJob {
    $atlasTimer.Stop()
    $job = $script:atlasJob
    if (-not $job) { return }
    if ($job.Process) { $job.Process.Dispose() }
    if ($job.ConfigPath) { Remove-Item -LiteralPath $job.ConfigPath -Force -ErrorAction SilentlyContinue }
    if ($job.PreviewDir -and (Test-Path -LiteralPath $job.PreviewDir)) {
        Remove-Item -LiteralPath $job.PreviewDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    $script:atlasJob = $null
    Set-AtlasBusy $false
    # Refresh row visibility once, without replacing the inspection or completion message.
    if ($errorCountLabel.Checked) { Update-EditorFilter -KeepStatus }
}

function Show-AtlasError([string]$message, [string]$title) {
    [Windows.Forms.MessageBox]::Show($form, $message, $title, 'OK', 'Error') | Out-Null
}

function Show-AtlasFailure([string]$message) {
    if ($script:renderState -eq 'running') {
        $script:renderState = 'failed'
        Update-CheckSummary
    }
    Complete-AtlasJob
    $status.Text = "작업 실패: $message"
    Show-AtlasError $message '작업 실패'
}

function Confirm-AtlasWarnings([string]$warnings) {
    $choice = [Windows.Forms.MessageBox]::Show(
        $form, "$warnings`r`n`r`n경고가 있지만 계속 생성할까요?", '생성 전 검사 경고', 'YesNo', 'Warning'
    )
    return $choice -eq 'Yes'
}

function Start-AtlasJob([switch]$Preview) {
    if ($script:atlasJob -or -not (Test-EditorInput)) { return }
    try {
        if ($filterTimer.Enabled) { Update-EditorFilter }
        $base = Join-Path ([IO.Path]::GetTempPath()) ('text-exporter-' + [guid]::NewGuid().ToString())
        $directory = if ($Preview) { "$base-preview" } else { $outputBox.Text }
        $script:atlasJob = @{
            ConfigPath = "$base.json"
            PreviewDir = if ($Preview) { $directory } else { $null }
            Config = Get-ExportConfig $directory
            Watch = [Diagnostics.Stopwatch]::StartNew()
        }
        Set-AtlasBusy $true
        $script:renderState = 'running'
        $script:renderIssues = @()
        Update-CheckSummary
        if ($Preview) { Start-AtlasProcess $script:atlasJob 'preview' }
        else { Start-AtlasProcess $script:atlasJob 'validate' }
    } catch { Show-AtlasFailure $_.Exception.Message }
}

function Update-AtlasJob {
    $job = $script:atlasJob
    if (-not $job) { return }
    try {
        if (-not $job.Process.HasExited -or -not $job.Output.IsCompleted -or -not $job.Errors.IsCompleted) {
            $seconds = [int][Math]::Floor($job.Watch.Elapsed.TotalSeconds)
            $status.Text = "$($job.Message)  ·  $($seconds)초"
            return
        }
        # Stop before any modal dialog starts its own message loop.
        $atlasTimer.Stop()
        $output = $job.Output.GetAwaiter().GetResult()
        $errors = $job.Errors.GetAwaiter().GetResult()
        if ($job.Process.ExitCode -ne 0) { throw "$errors$output" }
        $job.Process.Dispose()
        $job.Process = $null
        $result = $output | ConvertFrom-Json -ErrorAction Stop
        if (-not $result) { throw '생성 도구의 응답이 비어 있습니다.' }
        if ($job.Stage -ne 'generate') {
            $script:renderIssues = @($result.diagnostics)
            $script:renderState = if ($script:renderIssues.Count) { 'checked' } else { 'passed' }
            $script:resultsExpanded = $script:renderIssues.Count -gt 0
            Update-CheckSummary
            if ($result.errors.Count) {
                Complete-AtlasJob
                $status.Text = '검사 결과를 클릭하면 해당 문장 또는 설정으로 이동합니다.'
                return
            }
        }
        if ($job.Stage -eq 'validate') {
            $warnings = Format-Diagnostics $result.warnings
            if ($warnings) {
                $status.Text = '검사 완료: 경고를 확인하세요.'
                if (-not (Confirm-AtlasWarnings $warnings)) {
                    Complete-AtlasJob
                    $status.Text = '생성을 취소했습니다.'
                    return
                }
            }
            $job.PageCount = [int]$result.page_count
            Start-AtlasProcess $job 'generate'
            return
        }
        Set-AtlasBusy $false
        if ($job.Stage -eq 'preview') {
            $status.Text = "검사 완료: 문장 $($result.entry_count)개, 아틀라스 $($result.page_count)페이지"
            Save-UserSettings
            $previewChoice = Show-AtlasPreview $result
            Save-UserSettings
            Complete-AtlasJob
            if ($previewChoice.EditId) { Show-EditorSprite $previewChoice.EditId }
            elseif ($previewChoice -eq [Windows.Forms.DialogResult]::OK) { Start-AtlasJob }
            return
        } else {
            $status.Text = "완료: 아틀라스 $($job.PageCount)페이지, atlas.json"
            Save-UserSettings
            Show-ExportResult $result $job.Config.output_dir $job.PageCount
        }
        Complete-AtlasJob
    } catch { Show-AtlasFailure $_.Exception.Message }
}

$atlasTimer.Add_Tick({ Update-AtlasJob })
$previewButton.Add_Click({ Start-AtlasJob -Preview })
$generateButton.Add_Click({ Start-AtlasJob })
$form.Add_FormClosing({
    param($sender, $e)
    if ($script:atlasJob) {
        $e.Cancel = $true
        $script:atlasJob.Message = '작업이 끝나면 창을 닫을 수 있습니다'
    }
})
