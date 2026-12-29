"""Титры и перенос параметров экрана UITheme в фильм. Запуск из корня копии."""
import io,json,subprocess,sys,shutil
from pathlib import Path
sys.path.insert(0,'E:/Projects/RobloxOcean/tools/python_vendor')
from PIL import Image,ImageFont,ImageDraw
T=Path('assets_out/tmp')
O=Path('assets_out/island')
FF='E:/Roblox-output/Astra-night-20261227/ref/bin/ffmpeg.exe'
cuts=json.loads((T/'cuts.json').read_text('utf8'))
screen=json.loads((T/'screen.json').read_text())
ui=T/'overlay'
ui.mkdir(exist_ok=True)
def font(size,bold=True):
    return ImageFont.truetype('arialbd.ttf' if bold else 'arial.ttf',round(size))
def panel(frame):
    # Цвета Ocean, рамка 4, радиус 18. Координаты повторяют LivingIsland.client.
    out=Image.new('RGBA',(1280,720))
    s=frame['scale']
    if s<.01:return out
    w,h=round(490*s),round(256*s)
    x,y=640-w//2,round(frame['y']-h/2)
    draw=ImageDraw.Draw(out)
    draw.rounded_rectangle((x-5,y-5,x+w+5,y+h+5),radius=round(22*s),fill='#1c4f8f')
    for j in range(h):
        c=tuple(round(a+(b-a)*j/h) for a,b in zip((84,167,236),(58,127,208)))
        r=18*s
        pad=r-(max(0,r*r-max(0,r-min(j,h-j))**2))**.5
        draw.line((x+pad,y+j,x+w-pad,y+j),fill=c)
    for text,cy,size,tint in [('ОСТРОВ СВОБОДЕН',33,36,False),(frame['name'],74,26,False),
                             ('Доход в час',110,19,False),(f"{frame['amount']}   +{frame['diff']}",159,54,True),
                             ('Один рабочий стал охранником',224,22,False)]:
        draw.text((640,y+cy*s),text,font=font(max(1,size*s)),fill='#FFD95A' if tint else 'white',anchor='mm',
                  stroke_width=1,stroke_fill='#275683')
    return out

def caption(text):
    out=Image.new('RGBA',(1280,720))
    if text:
        draw=ImageDraw.Draw(out)
        face=font(22)
        w=round(draw.textlength(text,font=face)/2)+24
        draw.rounded_rectangle((640-w,649,640+w,693),radius=13,fill=(9,35,55,202))
        draw.text((640,670),text,anchor='mm',font=face,fill='white')
    return out
def png(im):
    stream=io.BytesIO()
    im.save(stream,format='PNG',compress_level=2)
    return stream.getvalue()
if 'titles' in sys.argv:
    captions=[png(caption(c[-1])) for c in cuts]
    cards=[png(panel(f)) for f in screen]
    for i in range(2850):
        j=max(n for n,cut in enumerate(cuts) if cut[0]*30<=i)
        n=i-61*30
        (ui/('%04d.png'%(i+1))).write_bytes(cards[n] if 0<=n<len(cards) else captions[j])

def run(*args):
    subprocess.run([FF,'-hide_banner','-loglevel','error','-y',*map(str,args)],check=True)
if 'encode' in sys.argv:
    assert all((T/'film'/('f%04d.jpg'%i)).is_file() for i in range(1,2851))
    pickups=sorted((T/'pickup').glob('f*.jpg'))
    if pickups:
        assert len(pickups)==690
        for path in pickups:shutil.copyfile(path,T/'film'/path.name)
    # Не оставляем пустую стойку после ухода охранника.
    cuts_filter="select='not(between(n,2355,2399))',setpts=N/30/TB"
    run('-framerate',30,'-start_number',1,'-i',T/'film/f%04d.jpg','-framerate',30,'-start_number',1,'-i',ui/'%04d.png',
        '-filter_complex','[0:v]scale=in_range=full:out_range=tv,format=yuv420p[scene];[scene][1:v]overlay=shortest=1,'+cuts_filter,'-an','-c:v','libx264','-threads',5,
        '-preset','medium','-crf',18,'-maxrate','3000k','-bufsize','4300k','-pix_fmt','yuv420p','-color_range','tv','-movflags','+faststart',O/'film.mp4')
    assert (O/'film.mp4').stat().st_size<40000000
if 'stills' in sys.argv:
    names=['arrival','island','camp','patrol','quarry','cart','freedom','guard']
    for i,second in enumerate([32,85,125,202,284,356,627,876]):
        source=T/'still'/('%04d.jpg'%second)
        dest=O/'stills'/('%02d_%s.jpg'%(i+1,names[i]))
        if second==627:
            run('-i',source,'-i',ui/'1882.png','-filter_complex','[1:v]scale=1920:1080[h];[0:v][h]overlay','-frames:v',1,'-q:v',1,dest)
        else:shutil.copyfile(source,dest)
