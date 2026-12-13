param(
    [string]$Ffmpeg = 'C:\Users\setup\Documents\Default Project\loulef-dv\resources\bin\ffmpeg.exe'
)
$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
$root  = 'C:\Users\setup\Documents\Default Project\mozika8\promo'
$scenes = Join-Path $root 'work\scenes'
$clips  = Join-Path $root 'work\clips'
New-Item -ItemType Directory -Force $clips | Out-Null

$plan = @(
    @{ file = '01-intro.png';    dur = 3.5; z0 = 1.00; z1 = 1.05 },
    @{ file = '02-search.png';   dur = 4.8; z0 = 1.02; z1 = 1.10 },
    @{ file = '03-playback.png'; dur = 4.8; z0 = 1.10; z1 = 1.02 },
    @{ file = '04-library.png';  dur = 4.8; z0 = 1.02; z1 = 1.09 },
    @{ file = '05-free.png';     dur = 4.8; z0 = 1.00; z1 = 1.06 },
    @{ file = '06-end.png';      dur = 5.8; z0 = 1.06; z1 = 1.00 }
)

$fps = 30
for ($i = 0; $i -lt $plan.Count; $i++) {
    $p = $plan[$i]
    $frames = [int][math]::Round($p.dur * $fps)
    $rate = ($p.z1 - $p.z0) / $frames
    $z = "{0:N4}+{1:N6}*on" -f $p.z0, $rate
    $out = Join-Path $clips ("c{0}.mp4" -f ($i + 1))
    $src = Join-Path $scenes $p.file
    $filter = "scale=3840:2160:flags=lanczos,zoompan=z='$z':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=${frames}:s=1920x1080:fps=$fps,format=yuv420p"
    & $Ffmpeg -hide_banner -loglevel error -y -loop 1 -i $src -vf $filter -frames:v $frames -c:v libx264 -preset slow -crf 16 $out
    if ($LASTEXITCODE -ne 0) { throw "scene $($i+1) failed" }
    Write-Host ("clip {0}: {1} frames" -f ($i + 1), $frames)
}

# --- assemble with crossfades ---
$T = 0.5
$inputs = @()
for ($i = 1; $i -le 6; $i++) { $inputs += '-i'; $inputs += (Join-Path $clips ("c{0}.mp4" -f $i)) }

$offsets = @()
$acc = 0.0
for ($i = 0; $i -lt 5; $i++) { $acc += $plan[$i].dur; $offsets += [math]::Round($acc - ($i + 1) * $T, 3) }

$fc = ''
$prev = '[0:v]'
for ($i = 0; $i -lt 5; $i++) {
    $outlbl = "[v$($i+1)]"
    $fc += "$prev[$($i+1):v]xfade=transition=fadeblack:duration=$T`:offset=$($offsets[$i])$outlbl;"
    $prev = $outlbl
}
$total = 26.0
$ac = "[6:a]afade=t=in:st=0:d=0.8,afade=t=out:st=22.8:d=3.2,loudnorm=I=-15:TP=-1.5:LRA=11,aresample=48000[a]"
$graph = $fc + $ac

$music = Join-Path $root 'work\morning.ogg'
$final = Join-Path $root 'MOZIKA8-Promo-1080p.mp4'
& $Ffmpeg -hide_banner -loglevel error -y @inputs -ss 45 -t $total -i $music -filter_complex $graph -map $prev -map '[a]' -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -r 30 -c:a aac -b:a 192k -movflags +faststart -shortest $final
if ($LASTEXITCODE -ne 0) { throw 'assembly failed' }
Get-Item $final | Select-Object Name, Length
