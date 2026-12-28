function Invoke-RuntimeCommand([string]$executable, [string[]]$arguments) {
    # Native stderr can produce non-terminating PowerShell errors even on success.
    $ErrorActionPreference = 'Continue'
    $output = & $executable @arguments 2>&1
    return @{Code = $LASTEXITCODE; Output = ($output | Out-String).Trim()}
}

function Initialize-TextRuntime {
    $python = (Get-Command python.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-not $python) { throw 'Python을 찾지 못했습니다. Python 3.10 이상을 설치하고 PATH에 추가하세요.' }
    $probe = Join-Path $PSScriptRoot 'check_runtime.py'
    $result = Invoke-RuntimeCommand $python @($probe)
    if ($result.Code -eq 11) {
        $install = Invoke-RuntimeCommand $python @('-m','pip','install','--disable-pip-version-check','--no-input','-r',(Join-Path $PSScriptRoot 'requirements.txt'))
        if ($install.Code -ne 0) {
            throw "Pillow 자동 설치에 실패했습니다 (종료 코드 $($install.Code)). 인터넷 연결, 쓰기 권한과 pip 설치를 확인한 뒤 프로그램 폴더에서 python -m pip install -r requirements.txt 를 실행하세요."
        }
        $result = Invoke-RuntimeCommand $python @($probe)
    }
    switch ($result.Code) {
        0 { return $python }
        10 { throw "Python 3.10 이상이 필요합니다. PATH에서 사용할 Python을 확인하세요.`r`n$python" }
        12 { throw "Pillow $($result.Output) 버전은 지원하지 않습니다. 별도 가상환경에서 python -m pip install -r requirements.txt 로 Pillow 10 또는 11을 설치하세요." }
        { $_ -in 1, 11, 13 } {
            throw "Pillow 또는 글꼴·PNG 모듈을 불러오지 못했습니다. 프로그램 폴더에서 python -m pip install --force-reinstall -r requirements.txt 를 실행하세요.`r`n$($result.Output)"
        }
        default { throw "Python 실행 환경을 검사하지 못했습니다 (종료 코드 $($result.Code)). python --version 과 프로그램 파일을 확인하세요.`r`n$python" }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    $ErrorActionPreference = 'Stop'
    try {
        $python = Initialize-TextRuntime
        & (Join-Path $PSScriptRoot 'TextExporter.ps1') -PythonPath $python
    } catch {
        $message = $_.Exception.Message
        $details = "$([DateTime]::Now.ToString('s'))`r`n$message`r`n$($_.ScriptStackTrace)"
        try {
            $log = Join-Path ([IO.Path]::GetTempPath()) ('TextExporter-' + [guid]::NewGuid() + '.log')
            [IO.File]::WriteAllText($log, $details, [Text.Encoding]::UTF8)
            $message += "`r`n`r`n오류 기록`r`n$log"
        } catch { $message += "`r`n오류 기록을 저장하지 못했습니다." }
        Add-Type -AssemblyName System.Windows.Forms
        [void][Windows.Forms.MessageBox]::Show($message, 'Text Atlas Exporter 실행 실패', 'OK', 'Error')
        exit 1
    }
}
