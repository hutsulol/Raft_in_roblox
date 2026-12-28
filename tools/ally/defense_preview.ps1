# Из корня проекта после ./bin/lune.exe run tests/defense_layout.luau export
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$source=Get-Content -Raw -Encoding UTF8 src/StarterPlayerScripts/Defense.client.lua
$palette=@{}
foreach($pair in [regex]::Matches($source,'(\w+)=\{("[0-9A-F]{6}"[^}]+|"[0-9A-F]{6}")\}')){
    $palette[$pair.Groups[1].Value]=$pair.Groups[2].Value.Replace('"','').Split(',')
}
function PaintColor($hex) { [Drawing.ColorTranslator]::FromHtml('#'+$hex) }
$frames=Get-Content -Encoding UTF8 -Raw out/layout.json | ConvertFrom-Json
$icons=@{}
function PaintNode($n,[float]$px,[float]$py) {
    $x=$px+$n.x
    $y=$py+$n.y
    $w=$n.w
    $h=$n.h
    $r=[Drawing.RectangleF]::new($x,$y,$w,$h)
    if($n.style){
        $colors=$palette[$n.style]
        $path=[Drawing.Drawing2D.GraphicsPath]::new()
        $d=[Math]::Min(20,[Math]::Min([double]$h,[double]$w))
        if($n.style -in 'alert','disc'){$path.AddEllipse($r)}
        else{
            $path.AddArc($x,$y,$d,$d,180,90)
            $path.AddArc(($x+$w-$d),$y,$d,$d,270,90)
            $path.AddArc(($x+$w-$d),($y+$h-$d),$d,$d,0,90)
            $path.AddArc($x,($y+$h-$d),$d,$d,90,90)
            $path.CloseFigure()
        }
        $fill=if($colors.Length -gt 1){[Drawing.Drawing2D.LinearGradientBrush]::new($r,(PaintColor $colors[0]),(PaintColor $colors[1]),90.0)}else{[Drawing.SolidBrush]::new((PaintColor $colors[0]))}
        $g.FillPath($fill,$path)
        $fill.Dispose()
        $stroke=if($n.ring){$n.ring}else{$colors[2]}
        if($stroke){
            $pen=[Drawing.Pen]::new((PaintColor $stroke),2)
            $g.DrawPath($pen,$path)
            $pen.Dispose()
        }
        $path.Dispose()
    }
    if($n.art){
        $key=$n.art
        if(!$icons[$key]){
            $dir=if($key -match '^s\d_\d$'){'../../ref/star_crew/icons/'}else{'../../ref/defense_ui_v2/img/'}
            $file=Resolve-Path ($dir+$key+".png")
            $icons[$key]=[Drawing.Image]::FromFile($file.Path)
        }
        $img=$icons[$key]
        $ratio=[Math]::Min($w/$img.Width,$h/$img.Height)
        $dw=$ratio*$img.Width
        $dh=$ratio*$img.Height
        $g.DrawImage($img,[Drawing.RectangleF]::new(($x+($w-$dw)/2),($y+($h-$dh)/2),$dw,$dh))
    }
    if($n.text){
        $fmt=[Drawing.StringFormat]::GenericTypographic.Clone()
        if(!$n.left){$fmt.Alignment='Center'}
        $fmt.LineAlignment='Center'
        $size=$n.size
        do{
            $font=[Drawing.Font]::new('Arial',[float]$size,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
            $length=$g.MeasureString($n.text,$font,[int]$w,$fmt)
            if($length.Height -le ($h+1) -and $length.Width -le ($w+1)){break}
            if($size -le 12){Write-Output ("Check "+$n.text+" "+$w+"x"+$h+" "+$length);break}
            $size-=1
            $font.Dispose()
        }while($true)
        $ink=[Drawing.SolidBrush]::new((PaintColor $n.color))
        $g.DrawString($n.text,$font,$ink,$r,$fmt)
        $font.Dispose()
        $fmt.Dispose()
        $ink.Dispose()
    }
    if($n.scroll){$saved=$g.Save(); $g.SetClip($r)}
    foreach($child in $n.children){if(!$n.scroll -or $child.y -lt $h){PaintNode $child $x $y}}
    if($n.scroll){$g.Restore($saved)}
}
$folder=New-Item -ItemType Directory -Force -Path out/phone
foreach($frame in $frames.PSObject.Properties){
    foreach($width in 812,844){
        $height=if($width -eq 812){375}else{390}
        $scale=if($width -eq 812){1.0}else{750/732}
        $bmp=[Drawing.Bitmap]::new($width,$height)
        $g=[Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode='AntiAlias'
        $g.InterpolationMode='HighQualityBicubic'
        $g.TextRenderingHint='AntiAliasGridFit'
        $g.Clear((PaintColor '174669'))
        $g.TranslateTransform((($width-732*$scale)/2),(($height-363*$scale)/2))
        $g.ScaleTransform($scale,$scale)
        PaintNode $frame.Value 0 0
        $bmp.Save((Join-Path $folder.FullName ($frame.Name+'-'+$width+'.png')),[Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose()
        $bmp.Dispose()
    }
}
foreach($image in $icons.Values){$image.Dispose()}
