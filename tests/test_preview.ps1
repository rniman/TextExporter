# Run with Windows PowerShell 5.1 in STA mode. Only temporary test output is used.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TextExporter.ps1')

function Assert-Preview([bool]$condition, [string]$message) {
    if (-not $condition) { throw $message }
}
function Set-PreviewClipboard([string]$text) { $script:copied = $text }

function Send-PreviewMouse($method, $point, $button = 'None', $delta = 0) {
    $eventArgs = [Windows.Forms.MouseEventArgs]::new($button, 1, $point.X, $point.Y, $delta)
    $handler = $view.Canvas.GetType().GetMethod($method, [Reflection.BindingFlags]'NonPublic,Instance')
    $handler.Invoke($view.Canvas, @($eventArgs))
}

function Get-CanvasSample([int]$x, [int]$y) {
    $canvas = $view.Canvas
    $bitmap = [Drawing.Bitmap]::new($canvas.Width, $canvas.Height)
    try {
        $bitmapBounds = [Drawing.Rectangle]::new(0, 0, $bitmap.Width, $bitmap.Height)
        $canvas.DrawToBitmap($bitmap, $bitmapBounds)
        return $bitmap.GetPixel(($canvas.ImageBounds.X + $x), ($canvas.ImageBounds.Y + $y))
    } finally { $bitmap.Dispose() }
}

$tempDir = Join-Path ([IO.Path]::GetTempPath()) ('preview test ' + [guid]::NewGuid().ToString())
$configPath = "$tempDir.json"
$view = $null
try {
    $config = Get-ExportConfig $tempDir
    $config.action = 'preview'
    $config.entries = @(1..5 | ForEach-Object { @{ id = "key$_"; text = "Page $_" } })
    $config.options.font_size = 16
    $config.options.atlas_width = 256
    $config.options.max_atlas_height = 256
    $config.options.sprite_size_mode = 'fixed'
    $config.options.sprite_width = 120
    $config.options.sprite_height = 60
    $config.options.render_scale = 1.5
    $config.options.padding = 5
    $config.options.layout_mode = 'centered_rows'
    $config.options.alpha_mode = 'premultiplied'
    $config.options.text_color = '#33AACC80'
    $config.options.trim_width = $true
    $config.options.power_of_two_height = $false
    $config | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $configPath -Encoding UTF8
    $result = python (Join-Path $PSScriptRoot '..\atlas_cli.py') --config $configPath | ConvertFrom-Json
    Assert-Preview ($LASTEXITCODE -eq 0 -and $result.page_count -eq 3) 'Unexpected test atlas'
    $hash = (Get-FileHash -LiteralPath $result.atlas).Hash
    $result.warnings = @('테스트 경고')
    $view = New-AtlasPreview $result
    $view.Window.TopLevel = $false
    $view.Window.Visible = $true
    $view.Window.Size = $view.Window.MinimumSize
    [Windows.Forms.Application]::DoEvents()
    $canvas = $view.Canvas
    Assert-Preview ($view.Pages.Text -like '페이지 1/3*atlas_0.png' -and $view.Padding -eq 8) 'Page label or rendered padding wrong'
    Assert-Preview ($canvas.ClientRectangle.Contains($canvas.ImageBounds) -and $canvas.Height -gt 100) 'Fit does not fit'
    $view.Actual.PerformClick()
    Assert-Preview ($canvas.ImageBounds.Width -eq 196 -and $canvas.ImageBounds.Height -eq 212) '100% size wrong'
    $canvas.AutoScrollPosition = [Drawing.Point]::Empty
    $view.Background.SelectedIndex = 2
    Assert-Preview ((Get-CanvasSample 4 4).R -eq 0) 'Unexpected matte'
    $view.PaddingToggle.Checked = $true
    $view.UV.Checked = $true
    Assert-Preview ((Get-CanvasSample 4 4).R -gt 100 -and (Get-CanvasSample 12 12).R -eq 0) 'Padding drawn inside UV'
    Assert-Preview ((Get-CanvasSample 8 10).B -gt 200) 'Missing UV edge'
    $point = [Drawing.Point]::new(($canvas.ImageBounds.X + 30), ($canvas.ImageBounds.Y + 30))
    Send-PreviewMouse OnMouseMove $point
    Assert-Preview ($view.Title.Text -like '*key1*' -and $view.Info.Text -like '*180 × 90*0.040816*') 'Hover coordinates wrong'
    Send-PreviewMouse OnMouseDown $point Left
    Send-PreviewMouse OnMouseUp $point Left
    Send-PreviewMouse OnMouseWheel $point None 120
    Assert-Preview ($canvas.Pinned -and $view.Zoom.Text -eq '150%' -and $canvas.HitTest($point).Id -eq 'key1') 'Wheel zoom or pin failed'
    $view.Zoom.SelectedItem = '800%'
    $before = $canvas.AutoScrollPosition
    Send-PreviewMouse OnMouseDown $point Left
    Send-PreviewMouse OnMouseMove ([Drawing.Point]::new(($point.X - 40), $point.Y)) Left
    Send-PreviewMouse OnMouseUp ([Drawing.Point]::new(($point.X - 40), $point.Y)) Left
    Assert-Preview ($canvas.AutoScrollPosition.X -lt $before.X -and $canvas.Pinned) 'Dragging lost selection or failed to pan'
    $view.Fit.PerformClick()
    $view.Pages.SelectedIndex = 2
    Assert-Preview ($view.Summary.Text -like '*196 × 106*' -and -not $canvas.Pinned) 'Page did not reset'
    Assert-Preview ($canvas.ClientRectangle.Contains($canvas.ImageBounds)) 'Fit left scroll offsets'
    $view.Actual.PerformClick()
    $point = [Drawing.Point]::new(($canvas.ImageBounds.X + 15), ($canvas.ImageBounds.Y + 15))
    Assert-Preview ($canvas.HitTest($point).Id -eq 'key5') 'Wrong sprite on last page'
    Set-PreviewBackground $view '#214263'
    Assert-Preview ((Get-CurrentState).preview_background -eq '#214263') 'Custom background not saved'
    $view.Generate.PerformClick()
    Assert-Preview ($view.Window.DialogResult -eq 'OK') 'Generate did not signal the parent'
    $view.Window.Dispose()

    $form.TopLevel = $false
    $form.Visible = $true
    Set-EditorEntries $config.entries
    $editor.Rows.Insert(1, [object[]]@('', ''))
    $editor.CurrentCell = $editor.Rows[5].Cells[1]
    Set-UiTheme $true
    $view = New-AtlasPreview $result
    $view.Window.TopLevel = $false
    $view.Window.Visible = $true
    $view.Window.Size = $view.Window.MinimumSize
    [Windows.Forms.Application]::DoEvents()
    $canvas = $view.Canvas
    Assert-Preview ($canvas.Pinned -and $canvas.SelectedSprite.Id -eq 'key5' -and $view.Pages.SelectedIndex -eq 2) 'Active editor row did not open on its page'
    Assert-Preview ($view.Search.Width -ge 150 -and $canvas.Height -gt 100 -and $view.Window.BackColor -eq $palette.Surface) 'Dark preview layout failed'
    $view.Search.Text = 'pAgE'
    Assert-Preview ($view.Hits.Count -eq 5 -and $view.Pages.SelectedIndex -eq 0) 'Text did not match across pages'
    $view.Previous.PerformClick()
    Assert-Preview ($view.Pages.SelectedIndex -eq 2 -and $view.Match.Text -eq '5 / 5') 'Previous did not wrap'
    $view.Next.PerformClick()
    Assert-Preview ($canvas.SelectedSprite.Id -eq 'key1') 'Next did not wrap'
    $view.Search.Text = 'missing'
    Assert-Preview (-not $canvas.SelectedSprite -and -not $view.Edit.Enabled -and -not $view.Next.Enabled) 'Stale match after unsuccessful search'
    $view.Search.Text = 'KEY4'
    $view.CopyId.PerformClick()
    Assert-Preview ($script:copied -ceq 'key4') 'Incorrect ID copy'
    $view.CopyUV.PerformClick()
    $uv = $script:copied | ConvertFrom-Json
    Assert-Preview ($uv.Count -eq 4 -and -not (Compare-Object $view.Metadata.sprites.key4.uv $uv)) 'UV lost precision'
    $view.FocusSprite.PerformClick()
    $r = $canvas.SelectedSprite.Bounds
    $point = [Drawing.Point]::new(($canvas.ImageBounds.X + ($r.X + $r.Width / 2) * $canvas.ViewScale),
        ($canvas.ImageBounds.Y + ($r.Y + $r.Height / 2) * $canvas.ViewScale))
    Assert-Preview ($canvas.ClientRectangle.Contains($point) -and $canvas.HitTest($point).Id -eq 'key4') 'Selected sprite was not centered'
    Send-PreviewMouse OnMouseDoubleClick $point Left
    Assert-Preview ($view.EditId -eq 'key4' -and $view.Window.DialogResult -eq 'Cancel') 'Double click did not request edit'
    $searchBox.Text = 'key1'
    Update-EditorFilter
    Show-EditorSprite $view.EditId
    Assert-Preview ($editor.CurrentCell.RowIndex -eq 4 -and $editor.CurrentCell.ColumnIndex -eq 1 -and -not $script:filterActive) 'Return to hidden row failed'
    Assert-Preview ((Get-FileHash -LiteralPath $result.atlas).Hash -eq $hash) 'Preview modified PNG'
    Write-Output 'Preview layout, overlays, zoom, search, copy and editor navigation passed.'
} finally {
    if ($view) { $view.Window.Dispose() }
    $form.Dispose()
    foreach ($path in @($configPath, "$tempDir\atlas.json", "$tempDir\atlas_0.png", "$tempDir\atlas_1.png", "$tempDir\atlas_2.png", $tempDir)) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
}
