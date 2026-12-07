# Renders the 1024px app icon (opaque, as iOS requires) from the mzry mark geometry.
Add-Type -AssemblyName System.Drawing
$out = Join-Path $PSScriptRoot "..\mzry\Assets.xcassets\AppIcon.appiconset\icon.png"
$n = 1024; $s = 42; $ox = $n / 2 - 11.1 * $s; $oy = $n / 2 - 12.5 * $s
$b = New-Object Drawing.Bitmap $n, $n, ([Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'
$bg = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.Point 0, 0), (New-Object Drawing.Point 0, $n), ([Drawing.Color]::FromArgb(30, 32, 40)), ([Drawing.Color]::FromArgb(10, 11, 14))
$g.FillRectangle($bg, 0, 0, $n, $n)
function P($x, $y) { New-Object Drawing.PointF ($ox + $x * $s), ($oy + $y * $s) }
$k = 4.07
$path = New-Object Drawing.Drawing2D.GraphicsPath
$path.AddLine((P 5 17.5), (P 5 10.6)); $path.AddBezier((P 5 10.6), (P 5 (10.6 - $k)), (P 11.1 (10.6 - $k)), (P 11.1 10.6)); $path.AddLine((P 11.1 10.6), (P 11.1 17.5))
$path.StartFigure()
$path.AddLine((P 11.1 10.6), (P 11.1 10.6)); $path.AddBezier((P 11.1 10.6), (P 11.1 (10.6 - $k)), (P 17.2 (10.6 - $k)), (P 17.2 10.6)); $path.AddLine((P 17.2 10.6), (P 17.2 17.5))
$pb = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.Point 0, -1), (New-Object Drawing.Point 0, ($n + 1)), ([Drawing.Color]::FromArgb(244, 245, 247)), ([Drawing.Color]::FromArgb(185, 190, 240))
$pen = New-Object Drawing.Pen $pb, (2.1 * $s); $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
$g.DrawPath($pen, $path)
$b.Save($out, [Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $b.Dispose()
"wrote $out"
