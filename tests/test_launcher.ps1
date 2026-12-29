$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\launcher.ps1')

# Run the real read-only probe. Never run pip from this test.
$python = (Get-Command python.exe -CommandType Application | Select-Object -First 1).Source
$probe = Invoke-RuntimeCommand $python @((Join-Path $PSScriptRoot '..\check_runtime.py'))
if ($probe.Code -ne 0) { throw "Runtime probe failed: $($probe.Output)" }

function Invoke-RuntimeCommand($executable, $arguments) {
    if ($executable -ne $python) { throw 'Unexpected interpreter' }
    if ($arguments[0] -eq '-m') {
        if ($arguments[1] -ne 'pip' -or $arguments[-1] -notlike '*requirements.txt') { throw 'Incorrect pip command' }
        $script:installs++
    }
    return @{Code=$script:codes.Dequeue(); Output='12.0.0'}
}
function Test-LaunchOutcome([int[]]$responses, [int]$installs, [string]$expectedError) {
    $script:codes = [Collections.Queue]::new($responses)
    $script:installs = 0
    $failure = ''
    try {
        if ((Initialize-TextRuntime) -ne $python) { throw 'No interpreter selected' }
    } catch { $failure = $_.Exception.Message }
    if (($failure -notlike "*$expectedError*") -or (-not $expectedError -and $failure) -or
        $script:installs -ne $installs -or $script:codes.Count) { throw "Unexpected result $responses $failure" }
}
Test-LaunchOutcome @(0) 0 ''
Test-LaunchOutcome @(10) 0 'Python 3.10'
Test-LaunchOutcome @(11,0,0) 1 ''
Test-LaunchOutcome @(11,1) 1 '설치에 실패'
Test-LaunchOutcome @(11,0,12) 1 '12.0.0'
Test-LaunchOutcome @(12) 0 '12.0.0'
Test-LaunchOutcome @(13) 0 'PNG'
Test-LaunchOutcome @(9009) 0 'python --version'
$previousPath = $env:PATH
try {
    $env:PATH = ''
    Test-LaunchOutcome @() 0 '찾지 못했습니다'
} finally { $env:PATH = $previousPath }
Write-Output 'Launcher checks passed.'
