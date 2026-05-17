#requires -Version 5.1
# Generates the SmartInvoice app icon (.ico) from .NET drawing primitives.
# The look matches the in-app SmartInvoiceLogo widget in lib/app/.
#
# Output: mobile/windows/runner/resources/app_icon.ico
# Bundled sizes: 256, 128, 64, 48, 32, 16
#
# Run:  powershell -File "tools/make_app_icon.ps1"

Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$out  = Join-Path $root 'mobile\windows\runner\resources\app_icon.ico'

# Palette
$indigoDeep = [System.Drawing.Color]::FromArgb(255,  79,  70, 229)  # 4F46E5
$violet     = [System.Drawing.Color]::FromArgb(255, 124,  58, 237)  # 7C3AED
$fuchsia    = [System.Drawing.Color]::FromArgb(255, 219,  39, 119)  # DB2777
$orange     = [System.Drawing.Color]::FromArgb(255, 249, 115,  22)  # F97316
$cyan       = [System.Drawing.Color]::FromArgb(255,   6, 182, 212)  # 06B6D4
$emerald    = [System.Drawing.Color]::FromArgb(255,  16, 185, 129)  # 10B981
$ice        = [System.Drawing.Color]::FromArgb(255, 224, 231, 255)  # E0E7FF

function New-RoundedRectPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    if ($d -lt 1) { $d = 1 }
    $p.AddArc($x,         $y,         $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y,       $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0,   90)
    $p.AddArc($x,         $y + $h - $d, $d, $d, 90,  90)
    $p.CloseFigure()
    return $p
}

function New-LogoPng([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    # ── Outer squircle background ──
    $corner = [Math]::Round($size * 0.24)
    $bgPath = New-RoundedRectPath 0 0 $size $size $corner

    # 4-stop diagonal gradient
    $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF 0, 0),
        (New-Object System.Drawing.PointF $size, $size),
        $indigoDeep, $orange
    )
    $blend = New-Object System.Drawing.Drawing2D.ColorBlend 4
    $blend.Colors    = @($indigoDeep, $violet, $fuchsia, $orange)
    $blend.Positions = @(0.0, 0.42, 0.74, 1.0)
    $bgBrush.InterpolationColors = $blend
    $g.FillPath($bgBrush, $bgPath)

    # Clip subsequent drawing to the squircle
    $g.SetClip($bgPath)

    # ── Glassy gloss highlight (top-left radial) ──
    $glossPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $glossPath.AddEllipse(
        [single]($size * 0.28 - $size * 0.85),
        [single]($size * 0.18 - $size * 0.85),
        [single]($size * 1.7),
        [single]($size * 1.7)
    )
    $glossBrush = New-Object System.Drawing.Drawing2D.PathGradientBrush $glossPath
    $glossBrush.CenterColor = [System.Drawing.Color]::FromArgb(89, 255, 255, 255)  # 35% white
    $glossBrush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 255, 255, 255))
    $glossBrush.CenterPoint = New-Object System.Drawing.PointF ([single]($size * 0.28)), ([single]($size * 0.18))
    $g.FillPath($glossBrush, $glossPath)

    # ── Diagonal speed streak behind the S ──
    $streakPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(26, 255, 255, 255)), ([single]($size * 0.10))
    $streakPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $streakPen.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLine(
        $streakPen,
        [single]($size * 0.05), [single]($size * 0.62),
        [single]($size * 0.55), [single]($size * 0.12)
    )

    # ── The bold "S" mark ──
    $cx = $size * 0.46
    $barHalfW = $size * 0.21
    $barH = $size * 0.135
    $barR = $barH / 2

    # Top bar
    $topBar = New-RoundedRectPath `
        ([single]($cx - $size * 0.005 - $barHalfW)) `
        ([single]($size * 0.30 - $barH / 2)) `
        ([single]($barHalfW * 2)) `
        ([single]$barH) `
        ([single]$barR)

    # Bottom bar
    $bottomBar = New-RoundedRectPath `
        ([single]($cx + $size * 0.005 - $barHalfW)) `
        ([single]($size * 0.70 - $barH / 2)) `
        ([single]($barHalfW * 2)) `
        ([single]$barH) `
        ([single]$barR)

    # Diagonal connector — rotated rounded-rect bridging the bars.
    $connectorRaw = New-RoundedRectPath `
        ([single]($cx - $barHalfW * 0.92)) `
        ([single]($size * 0.50 - $barH / 2)) `
        ([single]($barHalfW * 2 * 0.92)) `
        ([single]$barH) `
        ([single]$barR)
    $rot = New-Object System.Drawing.Drawing2D.Matrix
    $rot.Translate([single]$cx, [single]($size * 0.50))
    $rot.Rotate(-31)  # ~-0.55 rad
    $rot.Translate([single](-$cx), [single](-$size * 0.50))
    $connectorRaw.Transform($rot)

    # Subtle drop shadow under the S
    $sPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $sPath.AddPath($topBar, $false)
    $sPath.AddPath($connectorRaw, $false)
    $sPath.AddPath($bottomBar, $false)

    # Manual blur via offset + transparent fill (cheap shadow)
    $shadowPath = $sPath.Clone()
    $shTrans = New-Object System.Drawing.Drawing2D.Matrix
    $shTrans.Translate(0, [single]($size * 0.012))
    $shadowPath.Transform($shTrans)
    $g.FillPath(
        (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(46, 0, 0, 0))),
        $shadowPath
    )

    # The S itself — vertical white→ice gradient
    $sBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF 0, 0),
        (New-Object System.Drawing.PointF 0, $size),
        [System.Drawing.Color]::White,
        $ice
    )
    $g.FillPath($sBrush, $sPath)

    # ── Accent pip — cyan→emerald, bottom-right ──
    $pipCx = $size * 0.795
    $pipCy = $size * 0.795
    $pipR  = $size * 0.085
    # Halo
    $g.FillEllipse(
        [System.Drawing.Brushes]::White,
        [single]($pipCx - $pipR - $size * 0.025),
        [single]($pipCy - $pipR - $size * 0.025),
        [single]($pipR * 2 + $size * 0.05),
        [single]($pipR * 2 + $size * 0.05)
    )
    # Cyan→emerald disc
    $pipPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pipPath.AddEllipse(
        [single]($pipCx - $pipR), [single]($pipCy - $pipR),
        [single]($pipR * 2),      [single]($pipR * 2)
    )
    $pipBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF ([single]($pipCx - $pipR)), ([single]($pipCy - $pipR))),
        (New-Object System.Drawing.PointF ([single]($pipCx + $pipR)), ([single]($pipCy + $pipR))),
        $cyan, $emerald
    )
    $g.FillPath($pipBrush, $pipPath)
    # Tiny inner highlight
    $g.FillEllipse(
        (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(140, 255, 255, 255))),
        [single]($pipCx - $pipR * 0.32 - $pipR * 0.32),
        [single]($pipCy - $pipR * 0.32 - $pipR * 0.32),
        [single]($pipR * 0.64),
        [single]($pipR * 0.64)
    )

    $g.ResetClip()
    $g.Dispose()
    return ,$bmp
}

# ── Build all sizes ──
$sizes = @(256, 128, 64, 48, 32, 16)
$pngBytes = @{}
foreach ($s in $sizes) {
    Write-Host ("  rendering {0}px..." -f $s)
    $bmp = New-LogoPng $s
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $pngBytes[$s] = $ms.ToArray()
    $ms.Dispose()
    $bmp.Dispose()
}

# ── Write the multi-image .ico ──
$fs = [System.IO.File]::Create($out)
$bw = New-Object System.IO.BinaryWriter $fs
$bw.Write([UInt16]0)
$bw.Write([UInt16]1)
$bw.Write([UInt16]$sizes.Count)
$dataOffset = 6 + 16 * $sizes.Count
foreach ($s in $sizes) {
    $bytes = $pngBytes[$s]
    $bw.Write([Byte]($s -band 0xFF))
    $bw.Write([Byte]($s -band 0xFF))
    $bw.Write([Byte]0)
    $bw.Write([Byte]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]32)
    $bw.Write([UInt32]$bytes.Length)
    $bw.Write([UInt32]$dataOffset)
    $dataOffset += $bytes.Length
}
foreach ($s in $sizes) { $bw.Write($pngBytes[$s]) }
$bw.Close()
$fs.Close()

Write-Host ""
Write-Host ("Written: " + $out) -ForegroundColor Green
Write-Host ("Size:    {0:N0} bytes" -f (Get-Item $out).Length)
