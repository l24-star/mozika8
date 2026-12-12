Add-Type -AssemblyName System.Drawing

$brand = "C:\Users\setup\Documents\Default Project\mozika8\branding\mozika8-logo-1024.png"
$res = "C:\Users\setup\Documents\Default Project\mozika8\android-native\app\src\main\res"

$src = [System.Drawing.Image]::FromFile($brand)

function Save-Scaled($img, $size, $path) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.DrawImage($img, 0, 0, $size, $size)
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

# round icon: circle mask
function Save-Round($img, $size, $path) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $pathCircle = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pathCircle.AddEllipse(0, 0, $size, $size)
    $g.SetClip($pathCircle)
    $g.DrawImage($img, 0, 0, $size, $size)
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

# white mark on transparency, extracted from the plate
function Get-MarkBitmap($img) {
    $srcBmp = New-Object System.Drawing.Bitmap $img
    $out = New-Object System.Drawing.Bitmap $srcBmp.Width, $srcBmp.Height, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    for ($y = 0; $y -lt $srcBmp.Height; $y++) {
        for ($x = 0; $x -lt $srcBmp.Width; $x++) {
            $c = $srcBmp.GetPixel($x, $y)
            $m = [Math]::Min($c.R, [Math]::Min($c.G, $c.B))
            if ($m -le 130) { continue }
            $a = [int][Math]::Min(255, (($m - 130) / 125.0) * 255)
            $out.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($a, 255, 255, 255))
        }
    }
    $srcBmp.Dispose()
    return $out
}

$mark = Get-MarkBitmap $src

$densities = @{
    'mdpi'    = 48
    'hdpi'    = 72
    'xhdpi'   = 96
    'xxhdpi'  = 144
    'xxxhdpi' = 192
}

foreach ($d in $densities.Keys) {
    $size = $densities[$d]
    $dir = Join-Path $res "mipmap-$d"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Save-Scaled $src $size (Join-Path $dir 'ic_launcher.png')
    Save-Round $src $size (Join-Path $dir 'ic_launcher_round.png')

    # adaptive foreground: 108dp canvas, mark inside the 72dp safe zone
    $fg = [int]($size * 108 / 48)
    $bmp = New-Object System.Drawing.Bitmap $fg, $fg
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $box = [int]($fg * 0.62)
    $off = [int](($fg - $box) / 2)
    $g.DrawImage($mark, $off, $off, $box, $box)
    $g.Dispose()
    $bmp.Save((Join-Path $dir 'ic_launcher_foreground.png'), [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

$mark.Dispose()
$src.Dispose()

Get-ChildItem "$res\mipmap-xxxhdpi" | Select-Object Name, Length
