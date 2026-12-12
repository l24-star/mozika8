Add-Type -AssemblyName System.Drawing

$root = "C:\Users\setup\Documents\Default Project\mozika8\branding"
New-Item -ItemType Directory -Force -Path $root | Out-Null

function New-LogoBitmap([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $s = $size / 1024.0    # scale factor

    # ---- background plate ----
    $plate = New-Object System.Drawing.Drawing2D.GraphicsPath
    $r = 226 * $s
    $rect = New-Object System.Drawing.RectangleF (18 * $s), (18 * $s), (988 * $s), (988 * $s)
    $plate.AddArc($rect.X, $rect.Y, $r, $r, 180, 90)
    $plate.AddArc(($rect.Right - $r), $rect.Y, $r, $r, 270, 90)
    $plate.AddArc(($rect.Right - $r), ($rect.Bottom - $r), $r, $r, 0, 90)
    $plate.AddArc($rect.X, ($rect.Bottom - $r), $r, $r, 90, 90)
    $plate.CloseFigure()

    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(255, 255, 60, 74),
        [System.Drawing.Color]::FromArgb(255, 146, 0, 13),
        45.0)
    $grad.GammaCorrection = $true
    $g.FillPath($grad, $plate)

    # clip everything else to the plate
    $clipState = $g.Save()
    $g.SetClip($plate)




    # ---- the 8 : two donuts ----
    $white = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 255, 255))

    function Add-Donut($g, $cx, $cy, $ro, $ri, $brush, $s) {
        $p = New-Object System.Drawing.Drawing2D.GraphicsPath
        $p.FillMode = [System.Drawing.Drawing2D.FillMode]::Alternate
        $p.AddEllipse(($cx - $ro) * $s, ($cy - $ro) * $s, 2 * $ro * $s, 2 * $ro * $s)
        $p.AddEllipse(($cx - $ri) * $s, ($cy - $ri) * $s, 2 * $ri * $s, 2 * $ri * $s)
        $g.FillPath($brush, $p)
        $p.Dispose()
    }

    Add-Donut $g 512 336 198 134 $white $s
    Add-Donut $g 512 694 218 152 $white $s

    # ---- equalizer slots cut through the 8 ----
    $barWidth = 36.0
    $gap = 26.0
    $heights = @(250, 330, 250)
    $total = $heights.Count * $barWidth + ($heights.Count - 1) * $gap
    $x = 512.0 - $total / 2.0

    $cutPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    foreach ($h in $heights) {
        $y = 512.0 - $h / 2.0
        $rr = $barWidth / 2.0
        $xr = $x * $s
        $yr = $y * $s
        $wr = $barWidth * $s
        $hr = $h * $s
        $cutPath.AddArc($xr, $yr, $wr, $wr, 180, 180)
        $cutPath.AddArc($xr, ($yr + $hr - $wr), $wr, $wr, 0, 180)
        $cutPath.CloseFigure()
        $x += $barWidth + $gap
    }

    # fill slots with the exact same plate gradient => real cut-outs
    $cutBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(255, 255, 60, 74),
        [System.Drawing.Color]::FromArgb(255, 146, 0, 13),
        45.0)
    $cutBrush.GammaCorrection = $true
    $g.FillPath($cutBrush, $cutPath)

    $g.Restore($clipState)

    $cutBrush.Dispose(); $cutPath.Dispose()
    $white.Dispose(); $grad.Dispose(); $plate.Dispose()
    $g.Dispose()
    return $bmp
}

# master 1024
$bmp = New-LogoBitmap 1024
$bmp.Save("$root\mozika8-logo-1024.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()

# exports
foreach ($size in @(512, 256, 192, 180, 167, 152, 144, 120, 96, 72, 48)) {
    $b = New-LogoBitmap $size
    $b.Save("$root\mozika8-logo-$size.png", [System.Drawing.Imaging.ImageFormat]::Png)
    $b.Dispose()
}

# windows ico (multi-size)
$sizes = @(16, 24, 32, 48, 64, 128, 256)
$pngs = @()
foreach ($sz in $sizes) {
    $b = New-LogoBitmap $sz
    $ms = New-Object System.IO.MemoryStream
    $b.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $pngs += ,@($sz, $ms.ToArray())
    $b.Dispose()
}

$icoPath = "$root\app.ico"
$fs = [System.IO.File]::Create($icoPath)
$bw = New-Object System.IO.BinaryWriter $fs
$bw.Write([UInt16]0); $bw.Write([UInt16]1); $bw.Write([UInt16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
foreach ($entry in $pngs) {
    $sz = $entry[0]; $data = $entry[1]
    $bw.Write([Byte]($(if ($sz -ge 256) { 0 } else { $sz })))
    $bw.Write([Byte]($(if ($sz -ge 256) { 0 } else { $sz })))
    $bw.Write([Byte]0); $bw.Write([Byte]0)
    $bw.Write([UInt16]1); $bw.Write([UInt16]32)
    $bw.Write([UInt32]$data.Length)
    $bw.Write([UInt32]$offset)
    $offset += $data.Length
}
foreach ($entry in $pngs) { $bw.Write([Byte[]]$entry[1]) }
$bw.Flush(); $bw.Close(); $fs.Close()

Get-ChildItem $root -Filter *.png | Select-Object Name, Length
Get-Item $icoPath | Select-Object Name, Length
