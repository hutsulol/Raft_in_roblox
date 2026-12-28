"""Сборка из локальной библиотеки владельца через Blender 4.5 / Audaspace."""
from pathlib import Path
import json
import os
import aud
import numpy as np

root = Path(__file__).resolve().parents[2]
base = Path(os.environ.get("DUSK_ROOT", "E:/Roblox-output"))
watch = base / "DuskTide_Watch_v5/runtime/DuskTide_Watch_v5"
encore = base / "R6_DuskTide_Encore_v3/build/foley"
out = root / "out"
bank = out / "audio"
bank.mkdir(exist_ok=True)
docs = root / "docs/arms"
docs.mkdir(exist_ok=True, parents=True)
sr = 48000
names = "PM Orel Piton Uzi PPSh AK M4 Rem SVD PKM RPG".split()
titles = ["ПМ", "Дезерт Игл", "Кольт Питон", "Узи", "ППШ", "АК", "М4", "Ремингтон", "СВД", "ПКМ", "РПГ-7"]
# Скорость, нижняя граница, длительность, вес корпуса, уровень атаки, скорость механики.
recipe = [(1.26,140,.57,.45,1.12,1.26),(.84,57,1.12,1.08,.87,.91),
          (.99,85,.93,.84,1.10,1.08),(1.32,118,.43,.43,.96,1.34),
          (1.43,136,.34,.50,1.2,1.45),(1.01,78,.78,.85,1.1,1.04),
          (1.13,98,.64,.65,1.2,1.18),(.77,46,1.22,1.35,.8,.83),
          (.89,63,1.72,.92,1.21,.95),(.71,46,.86,1.28,.88,.86),
          (.64,44,1.23,1.24,.62,.75)]
keys = {"click":"Холостой спуск", "out":"Извлечение", "in":"Вставка", "bolt":"Затвор",
        "case":"Гильза на досках", "open":"Открытие", "close":"Закрытие",
        "feed":"Лента", "pump":"Цевьё", "flight":"Полёт", "boom":"Разрыв", "far":"Вдали"}
for i in range(4):
    keys["fire"+str(i+1)] = "Выстрел "+str(i+1)


def read(path):
    s = aud.Sound(str(path))
    if s.specs[0] != sr:
        s = s.resample(sr, True)
    return s.data().mean(axis=1).astype(float)


def save(path, x):
    buf = np.ascontiguousarray(x.reshape(-1,1), dtype=np.float32)
    aud.Sound.buffer(buf,sr).write(str(path),sr,1,aud.FORMAT_FLOAT32,aud.CONTAINER_OGG,aud.CODEC_VORBIS,128000,4096)


def rms(x):
    return np.sqrt(np.mean(x*x)+1e-14)


def band(x, lo, hi):
    f = np.maximum(1,np.fft.rfftfreq(len(x),1/sr))
    return np.fft.irfft(np.fft.rfft(x)/np.sqrt((1+(lo/f)**6)*(1+(f/hi)**6)),len(x))


def crop(x):
    onset = np.flatnonzero(abs(x) > .095*max(abs(x)))[0]
    return x[max(0,onset-24):]


def pitch(x,k):
    return np.interp(np.arange(0,len(x),k),np.arange(len(x)),x)


def level(x):
    # Максимальная энергия окна 400 мс с K-взвешиванием при 48 кГц.
    n = len(x)+19200
    z = np.exp(-2j*np.pi*np.fft.rfftfreq(n))
    w = (1.53512486-2.69169619*z+1.19839281*z*z)/(1-1.69065929*z+.73248077*z*z)
    w *= (1-z)**2/(1-1.99004745*z+.99007225*z*z)
    y = np.fft.irfft(np.fft.rfft(x,n)*w,n)
    e = np.r_[0,np.cumsum(y*y)]
    return -0.691+10*np.log10(max(e[19200:]-e[:-19200])/19200+1e-15)


src = {k:crop(read(watch/(k+".ogg"))) for k in ["Shot"+str(i) for i in range(1,7)]+["Step","Clink","Cloth","Surf"]}
for i in (1,2):
    src["Impact"+str(i)] = crop(read(encore/f"Impact{i}.wav"))
rows, playlist = [], []
for j, id in enumerate(names):
    speed, low, length, weight, edge, mech = recipe[j]
    for event in list(keys)[-4:]+["far","click","out","in","bolt","case","open","close","pump","feed","flight","boom"]:
        if event in ("open","close") and id not in ("Piton","PKM"): continue
        if event in ("flight","boom") and id!="RPG": continue
        if event=="feed" and id!="PKM" or event=="pump" and id!="Rem": continue
        if id=="RPG" and event in ("out","bolt","case") or id in ("Piton","Rem") and event in ("out","bolt"): continue
        takes = []
        def layer(key, delay, k, gain, lo, hi, duration, offset=0):
            x = pitch(src[key][round(offset*sr):],k)[:round(duration*sr)]
            x = band(x,lo,hi)
            x = x / rms(x[:4800]) * gain
            x *= np.minimum(1,np.arange(len(x))[::-1]/(sr*min(.06,duration*.38)))
            takes.append((key,round(delay*sr),x))
        loud = -27
        if event.startswith("fire") or event=="far":
            i = int(event[-1])-1 if event!="far" else 4
            detune = [1,.963,1.04,.987,.87][i]
            shot = "Shot"+str(1+(2*j+i)%6)
            imp = "Impact"+str(1+(j+i)%2)
            k = speed*detune
            layer(shot,0,k,edge,low,14400,min(length,.49/k))
            layer(imp,.002,k*1.14,weight,low*.68,720,.44/k)
            layer("Clink",.025,mech*detune,.21,900,8900,.076)
            layer("Step",.061,mech,.14,180,4050,.094)
            # Ранние отражения и уходящий вдаль низ из тех же записей.
            for delay,vol,ratio in [(.061,.22,.93),(.135,.15,.78),(.253,.088,.68),(.42,.043,.56)]:
                if delay>=length*.8: break
                layer(shot,delay*length,k*ratio,vol,low,2400*ratio,length*(1-delay),.043)
            layer(imp,.155,k*.41,.105,55,1200,length-.155,.071)
            if id=="RPG":
                layer("Surf",.01,1.65,.26,90,2200,1.1,1)
            loud = -18.5 if event!="far" else -24
        elif event=="flight":
            layer("Surf",0,1.73,.65,135,2100,1.42,3)
            layer("Impact2",0,.44,.7,86,950,1.3)
            loud=-24
        elif event=="boom":
            layer("Impact1",0,.72,1.1,36,4900,.84)
            layer("Impact2",.088,.46,.91,47,2150,1.34)
            layer("Shot6",.018,.66,.5,90,6400,.68)
            loud=-18.5
        else:
            actions = {
             "click":[("Clink",0,1.61,.64,.048),("Step",.009,1.5,.51,.042)],
             "out":[("Clink",0,1.2,.65,.063),("Cloth",.014,1.5,1,.21),("Step",.063,.84,.6,.095)],
             "in":[("Step",0,.93,1,.11),("Clink",.013,.84,.86,.137),("Cloth",.04,1.2,.3,.11)],
             "bolt":[("Cloth",0,1.77,.69,.095),("Clink",.005,.9,.9,.08),("Step",.074,1,1,.12),("Clink",.084,1.43,.68,.1)],
             "case":[("Clink",0,1.15,1,.2),("Step",.004,1.36,.45,.049),("Clink",.095,1.23,.42,.1),("Clink",.182,1.01,.22,.13)],
             "open":[("Step",0,.88,.8,.14),("Clink",.019,.72,1,.14),("Cloth",.051,.91,.73,.19)],
             "close":[("Step",0,.78,1.3,.12),("Clink",.012,1.03,1,.16),("Step",.052,1.23,.51,.083)],
             "pump":[("Cloth",0,1.28,.85,.14),("Clink",.012,.8,.78,.11),("Step",.166,.81,1,.14),("Clink",.18,.87,1,.14)],
             "feed":[("Clink",i*.037,1.1+(i%3)*.10,.96-i*.065,.071) for i in range(7)]}
            for key,dt,k,g,dur in actions[event]:
                layer(key,dt/mech,k*mech,g,190,9600,dur/mech)
            loud = -32 if event=="case" else -30 if event=="click" else -26.5
        x=np.zeros(max(t+len(s) for _,t,s in takes))
        for _,t,s in takes: x[t:t+len(s)]+=s
        if event=="far": x=band(x,65,1230)
        x=crop(x)
        x[:30]*=np.linspace(.08,1,30)
        x=np.tanh(x/(5*rms(x[:5000])))
        x*=10**((loud-level(x))/20)
        path=bank/f"{id}_{event}.ogg"
        for attempt in range(4):
            save(path,x)
            y=read(path)
            peak=20*np.log10(max(abs(y)))
            db=level(y)
            attack=np.flatnonzero(abs(y)>.05*max(abs(y)))[0]*1000/sr
            if peak < -1.15 and abs(db-loud)<.55 and attack<=5: break
            if peak>=-1.15: x=.68*np.tanh(x/.68)
            if attack>5: x=crop(x)
            x*=10**((loud-level(x))/20)
        rows.append(dict(id=id,event=event,file=path.name,title=titles[j],label=keys[event],peak=round(peak,2),db=round(db,2),
                         attack=round(attack,3),sources=", ".join(dict.fromkeys(t[0] for t in takes))))
        playlist.extend((y,np.zeros(int(sr*(.27 if event.startswith("fire") else .16)))))
    playlist.append(np.zeros(int(.48*sr)))
save(out/"sounds.ogg",np.concatenate(playlist)*.88)
(out/"measurements.json").write_text(json.dumps(rows,ensure_ascii=False,indent=1),encoding="utf-8")
doc = """# Банк ручного оружия

Сборка tools/arms/sound.py, 48 кГц, моно Vorbis. Записи проекта и готовые эффекты взяты локально. Новых генераторов и библиотек нет.

* Shot1–6, Cloth, Step, Clink и Surf соответствуют одноимённым OGG в DuskTide_Watch_v5/runtime/DuskTide_Watch_v5. Shot — готовые миксы Encore на основе ударов и ранее добавленных шумовых слоёв. Исходная природа каждого слоя библиотеки не подтверждена.
* Impact1 и Impact2 — WAV в R6_DuskTide_Encore_v3/build/foley. По build/mix.py это фрагменты Boat_Explosion_v1 и v2. В BayPistol и sounds/tidemill этой копии подходящих отдельных записей нет.
* Четыре варианта используют разные исходные атаки, корпус, механику и отражения. Дальний вариант приглушён отдельно. У РПГ fire — пуск. Механика — монтаж имеющихся щелчков, шагов и ткани. Полёт — прибой и затухающий удар.
* out/sounds.ogg идёт в порядке строк. В out/arms.mp4 звучат файлы того же банка. Замеры сделаны после декодирования. Уровень — максимум K-взвешенного окна 400 мс, пик — выборочный dBFS, атака — первое превышение 5% пика. Разные роли имеют разные целевые уровни.

|Файл в out/audio|Источники|Уровень|Пик|Атака, мс|
|---|---|---:|---:|---:|
"""
for r in rows:
    doc+="|{file}|{sources}|{db}|{peak}|{attack}|\n".format(**r)
(docs/"sounds.md").write_text(doc,encoding="utf-8",newline="\n")
print("FILES",len(rows),"PEAK",max(r["peak"] for r in rows),"ATTACK",max(r["attack"] for r in rows))
for k in keys:
    a=[r["db"] for r in rows if r["event"]==k]
    if a: print(k,min(a),max(a))
