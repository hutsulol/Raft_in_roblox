# Из корня проекта. Пять фаз каждого клипа в тесном проходе.
Add-Type -AssemblyName System.Drawing
$data = (& ./bin/lune.exe run tests/worker_poses.luau sheet | ConvertFrom-Json)
$canvas = [Drawing.Bitmap]::new(1536, [int](114*[math]::Ceiling($data.Count/3)))
$g = [Drawing.Graphics]::FromImage($canvas)
$g.SmoothingMode = 'AntiAlias'
$g.Clear([Drawing.ColorTranslator]::FromHtml("#101e30"))
$font = [Drawing.Font]::new('Consolas',10)
$pen = [Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml("#1b2f48"),1)
$colors = @{Torso='#297fa5'; Head='#ffce96'; Crate='#bd7044'; Wrench='#ddf2ff'; 'Left Leg'='#6386b2';'Right Leg'='#93b8d7';'Right Arm'='#ffa941';'Left Arm'='#de8025'}
$faces = @(@(0,1,3,2),@(4,5,7,6),@(0,2,6,4),@(1,3,7,5),@(0,1,5,4),@(2,3,7,6))
$i = 0
foreach ($clip in $data) {
    $left = 512*($i%3)
    $top = 114*[math]::Floor($i/3)
    $g.DrawString($clip.name,$font,[Drawing.Brushes]::White,$left+9,$top+3)
    $g.DrawLine([Drawing.Pens]::SteelBlue,$left+8,$top+104,$left+496,$top+104)
    $x = $left+49
    foreach ($frame in $clip.frames) {
        $draw = foreach ($box in $frame) {
            foreach ($face in $faces) {
                $depth = 0
                $points = foreach ($idx in $face) {
                    $p = $box.points[$idx]
                    $depth += $p[2]
                    [Drawing.PointF]::new($x+14*$p[0],$top+104+14*$p[1])
                }
                [pscustomobject]@{Depth=$depth; Points=[Drawing.PointF[]]$points; Color=$colors[$box.name]}
            }
        }
        foreach ($polygon in ($draw | Sort-Object Depth)) {
            $brush = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($polygon.Color))
            $g.FillPolygon($brush,$polygon.Points)
            $g.DrawPolygon($pen,$polygon.Points)
            $brush.Dispose()
        }
        $x += 98
    }
    $i++
}
$canvas.Save((Join-Path $PWD 'docs/worker-poses.png'),[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$canvas.Dispose()
