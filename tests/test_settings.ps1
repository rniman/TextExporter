$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TextExporter.ps1')
function Show-SettingsRecovery($message) { $script:notice = $message }
function Show-ProjectCloseChoice { return 'Cancel' }

$folder = Join-Path ([IO.Path]::GetTempPath()) ('settings-' + [guid]::NewGuid())
$settingsPath = Join-Path $folder 'user_settings.json'
[void][IO.Directory]::CreateDirectory($folder)
try {
    Load-UserSettings
    $fontSize.Value = 35
    Save-UserSettings
    $fontSize.Value = 36
    Save-UserSettings
    if ((Read-StateFile "$settingsPath.bak").font_size -ne 35) { throw 'Missing previous settings' }
    $locked = [IO.File]::Open($settingsPath, 'Open', 'Read', 'Read')
    try {
        $failed = $false
        try { Write-StateFile $settingsPath @{source='unexpected'} -KeepPrevious } catch { $failed = $true }
        if (-not $failed -or (Read-StateFile $settingsPath).font_size -ne 36 -or
            @(Get-ChildItem -LiteralPath $folder).Count -ne 2) { throw 'Failed replacement changed settings or leaked temp file' }
    } finally { $locked.Dispose() }
    foreach ($inputJson in @('{broken', '{"version":4,"format":"DX12TextAtlasProject","entries":[]}')) {
        [IO.File]::WriteAllText($settingsPath, $inputJson)
        $script:notice = ''
        $fontSize.Value = 37
        Load-UserSettings
        if (-not $script:settingsWriteBlocked -or $script:notice -notlike '*recovery-*') { throw "Missing recovery notice $script:notice" }
        if ($inputJson -eq '{broken' -and $fontSize.Value -ne 35) { throw 'Previous backup was not restored' }
        if ($inputJson -ne '{broken' -and ($fontSize.Value -ne 37 -or $script:notice -notlike '*v4*')) { throw 'Future settings downgraded' }
        $fontSize.Value++
        Save-UserSettings
        if (Confirm-ProjectClose) { throw 'Blocked autosave discarded draft on close' }
        if ([IO.File]::ReadAllText($settingsPath) -cne $inputJson) { throw 'Source settings overwritten' }
        $hash = (Get-FileHash -LiteralPath $settingsPath).Hash
        if ((Get-FileHash -LiteralPath "$folder\user_settings.recovery-$hash.json").Hash -ne $hash) { throw 'Backup differs' }
    }
    [IO.File]::Delete("$settingsPath.bak")
    [IO.File]::WriteAllText($settingsPath, '{"source":"old=text","font_size":52,"padding":"bad"}')
    $before = $fontSize.Value
    Load-UserSettings
    if ($fontSize.Value -ne $before -or -not $script:settingsWriteBlocked) { throw 'Partial load leaked into workspace' }
    $locked = [IO.File]::Open($settingsPath, 'Open', 'Read', 'None')
    try { Load-UserSettings } finally { $locked.Dispose() }
    if (-not $script:settingsWriteBlocked -or $script:notice -notlike '*백업 실패*') { throw 'Backup failure ignored' }
    [IO.File]::Delete($settingsPath)
    Load-UserSettings
    Save-UserSettings
    if ((Read-StateFile $settingsPath).version -ne 3) { throw 'Clean start cannot save' }
    # Simulate a second launch while the first editor is still open.
    function Show-AlreadyRunning { $script:duplicateNotices++ }
    function Show-EditorWindow {
        $script:windowsOpened++
        if ($script:windowsOpened -ne 1) { return }
        Load-UserSettings
        $fontSize.Value = 42
        Save-UserSettings
        $current = (Get-FileHash -LiteralPath $settingsPath).Hash
        $backup = (Get-FileHash -LiteralPath "$settingsPath.bak").Hash
        Start-TextExporter
        if ($script:windowsOpened -ne 1 -or $script:duplicateNotices -ne 1) { throw 'Duplicate editor opened' }
        if ((Get-FileHash -LiteralPath $settingsPath).Hash -ne $current -or
            (Get-FileHash -LiteralPath "$settingsPath.bak").Hash -ne $backup) { throw 'Duplicate launch changed settings' }
    }
    $script:windowsOpened = $script:duplicateNotices = 0
    Start-TextExporter
    Start-TextExporter
    if ($script:windowsOpened -ne 2 -or $script:duplicateNotices -ne 1) { throw 'Cannot reopen editor after close' }
    Write-Output 'Settings protection, single instance, rollback, backup and recovery checks passed.'
} finally {
    $form.Dispose()
    if ((Resolve-Path -LiteralPath $folder).Path -eq $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
}
