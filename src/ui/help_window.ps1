function Get-HelpTopics {
    $topicPath = Join-Path $PSScriptRoot "help_topics.json"
    $topicData = Get-Content -LiteralPath $topicPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $topics = [ordered]@{}
    foreach ($property in $topicData.PSObject.Properties) {
        $topics[$property.Name] = [string]$property.Value
    }
    if ($topics.Count -eq 0) {
        throw "도움말 항목이 없습니다."
    }
    return $topics
}

function Show-HelpWindow {
    try {
        $topics = Get-HelpTopics
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "도움말 데이터를 읽지 못했습니다.`r`n$($_.Exception.Message)",
            "도움말 열기 실패", "OK", "Error"
        ) | Out-Null
        return
    }

    $helpForm = New-Object System.Windows.Forms.Form
    $helpForm.Text = "$script:appTitle 도움말"
    $helpForm.StartPosition = "CenterParent"
    # Anchor controls at their design size before restoring a saved window size.
    $helpForm.ClientSize = [Drawing.Size]::new(888, 588)
    $helpForm.MinimumSize = New-Object System.Drawing.Size(700, 450)
    $helpForm.Font = New-Object System.Drawing.Font("Malgun Gothic", 9)

    $topicList = New-Object System.Windows.Forms.ListBox
    $topicList.Location = New-Object System.Drawing.Point(12, 12)
    $topicList.Size = New-Object System.Drawing.Size(190, 518)
    $topicList.Anchor = "Top,Bottom,Left"
    $topicList.IntegralHeight = $false
    foreach ($topic in $topics.Keys) { [void]$topicList.Items.Add($topic) }
    $helpForm.Controls.Add($topicList)

    $topicTitle = New-Object System.Windows.Forms.Label
    $topicTitle.Location = New-Object System.Drawing.Point(214, 12)
    $topicTitle.Size = New-Object System.Drawing.Size(662, 25)
    $topicTitle.Anchor = "Top,Left,Right"
    $topicTitle.Font = New-Object System.Drawing.Font("Malgun Gothic", 11, [System.Drawing.FontStyle]::Bold)
    $helpForm.Controls.Add($topicTitle)

    $content = New-Object System.Windows.Forms.RichTextBox
    $content.Location = New-Object System.Drawing.Point(214, 42)
    $content.Size = New-Object System.Drawing.Size(662, 488)
    $content.Anchor = "Top,Bottom,Left,Right"
    $content.ReadOnly = $true
    $content.BackColor = [System.Drawing.Color]::White
    $content.BorderStyle = "FixedSingle"
    $content.DetectUrls = $false
    $content.WordWrap = $true
    $content.ScrollBars = "Vertical"
    $helpForm.Controls.Add($content)

    $guideButton = New-Object System.Windows.Forms.Button
    $guideButton.Text = "사용 설명서"
    $guideButton.SetBounds(12, 542, 120, 34)
    $guideButton.Anchor = "Bottom,Left"
    $helpForm.Controls.Add($guideButton)

    $readmeButton = New-Object System.Windows.Forms.Button
    $readmeButton.Text = "README 열기"
    $readmeButton.SetBounds(140, 542, 130, 34)
    $readmeButton.Anchor = "Bottom,Left"
    $helpForm.Controls.Add($readmeButton)

    $changesButton = New-Object System.Windows.Forms.Button
    $changesButton.Text = "변경 이력"
    $changesButton.SetBounds(278, 542, 110, 34)
    $changesButton.Anchor = "Bottom,Left"
    $helpForm.Controls.Add($changesButton)

    $troubleshootingButton = New-Object System.Windows.Forms.Button
    $troubleshootingButton.Text = "문제 해결"
    $troubleshootingButton.SetBounds(396, 542, 110, 34)
    $troubleshootingButton.Anchor = "Bottom,Left"
    $helpForm.Controls.Add($troubleshootingButton)

    $closeHelpButton = New-Object System.Windows.Forms.Button
    $closeHelpButton.Text = "닫기"
    $closeHelpButton.Location = New-Object System.Drawing.Point(746, 542)
    $closeHelpButton.Size = New-Object System.Drawing.Size(130, 34)
    $closeHelpButton.Anchor = "Bottom,Right"
    $helpForm.Controls.Add($closeHelpButton)
    $helpForm.CancelButton = $closeHelpButton
    $helpForm.Size = [Drawing.Size]::new($script:helpWindowWidth, $script:helpWindowHeight)

    $topicList.Add_SelectedIndexChanged({
        if ($topicList.SelectedIndex -lt 0) { return }
        $selectedTopic = [string]$topicList.SelectedItem
        $script:helpTopic = $selectedTopic
        $topicTitle.Text = $selectedTopic
        $content.Text = [string]$topics[$selectedTopic]
        $content.SelectionStart = 0
        $content.ScrollToCaret()
    })
    $guideButton.Add_Click({ Open-ExternalPath (Join-Path $scriptDir "docs/user-guide.md") $false })
    $readmeButton.Add_Click({ Open-ExternalPath (Join-Path $scriptDir "README.md") $false })
    $changesButton.Add_Click({ Open-ExternalPath (Join-Path $scriptDir "CHANGELOG.md") $false })
    $troubleshootingButton.Add_Click({ Open-ExternalPath (Join-Path $scriptDir "docs/troubleshooting.md") $false })
    $closeHelpButton.Add_Click({ $helpForm.Close() })
    $helpForm.Add_FormClosing({
        $script:helpWindowWidth = $helpForm.Width
        $script:helpWindowHeight = $helpForm.Height
        if ($topicList.SelectedIndex -ge 0) { $script:helpTopic = [string]$topicList.SelectedItem }
    })

    $selectedIndex = $topicList.Items.IndexOf($script:helpTopic)
    $topicList.SelectedIndex = if ($selectedIndex -ge 0) { $selectedIndex } else { 0 }
    Set-DialogTheme $helpForm
    [void]$helpForm.ShowDialog($form)
    $helpForm.Dispose()
}
