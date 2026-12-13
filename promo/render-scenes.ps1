Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'

$root   = 'C:\Users\setup\Documents\Default Project\mozika8'
$shots  = Join-Path $root 'screenshots'
$out    = Join-Path $root 'promo\work\scenes'
$clean  = Join-Path $root 'promo\work\shots'
New-Item -ItemType Directory -Force $out   | Out-Null
New-Item -ItemType Directory -Force $clean | Out-Null

$W = 2560; $H = 1440

function New-Canvas {
    $bmp = New-Object System.Drawing.Bitmap($W, $H)
    $bmp.SetResolution(96, 96)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.PixelOffsetMode = 'HighQuality'
    $g.TextRenderingHint = 'AntiAliasGridFit'

    $rect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect,
        [System.Drawing.Color]::FromArgb(255, 5, 8, 18),
        [System.Drawing.Color]::FromArgb(255, 10, 22, 48), 90.0)
    $blend = New-Object System.Drawing.Drawing2D.ColorBlend(4)
    $blend.Colors = @(
        [System.Drawing.Color]::FromArgb(255, 4, 7, 16),
        [System.Drawing.Color]::FromArgb(255, 8, 16, 38),
        [System.Drawing.Color]::FromArgb(255, 11, 23, 52),
        [System.Drawing.Color]::FromArgb(255, 5, 9, 20))
    $blend.Positions = @(0.0, 0.42, 0.72, 1.0)
    $bg.InterpolationColors = $blend
    $g.FillRectangle($bg, $rect)
    $bg.Dispose()
    @{ Bitmap = $bmp; G = $g }
}

function Add-Glow($g, [int]$cx, [int]$cy, [int]$r, [System.Drawing.Color]$c) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse($cx - $r, $cy - $r, 2 * $r, 2 * $r)
    $brush = New-Object System.Drawing.Drawing2D.PathGradientBrush($path)
    $brush.CenterColor = $c
    $brush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $c.R, $c.G, $c.B))
    $brush.CenterPoint = New-Object System.Drawing.PointF($cx, $cy)
    $g.FillEllipse($brush, $cx - $r, $cy - $r, 2 * $r, 2 * $r)
    $brush.Dispose(); $path.Dispose()
}

function Add-Vignette($g) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse(-420, -360, $W + 840, $H + 720)
    $brush = New-Object System.Drawing.Drawing2D.PathGradientBrush($path)
    $brush.CenterColor = [System.Drawing.Color]::FromArgb(0, 0, 0, 0)
    $brush.SurroundColors = @([System.Drawing.Color]::FromArgb(165, 2, 4, 10))
    $g.FillRectangle($brush, 0, 0, $W, $H)
    $brush.Dispose(); $path.Dispose()
}

function Add-Grid($g) {
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(8, 120, 165, 255), 1)
    for ($x = 0; $x -lt $W; $x += 64) { $g.DrawLine($pen, $x, 0, $x, $H) }
    for ($y = 0; $y -lt $H; $y += 64) { $g.DrawLine($pen, 0, $y, $W, $y) }
    $pen.Dispose()
}

function Round-Path([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    $p
}

# Clean the stale "Local library / Setup needed" sidebar card out of a screenshot.
function Save-CleanShot([string]$src, [string]$dst) {
    $bmp = [System.Drawing.Bitmap]::FromFile($src)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = 'HighQualityBicubic'

    $top    = $bmp.GetPixel(120, 500)
    $bottom = $bmp.GetPixel(120, 660)
    $rect = New-Object System.Drawing.Rectangle(0, 502, 235, 156)
    $lg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $top, $bottom, 90.0)
    $g.FillRectangle($lg, $rect)
    $lg.Dispose()
    $g.Dispose()
    $bmp.Save($dst, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

# Brand mark exactly as the app draws it: #5B95FF tile, white 8 rings, blue bars.
function New-Logo([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size)
    $bmp.SetResolution(96, 96)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.Clear([System.Drawing.Color]::Transparent)

    $k = $size / 40.0
    $tile = Round-Path 0 0 $size $size (11.5 * $k)
    $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 91, 149, 255))
    $g.FillPath($brush, $tile)
    $brush.Dispose()

    $mark = [System.Drawing.Image]::FromFile('C:\Users\setup\Documents\Default Project\mozika8\promo\work\mark-white.png')
    $clip = $g.Clip
    $g.SetClip($tile)
    $g.DrawImage($mark, (New-Object System.Drawing.Rectangle(0, 0, $size, $size)), 0, 0, $mark.Width, $mark.Height, [System.Drawing.GraphicsUnit]::Pixel)
    $g.ResetClip()
    $mark.Dispose()

    $g.Dispose()
    $bmp
}
function Add-Shot($g, [System.Drawing.Image]$img, [int]$x, [int]$y, [int]$w, [int]$h) {
    Add-Glow $g ($x + [int]($w / 2)) ($y + [int]($h / 2)) ([int]($w * 0.6)) ([System.Drawing.Color]::FromArgb(46, 47, 107, 255))

    $r = 26
    for ($i = 24; $i -ge 2; $i -= 2) {
        $sp = Round-Path ($x - $i) ($y - $i + 12) ($w + 2 * $i) ($h + 2 * $i) ($r + $i)
        $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(4, 0, 0, 0))
        $g.FillPath($b, $sp); $b.Dispose(); $sp.Dispose()
    }
    $sp = Round-Path ($x - 3) ($y + 3) ($w + 6) ($h + 6) ($r + 3)
    $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(110, 0, 0, 0))
    $g.FillPath($b, $sp); $b.Dispose(); $sp.Dispose()

    $clip = Round-Path $x $y $w $h $r
    $ia = $g.Save()
    $g.SetClip($clip)
    $g.DrawImage($img, (New-Object System.Drawing.Rectangle($x, $y, $w, $h)))
    $g.Restore($ia)

    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(104, 108, 152, 255), 2)
    $g.DrawPath($pen, $clip); $pen.Dispose(); $clip.Dispose()
}

function Add-Text($g, [string]$text, [single]$size, [System.Drawing.FontStyle]$style,
                  [System.Drawing.Color]$color, [single]$x, [single]$y) {
    $f = New-Object System.Drawing.Font('Segoe UI', $size, $style, 'Pixel')
    $b = New-Object System.Drawing.SolidBrush($color)
    $g.DrawString($text, $f, $b, $x, $y)
    $b.Dispose(); $f.Dispose()
}

function Add-Tracked($g, [string]$text, [single]$size, [System.Drawing.Color]$color, [single]$x, [single]$y, [single]$track) {
    $f = New-Object System.Drawing.Font('Segoe UI', $size, [System.Drawing.FontStyle]::Bold, 'Pixel')
    $b = New-Object System.Drawing.SolidBrush($color)
    $cx = $x
    foreach ($ch in $text.ToCharArray()) {
        $s = [string]$ch
        $g.DrawString($s, $f, $b, $cx, $y)
        $cx += $g.MeasureString($s, $f).Width - 4 + $track
    }
    $b.Dispose(); $f.Dispose()
}

function Add-Caption($g, [string]$eyebrow, [string]$title, [string]$sub1, [string]$sub2, [single]$x) {
    Add-Tracked $g $eyebrow 26 ([System.Drawing.Color]::FromArgb(255, 34, 211, 238)) $x 512 5
    $accent = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 91, 149, 255), 4)
    $g.DrawLine($accent, $x, 474, $x + 92, 474); $accent.Dispose()
    Add-Text $g $title 88 ([System.Drawing.FontStyle]::Bold) ([System.Drawing.Color]::FromArgb(255, 239, 244, 255)) $x 560
    Add-Text $g $sub1 34 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 157, 175, 209)) $x 690
    if ($sub2) { Add-Text $g $sub2 34 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 157, 175, 209)) $x 742 }
}

function Add-Chip($g, [string]$label, [single]$x, [single]$y) {
    $f = New-Object System.Drawing.Font('Segoe UI', 27, [System.Drawing.FontStyle]::Bold, 'Pixel')
    $tw = $g.MeasureString($label, $f).Width
    $padX = 30; $h = 62
    $p = Round-Path $x $y ($tw + 2 * $padX) $h 31
    $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(22, 120, 170, 255))
    $g.FillPath($brush, $p); $brush.Dispose()
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 130, 180, 255), 2)
    $g.DrawPath($pen, $p); $pen.Dispose()
    $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 196, 216, 255))
    $g.DrawString($label, $f, $b, $x + $padX, $y + ($h - $g.MeasureString($label, $f).Height) / 2 + 2)
    $b.Dispose(); $f.Dispose(); $p.Dispose()
    $tw + 2 * $padX
}

function Add-Eq($g, [int]$x, [int]$y, [int]$count, [single]$barW, [single]$gap, [single]$maxH) {
    $glow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(26, 80, 130, 255))
    for ($i = 0; $i -lt $count; $i++) {
        $phase = $i * 0.62
        $env = 0.42 + 0.58 * [math]::Abs([math]::Sin($phase))
        $micro = 0.55 + 0.45 * [math]::Abs([math]::Sin($i * 1.37 + 0.8))
        $h = $maxH * $env * $micro
        if ($h -lt $maxH * 0.12) { $h = $maxH * 0.12 }
        $bx = $x + $i * ($barW + $gap)
        $by = $y - $h / 2
        $p = Round-Path $bx $by $barW $h ($barW / 2)
        $mix = $i / [single]($count - 1)
        if ($mix -lt 0.55) {
            $t2 = $mix / 0.55
            $r = [int](91 + (139 - 91) * $t2); $gg = [int](149 + (92 - 149) * $t2); $bb = [int](255 - 1 * $t2)
        } else {
            $t2 = ($mix - 0.55) / 0.45
            $r = [int](139 + (34 - 139) * $t2); $gg = [int](92 + (211 - 92) * $t2); $bb = [int](254 + (238 - 254) * $t2)
        }
        $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(232, $r, $gg, $bb))
        $g.FillPath($brush, $p); $brush.Dispose()
        $g.FillPath($glow, (Round-Path ($bx - 6) ($by - 6) ($barW + 12) ($h + 12) (($barW + 12) / 2)))
        $p.Dispose()
    }
    $glow.Dispose()
}
$dot = [string][char]0x00B7

Save-CleanShot (Join-Path $shots 'windows-search.png')   (Join-Path $clean 'search.png')
Save-CleanShot (Join-Path $shots 'windows-player.png')   (Join-Path $clean 'player.png')
Save-CleanShot (Join-Path $shots 'windows-playlist.png') (Join-Path $clean 'playlist.png')

$shotSearch   = [System.Drawing.Image]::FromFile((Join-Path $clean 'search.png'))
$shotPlayer   = [System.Drawing.Image]::FromFile((Join-Path $clean 'player.png'))
$shotPlaylist = [System.Drawing.Image]::FromFile((Join-Path $clean 'playlist.png'))
$logoBig      = New-Logo 1024

# ---------------- 01 intro ----------------
$c = New-Canvas; $bmp = $c.Bitmap; $g = $c.G
Add-Grid $g
Add-Glow $g 1280 620 780 ([System.Drawing.Color]::FromArgb(72, 47, 107, 255))
Add-Glow $g 1760 280 540 ([System.Drawing.Color]::FromArgb(38, 139, 92, 246))
Add-Glow $g 800 1120 560 ([System.Drawing.Color]::FromArgb(28, 34, 211, 238))

$lw = 352
$g.DrawImage($logoBig, 1280 - $lw / 2, 286, $lw, $lw)

$fWord = New-Object System.Drawing.Font('Segoe UI', 132, [System.Drawing.FontStyle]::Bold, 'Pixel')
$mw = $g.MeasureString('MOZIKA', $fWord).Width
$bWord = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 239, 244, 255))
$startX = 1280 - ($mw + 62) / 2
$g.DrawString('MOZIKA', $fWord, $bWord, $startX, 752)
$bWord.Dispose(); $fWord.Dispose()
Add-Text $g '8' 132 ([System.Drawing.FontStyle]::Bold) ([System.Drawing.Color]::FromArgb(255, 34, 211, 238)) ($startX + $mw + 8) 752

Add-Text $g 'Premium audio, natively.' 44 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 157, 175, 209)) 936 956
Add-Tracked $g ('WINDOWS  ' + $dot + '  ANDROID') 24 ([System.Drawing.Color]::FromArgb(210, 150, 190, 255)) 1010 1048 5
Add-Vignette $g
$g.Dispose(); $bmp.Save((Join-Path $out '01-intro.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---------------- 02 search ----------------
$c = New-Canvas; $bmp = $c.Bitmap; $g = $c.G
Add-Grid $g
Add-Caption $g 'SEARCH' 'Search everything' 'Deezer, iTunes and free archive.org tracks,' 'in one honest list. Previews are labelled.' 150
Add-Shot $g $shotSearch 1010 268 1369 905
Add-Vignette $g
$g.Dispose(); $bmp.Save((Join-Path $out '02-search.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---------------- 03 playback ----------------
$c = New-Canvas; $bmp = $c.Bitmap; $g = $c.G
Add-Grid $g
Add-Shot $g $shotPlayer 180 268 1369 905
Add-Caption $g 'PLAYBACK' 'Play it your way' 'Seek, shuffle, repeat, background audio,' 'media keys and a real native player.' 1600
Add-Vignette $g
$g.Dispose(); $bmp.Save((Join-Path $out '03-playback.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---------------- 04 library ----------------
$c = New-Canvas; $bmp = $c.Bitmap; $g = $c.G
Add-Grid $g
Add-Caption $g 'SYNC' 'Yours, everywhere' 'Playlists and favourites sync with Google.' 'Your audio never leaves the device.' 150
Add-Shot $g $shotPlaylist 1010 268 1369 905
Add-Vignette $g
$g.Dispose(); $bmp.Save((Join-Path $out '04-library.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---------------- 05 free music (typographic) ----------------
$c = New-Canvas; $bmp = $c.Bitmap; $g = $c.G
Add-Grid $g
Add-Glow $g 1280 700 900 ([System.Drawing.Color]::FromArgb(64, 139, 92, 246))
Add-Glow $g 520 360 520 ([System.Drawing.Color]::FromArgb(34, 34, 211, 238))

Add-Tracked $g 'FREE MUSIC' 28 ([System.Drawing.Color]::FromArgb(255, 34, 211, 238)) 150 420 6
$accent = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 91, 149, 255), 4)
$g.DrawLine($accent, 150, 386, 242, 386); $accent.Dispose()
Add-Text $g 'Full tracks,' 132 ([System.Drawing.FontStyle]::Bold) ([System.Drawing.Color]::FromArgb(255, 239, 244, 255)) 146 470
Add-Text $g 'not just clips.' 132 ([System.Drawing.FontStyle]::Bold) ([System.Drawing.Color]::FromArgb(255, 34, 211, 238)) 146 622
Add-Text $g 'Public-domain and Creative Commons recordings from' 38 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 157, 175, 209)) 150 810
Add-Text $g 'archive.org. Real length, real files, play and save offline.' 38 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 157, 175, 209)) 150 866

Add-Eq $g 1430 730 26 15 21 430

$x = 150
foreach ($chip in @('archive.org', 'Creative Commons', 'No DRM')) {
    $x += (Add-Chip $g $chip $x 972) + 22
}
Add-Vignette $g
$g.Dispose(); $bmp.Save((Join-Path $out '05-free.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---------------- 06 end card ----------------
$c = New-Canvas; $bmp = $c.Bitmap; $g = $c.G
Add-Grid $g
Add-Glow $g 1280 540 900 ([System.Drawing.Color]::FromArgb(80, 47, 107, 255))
Add-Glow $g 700 260 520 ([System.Drawing.Color]::FromArgb(40, 139, 92, 246))
Add-Glow $g 1940 1180 640 ([System.Drawing.Color]::FromArgb(32, 34, 211, 238))

$lw = 196
$g.DrawImage($logoBig, 1280 - $lw / 2, 196, $lw, $lw)

Add-Text $g 'Music without limits.' 100 ([System.Drawing.FontStyle]::Bold) ([System.Drawing.Color]::FromArgb(255, 239, 244, 255)) 762 430
Add-Text $g 'Free full-length music from archive.org.' 40 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 34, 211, 238)) 740 606
Add-Text $g 'Official previews from Deezer and iTunes. Google sign-in and sync.' 33 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 157, 175, 209)) 610 672
Add-Tracked $g ('WINDOWS 10/11    ' + $dot + '    ANDROID 6+') 26 ([System.Drawing.Color]::FromArgb(220, 170, 205, 255)) 800 768 4
Add-Chip $g 'Download for Windows' 968 826 | Out-Null
Add-Chip $g 'Android APK' 1360 826 | Out-Null
Add-Text $g 'v1.0.5' 28 ([System.Drawing.FontStyle]::Regular) ([System.Drawing.Color]::FromArgb(255, 110, 133, 173)) 1226 1062

$url = 'l24-stargithubio.vercel.app/its-me-louay/mozika8'
$f = New-Object System.Drawing.Font('Segoe UI', 36, [System.Drawing.FontStyle]::Regular, 'Pixel')
$b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 214, 228, 255))
$uw = $g.MeasureString($url, $f).Width
$g.DrawString($url, $f, $b, 1280 - $uw / 2, 960)
$b.Dispose(); $f.Dispose()

Add-Vignette $g
$g.Dispose(); $bmp.Save((Join-Path $out '06-end.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

$shotSearch.Dispose(); $shotPlayer.Dispose(); $shotPlaylist.Dispose(); $logoBig.Dispose()
Get-ChildItem $out -Filter *.png | Select-Object Name, Length
