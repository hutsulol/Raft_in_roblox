# Рядом два полноразмерных кадра для одного задания.
param($file)
Add-Type -AssemblyName System.Drawing
$rows=Get-Content $file -Encoding UTF8 -Raw | ConvertFrom-Json
foreach($row in $rows) {
    $l=[Drawing.Image]::FromFile($row.a)
    $r=[Drawing.Image]::FromFile($row.b)
    $width=$l.Width
    $height=$l.Height
    $canvas=[Drawing.Bitmap]::new((2*$width+10),($height+46))
    $g=[Drawing.Graphics]::FromImage($canvas)
    $g.Clear([Drawing.ColorTranslator]::FromHtml("#0B2039"))
    $g.TextRenderingHint='AntiAliasGridFit'
    $font=[Drawing.Font]::new('Arial',19,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $g.DrawString(("A    /    "+$row.title),$font,[Drawing.Brushes]::White,16,11)
    $g.DrawString(("B    /    "+$row.title),$font,[Drawing.Brushes]::White,($width+26),11)
    $g.DrawImageUnscaled($l,0,46)
    $g.DrawImageUnscaled($r,($width+10),46)
    $canvas.Save($row.output,[Drawing.Imaging.ImageFormat]::Png)
    $font.Dispose()
    $g.Dispose()
    $l.Dispose()
    $r.Dispose()
    $canvas.Dispose()
}
