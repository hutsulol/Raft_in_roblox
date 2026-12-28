// node tools/pirate_anims/build.mjs
// Мир R6: +X вправо, +Y вверх, -Z вперёд. Углы поз в градусах, длины в studs.
import { readFileSync, writeFileSync } from 'node:fs'

const here = path => new URL(path, import.meta.url)
const storage = '../../src/ReplicatedStorage/'
const pi = Math.PI, rad = pi / 180, { sin, cos, abs, atan2 } = Math
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x))
const round = x => +x.toFixed(5)
const add = (a,b) => a.map((v,i) => v+b[i])
const sub = (a,b) => a.map((v,i) => v-b[i])
const scale = (a,k) => a.map(v => v*k)
const mix = (a,b,t) => add(scale(a,1-t), scale(b,t))
const unit = a => scale(a,1/Math.hypot(...a))
const xyz = a => a.slice(0,3)
const names = ['Torso','Head','Left Arm','Right Arm','Left Leg','Right Leg']
const parts = fn => Object.fromEntries(names.map((name,i) => [name,fn(name,i)]))

// CFrame хранится в том же порядке, что и в таблице Luau.
const pos = (x=0,y=0,z=0) => [x,y,z, 1,0,0, 0,1,0, 0,0,1]
const at = (p,r) => [...p,...r.slice(3)]
const X = a => [0,0,0, 1,0,0, 0,cos(a*rad),-sin(a*rad), 0,sin(a*rad),cos(a*rad)]
const Y = a => [0,0,0, cos(a*rad),0,sin(a*rad), 0,1,0, -sin(a*rad),0,cos(a*rad)]
const Z = a => [0,0,0, cos(a*rad),-sin(a*rad),0, sin(a*rad),cos(a*rad),0, 0,0,1]
const rotate = (a,v) => [3,6,9].map(i => a[i]*v[0]+a[i+1]*v[1]+a[i+2]*v[2])
const point = (a,v) => add(xyz(a),rotate(a,v))
function mul(a,b) {
    const out = point(a,b)
    for (let i=3;i<12;i+=3) {
        for (let j=3;j<=5;j++) out.push(a[i]*b[j]+a[i+1]*b[j+3]+a[i+2]*b[j+6])
    }
    return out
}
const cf = (...a) => a.reduce(mul)
function inv(a) {
    const r = [0,0,0, a[3],a[6],a[9], a[4],a[7],a[10], a[5],a[8],a[11]]
    return at(rotate(r,scale(xyz(a),-1)),r)
}
// Кратчайшая дуга относительного поворота, как в CFrame:Lerp.
// Соседние ключи заведомо ближе, чем пол-оборота.
function lerp(a,b,t) {
    if (t<=0) return a
    if (t>=1) return b
    const d = mul(inv(a),b)
    const v = [d[10]-d[8],d[5]-d[9],d[6]-d[4]]
    const angle = atan2(Math.hypot(...v),d[3]+d[7]+d[11]-1)*t
    const p = mix(xyz(a),xyz(b),t)
    if (angle<1e-8) return at(p,a)
    const [x,y,z] = unit(v), s = sin(angle), c = cos(angle), k = 1-c
    return at(p,mul(a,[0,0,0,
        c+k*x*x, k*x*y-s*z, k*x*z+s*y,
        k*y*x+s*z, c+k*y*y, k*y*z-s*x,
        k*z*x-s*y, k*z*y+s*x, c+k*z*z]))
}

// Читаем именно STD_R6, чтобы превью и обратный расчёт не расходились с игрой.
const player = readFileSync(here(storage+'CrewClips.lua'),'utf8')
const motors = ['RootJoint','Neck','Left Shoulder','Right Shoulder','Left Hip','Right Hip']
const joints = parts((_,i) => {
    const line = player.split('local STD_R6 = {')[1].split('\n').find(l => l.includes('"'+motors[i]+'"'))
    const pair = [...line.matchAll(/CFrame\.new\(([^)]+)\)/g)].map(m => m[1].split(',').map(Number))
    if (pair.length!==2 || pair.some(a => a.length!==12 || !a.every(Number.isFinite))) throw Error(line)
    return pair
})
function encode(world) {
    return parts((name,i) => {
        const [c0,c1] = joints[name]
        const parent = i ? world.Torso : pos()
        return cf(inv(c0),inv(parent),world[name],c1).map(round)
    })
}
function preview(keys,t) {
    const i = Math.max(1,keys.findIndex(k => k.t>=t))
    const a=keys[i-1], b=keys[i]
    let torso
    return parts((name,i) => {
        const [c0,c1] = joints[name]
        const tr = lerp(a.p[name],b.p[name],(t-a.t)/(b.t-a.t))
        const world = cf(i ? torso : pos(),c0,tr,inv(c1))
        if (!i) torso = world
        return world.map(round)
    })
}

// Кубическая кривая через опорные позы. Гасим скорость в точках разворота,
// сохраняем её на проходных ключах. Время в секундах.
function track(keys,t) {
    if (t<=keys[0][0]) return keys[0].slice(1)
    if (t>=keys.at(-1)[0]) return keys.at(-1).slice(1)
    const i=keys.findIndex(k=>k[0]>=t)-1
    const a=keys[i], b=keys[i+1], h=b[0]-a[0], u=(t-a[0])/h
    return a.slice(1).map((v,j) => {
        const slope = k => (keys[k+1][j+1]-keys[k][j+1])/(keys[k+1][0]-keys[k][0])
        function tangent(k) {
            if (!k || k===keys.length-1) return 0
            const l=slope(k-1), r=slope(k)
            return l*r>0 ? 2*l*r/(l+r) : 0
        }
        return v+(b[j+1]-v)*u*u*(3-2*u)+h*u*(1-u)*((1-u)*tangent(i)-u*tangent(i+1))
    })
}
const wave = (phase,delay=0) => sin(2*pi*(phase-delay))
const clips = {}
function clip(name,length,loop,pose,marks={},count=22) {
    const keys = []
    for (let i=0;i<=count;i++) {
        const t=round(length*i/count)
        const p=loop && i===count ? keys[0].p : encode(pose(t,t/length))
        keys.push({t,p})
    }
    clips[name]={loop,length,marks,keys}
}

// Корпус: x, y, z, наклон вперёд, разворот влево, крен вправо.
// Голова задаётся в мире, чтобы взгляд не уходил с цели при работе плеч.
const body = ([x,y,z,lean,yaw,bank]) => cf(pos(x,y,z),Z(-bank),X(-lean),Y(yaw))
function head(chest,[pitch,yaw,bank]) {
    return cf(pos(...point(chest,[0,1,0])),Y(yaw),X(pitch),Z(-bank),pos(0,.5,0))
}

// Рука: подъём, отвод от бока, поворот влево, сгиб, скрутка кисти.
// При сгибе верх блока оттягивается к локтю, вниз и назад.
function arm(side,[lift,out,yaw,bend=0,twist=0]) {
    const r=cf(Y(yaw),X(lift),Z(side*out),Y(side*twist))
    const shoulder=[side*(1.46+.09*bend+(side*r[4]<0 ? .265 : .36)*abs(r[4])),.55-.42*bend,-.09+.28*bend]
    return mul(at(shoulder,r),pos(0,-.52,0))
}
// Обратная задача для точного контакта ладони (нижней грани) с предметом.
// Локоть отведён наружу, иначе диагональ от плеча к рукоятке режет грудь.
function reach(side,hand,bend) {
    const elbow=[side*(1.46+.52*bend),.56-.41*bend,-.39-.47*bend]
    const [x,y,z]=unit(sub(hand,elbow))
    const r=mul(X(atan2(-z,-y)/rad),Z(Math.asin(x)/rad))
    return mul(at(hand,r),pos(0,1,0))
}

// Положение рукоятки относительно центра груди в осях мира и углы ствола.
// Обе руки следуют за одним цевьём, в том числе при отдаче и беге.
function rifle(chest,[x,y,z,pitch,yaw,bend=.88]) {
    // У морпеха приклад и цевьё движутся поступательно, хват не крутит приваренный ствол.
    if (pitch===undefined) {
        const handle=add(xyz(chest),[x,y,z]), local=inv(chest)
        return [reach(-1,point(local,add(handle,[0,0,-1.3])),.26),
            mul(local,mul(at(handle,grip),pos(0,1,0)))]
    }
    const gun=cf(pos(...add(xyz(chest),[x,y,z])),Y(yaw),X(pitch))
    const local=mul(inv(chest),gun)
    return [reach(-1,point(local,[-.28,.04,-1.30]),.26),reach(1,xyz(local),bend)]
}

// Нижний центр блока остаётся на заданной вертикали. У наклонной ноги
// касание пола идёт ребром или углом, учитываем все четыре угла подошвы.
function leg(x,z,lift,pitch,bank) {
    const r=mul(X(pitch),Z(bank))
    const bottom=-3+lift+.5*(abs(r[6])+abs(r[8]))
    return mul(at([x,bottom,z],r),pos(0,1,0))
}
function plant(side,hips,width,split) {
    const [x,y,z]=hips
    const knee=clamp(-y/.92)
    return leg(side*width,side*split,0,
        -side*split*24+z*13-20*knee,side*(width-.5)*23-x*16+side*knee*5)
}
const rest=[0,-.09,0,5,4,0], watch=[-2,0,0], loose=[13,9,0,.1,0], pistol=[34,10,5,.25,0]
const guard=[-.06,-.24,-.1,13,23,-4], blade=[116,18,4,.65,28], balance=[40,31,-16,.34,-12]
const recover=[0,-.06,0,12,-6,0], recoverL=[47,0,-12,.03,0], recoverR=[65,8,7,.16,0]
const ready=[.61,.14,-1.04,-19,16], sight=[.63,.65,-1.04,1,0]
const brace=[.02,-.2,-.12,11,-29,3], low=[.03,-.94,-.28,37,-24,5]
const level=[.5,.65,-1.14]
const grip=mul(body(brace),reach(1,rotate(inv(body(brace)),level),.88))
const pistolAim=[-.01,-.07,0,5,-12,0], aimL=[27,7,0,.15,0], aimR=[88,5,11,.05,0]
const close=[.64,.18,-1.28,14,21]
function rig({b=rest,h=watch,l=loose,r=pistol,g,hips=b,width=.68,split=.28,feet,leftHand,rightHand}) {
    const c=body(b)
    let [a,d]=g ? rifle(c,g) : [arm(-1,l),arm(1,r)]
    if (leftHand) {
        const w=leftHand[3]
        a=lerp(a,reach(-1,xyz(leftHand),.8),w)
        // На переходе к хвату компенсируем отход плеча по хорде дуги.
        a[0]+=.44*w*(1-w)
    }
    if (rightHand) d=lerp(d,reach(1,xyz(rightHand),.75),rightHand[3])
    const legs=feet || [-1,1].map(s=>plant(s,hips,width,split))
    return {Torso:c,Head:head(c,h),'Left Arm':mul(c,a),'Right Arm':mul(c,d),
        'Left Leg':legs[0],'Right Leg':legs[1]}
}


// Циклы на месте. Амплитуды дыхания, переноса веса и взгляда не совпадают по фазе.
const weapons=['Pistol','Rifle','Sabre']
function onGuard(w,mode,s,a) {
    const aim=mode==='aim', cover=mode==='cover'
    if (w==='Rifle' && aim) return {g:add(level,[.026*a,.037*s,.028*a])}
    if (w==='Rifle') return {g:add(cover?close:mode==='peek'?sight:ready,[.026*a,.037*s,.028*a,1.3*a,1.8*s])}
    if (w==='Pistol') {
        if (cover) return {r:[142+3*a,7,18,.89,22],l:[69+6*s,9,-30,.58,0]}
        if (aim) return {r:add(aimR,[1.6*a,0,0,0,0]),l:add(aimL,[3*s,0,0,0,0])}
        return {r:[54+3*a,9,10,.4,0],l:[21+5*s,12,-5,.3,0]}
    }
    if (cover) return {r:[78+3*a,16,5,.75,38],l:[38+5*s,21,-24,.72,0]}
    return {r:add(blade,[6*a,4*s,5*s,.1*a,6*a]),l:add(balance,[7*s,4*a,2*s,0,0])}
}
// После общего для всех видов оружия действия сначала прижать винтовку к поясу.
const entry=u=>.5+.5*cos(2*pi*u)
function carry(b,g,u,lean) {
    const w=entry(u)
    return {b:mix(b,[0,-.12,.15,lean,-10,2],w),g:[...mix(g,[.32,-.1,-.77,3,25],w),.88-.32*w]}
}
clip('RifleIdle',3,true,(_,u) => {
    const b=[.06*wave(u),-.11+.041*wave(u,.08),0,7+2*wave(u,.25),-25+3*wave(u,.06),2]
    return rig({...carry(b,onGuard('Rifle','idle',wave(u,.12),wave(u,.18)).g,u,7),
        h:[-4+3*wave(u,.14),10*wave(u,.22),-2]})
})
clip('SabreGuard',2,true,(_,u) => {
    const s=wave(u), a=wave(u,.18), w=entry(u)**3
    const arms=onGuard('Sabre','guard',s,a)
    return rig({b:mix(add(guard,[.22*s,.07*wave(2*u,.07),.13*a,4*a,9*s,5*a]),[0,-.17,0,15,7,0],w),
        h:[-5+2*a,6*wave(u,.05),3*s],width:.83,split:-.32,
        l:mix(arms.l,[50,12,-16,.18,0],w),r:mix(arms.r,[101,12,2,.4,20],w)})
})
for (const w of weapons) {
    const rifleman=w==='Rifle'
    const coverBody=add(low,[0,0,0,0,rifleman?0:30,0])
    clip('CoverIdle_'+w,3,true,(t,u) => {
        const s=wave(u), a=wave(u,.12)
        const [look]=track([[0,0],[.44,-6],[.85,-54],[1.23,-48],[1.73,6],[2.28,27],[3,0]],t)
        return rig({b:add(coverBody,[-look*.002,.046*a,0,2*s,look*.13,3*s]),
            h:[-15+5*a,look,6*s],width:.83,split:.47,...onGuard(w,'cover',s,a)})
    })
    if (w==='Sabre') continue
    const aimBody=rifleman?brace:pistolAim
    clip('Aim_'+w,2,true,(_,u) => rig({
        b:add(aimBody,[.035*wave(u),.026*wave(u,.1),.024*wave(u,.4),1.2*wave(u),1.4*wave(u,.06),0]),
        h:[-3+wave(u,.17),1.3*wave(u,.12),rifleman?8:1],width:.78,split:rifleman ? .44 : .32,
        ...onGuard(w,'aim',wave(u,.11),wave(u,.2))
    }))
    for (const dir of [-1,1]) {
        clip((dir<0?'PeekL_':'PeekR_')+w,1.6,true,(_,u) => {
            const lean=wave(u), breath=wave(u,.17)
            const b=[dir*(.55+.085*lean),-.55+.055*breath,-.22,18,rifleman?-26:14,dir*(25+4*lean)]
            const arms=onGuard(w,rifleman?'peek':'aim',breath,wave(u,.23))
            if (rifleman) arms.g=add(arms.g,[dir*.29,-dir*.21,-.12,0,0])
            else arms.r=[109+2*breath,3,-14,.06,0]
            const [out]=track([[0,0],[.21,1],[.78,1],[1,0]],u)
            const tucked=onGuard(w,'cover',0,0)
            for (const part in arms) arms[part]=mix(tucked[part],arms[part],out)
            return rig({b:mix(coverBody,b,out),h:mix([-15,0,0],[-4+breath,-dir*6,dir*12],out),
                width:.83,split:.47,...arms})
        })
    }

    // Выстрел вслепую: сначала присесть, затем вынести оружие над бруствером.
    clip('BlindFire_'+w,.8,false,t => {
        if (rifleman) {
            const [lift]=track([[0,0],[.073,-.07],[.33,1],[.58,1],[.8,0]],t)
            const [kick]=track([[.327,0],[.364,1],[.436,0],[.473,1.08],[.545,0],[.582,1.15],[.655,0]],t)
            const b=add(coverBody,[-.14*lift,-.21*lift,.1*kick,-14*lift-3*kick,13*lift,-21*lift-3*kick])
            const g=add(mix(close,[.56,2.18,-1.03,-5,6],lift),
                [.46*lift*(1-lift),.14*kick,.16*kick-.63*lift*(1-lift),8*kick,0])
            return rig({b,g,h:[-15-23*lift,14*lift,-8*lift],width:.83,split:.47})
        }
        const [s]=track([[0,0],[.11,-.12],[.34,1],[.51,.94],[.8,0]],t)
        const [kick]=track([[0,0],[.39,0],[.46,1],[.61,0],[.8,0]],t)
        const arms=onGuard(w,'cover',0,0)
        const b=add(coverBody,[0,-.12*s,.08*kick,6*s,-4*s,-5*s])
        arms.r=[142+12*s+9*kick,7-3*s,18-22*s,.89-1.56*s,22-18*s]
        arms.rightHand=[...rotate(inv(body(b)),[1.23,2.14+.15*kick,-1.47+.13*kick]),clamp(s)]
        return rig({b,h:[-15-16*s,14*s,-8*s],width:.83,split:.47,...arms})
    },{hit:.4})
}

// Три коротких толчка в плечо с нарастающим подбросом и отдельным возвратом головы.
clip('RifleShoot',.35,false,t => {
    const pulse=dt=>track([[0,0],[.025,-.08],[.058,1],[.105,.12],[.15,1.08],[.2,.17],
        [.245,1.19],[.31,-.06],[.35,0]],dt)[0]
    const s=pulse(t), a=pulse(t-.024)
    return rig({b:add(brace,[.017*s,0,.085*s,-3*s,1.7*s,0]),h:[-3+4*a,0,8],
        g:add(level,[.02*s,.103*s,.16*s]),width:.78,split:.44})
},{},21)

// Перенос ноги: вход и выход с той же производной, что у опорной ноги.
// Короткие разгон и торможение оставляют время для выноса колена.
function swing(u) {
    const ramp=.19
    if (u<ramp) return u*u/(2*ramp*(1-ramp))
    if (u>1-ramp) return 1-swing(1-u)
    return (u-ramp/2)/(1-ramp)
}
// Длина цикла, скорость, доля опоры, высота шага, присед, наклон, амплитуда корпуса.
const gaits={
    RifleWalk:[.6,10,.5,.5,.15,10,.09], RifleRun:[.46,16,.35,.64,.22,23,.18],
    StrafeL:[.46,9,.39,.42,.29,15,.082], StrafeR:[.46,9,.39,.42,.29,15,.082],
    BackStep:[.62,8,.5,.44,.2,7,.082], CrouchWalk:[.72,7,.5,.37,.77,33,.057],
    SprintLow:[.44,18,.3,.68,.43,36,.17], SearchWalk:[.7,8,.5,.46,.17,12,.075],
    WoundedWalk:[.84,6,.5,.43,.35,22,.135]
}
for (const [mode,[length,speed,stance,height,drop,lean,bob]] of Object.entries(gaits)) {
    const lateral=mode==='StrafeL'?-1:mode==='StrafeR'?1:0
    const back=mode==='BackStep', limp=mode==='WoundedWalk', scan=mode==='SearchWalk'
    const fast=speed>=16, lowRun=mode==='SprintLow', sneak=mode==='CrouchWalk'
    const variants=mode.startsWith('Rifle')?['Rifle']:limp?['Pistol']:weapons
    for (const w of variants) {
        const name=variants.length>1 ? mode+'_'+w : mode
        clip(name,length,true,(_,u) => {
            const turn=wave(u,.02), sway=wave(u,.09), lag=wave(u,.15), bounce=-wave(2*u,.04)
            const weight=limp?Math.max(0,turn):0
            const feet=[-1,1].map(side => {
                const f=(u+(side===1 ? .5 : 0))%1
                const a=clamp((f-stance)/(1-stance))
                const stride=speed*length*(stance/2-f+swing(a))
                const lift=height*sin(pi*a)**2*(limp && side===1 ? .35 : 1)
                const x=side*(lateral ? .98 : .56)+lateral*stride
                // На бегу быстрее подбираем стопу под корпус после отталкивания.
                const tuck=fast ? .31*cos(2*pi*Math.min(1,2*a)) : 0
                const z=lateral?side*.54:(back?stride:-stride)+tuck
                // Сдвиг верха блока по дуге колена, сильнее в начале переноса ноги.
                const knee=lift*(fast ? 1.53-.96*a : 1.1-.65*a)
                const pitch=clamp((-z+(sneak?-.65:0)-knee)*(fast?46:29),-59,52)
                const bank=lateral?(x-side*.53)*27:side*(3+lift*2)+3*sway
                return leg(x,z,lift,pitch,bank)
            })
            const yaw=w==='Rifle'?-27:w==='Sabre'?21:12
            const b=[-.105*sway+.17*lateral-.19*weight,-drop+bob*bounce-.165*weight,
                -lean*.009,lean+2.6*wave(2*u)+10*weight,yaw+(lateral?2:fast?9:5)*turn,
                lateral*8-4*sway-13*weight]
            const h=[(lowRun?-22:sneak?-11:limp?-19:-4)+2.4*wave(2*u,.19)-11*weight,
                scan?43*wave(u,.08):5*lag,limp?-12:2*sway]
            const arms=onGuard(w,lateral||back?'aim':'idle',lag,sway)
            if (w==='Rifle') {
                if (lateral || mode==='RifleWalk') arms.g=add(level,[.045*lag,.055*wave(2*u,.22),.055*sway])
                else {
                    const g=lowRun?[.66,.08,-1.27,-12,19]:fast?[.63,.18,-1.17,-14,18]:
                        back?sight:scan?[.61,.39,-1.13,-6,9]:ready
                    arms.g=add(g,[.063*lag,.055*wave(2*u,.22),.055*sway,3*wave(2*u,.14),scan?9*lag:2*lag])
                }
            } else if (limp) {
                arms.r=[22-14*lag,16,3,.37,4]
                arms.leftHand=[-.49,-.57,-1.02,1]
            } else if (w==='Sabre') {
                arms.r=[(lowRun?-28:fast?45:sneak?70:108)-10*lag,20+6*turn,7,.46,32]
                arms.l=[32+(fast?54:24)*sway,24,-10,.46,0]
            } else {
                arms.r=lateral||back?[104+3*lag,2,-12,.14,0]:
                    [(lowRun?77:sneak?92:69)-(fast?27:8)*lag,11,9,.42,4]
                arms.l=[23+(fast?61:sneak?14:32)*sway,14+5*turn,-6,.26,0]
            }
            if (fast) {
                const weight=entry(u), look=mix(h,[-6,0,0],weight)
                if (arms.g) return rig({h:look,feet,...carry(b,arms.g,u,15)})
                return rig({b:mix(b,[0,-.19,-.1,20,3,0],weight),h:look,feet,
                    l:mix(arms.l,[50,12,-16,.18,0],weight),r:mix(arms.r,[73,13,9,.21,0],weight)})
            }
            return rig({b,h,feet,...arms})
        })
    }
}


// Разовые действия. В таблицах — доля длительности и поза. Грудь начинает движение,
// затем вес переходит на ноги, догоняют взгляд и руки. На концах оставляем покой.
function action(name,length,base,channels,marks={}) {
    const delay={h:2,l:1,r:2,g:1,leftHand:1,rightHand:2}
    clip(name,length,false,(t,u) => {
        const pose={...base}
        for (const [part,keys] of Object.entries(channels)) {
            const dt=(delay[part]||0)/(30*length)
            pose[part]=track(keys,(u-dt)/(1-dt))
        }
        if (channels.b) pose.hips=track(channels.b,(u-1/(30*length))/(1-1/(30*length)))
        return rig(pose)
    },marks)
}
const neutral={b:rest,h:watch,l:loose,r:pistol}
const fencing={b:guard,h:[-5,0,0],l:balance,r:blade,width:.83,split:-.52}
// При наложении корпус остаётся от Aim, поэтому сохраняем его углы и при перезарядке.
action('Reload_Rifle',2.2,{width:.78,split:.44},{
    b:[[0,...brace],[.22,-.09,-.29,-.06,11,-29,3],[.43,.05,-.35,0,11,-29,3],
        [.58,-.06,-.19,-.08,11,-29,3],[.76,.04,-.24,0,11,-29,3],[1,...brace]],
    h:[[0,-3,0,8],[.22,-29,-12,9],[.42,-36,12,5],[.6,-22,-6,8],[.78,-14,-9,4],[1,-3,0,8]],
    g:[[0,...level],[.2,.51,.28,-1.06],[.41,.4,.09,-1.03],[.54,.41,.19,-1.09],
        [.59,.43,.42,-1.15],[.67,.51,.31,-1.13],[.76,.54,.39,-1.01],[.81,.49,.43,-1.25],[1,...level]]
})
action('Reload_Pistol',1.8,{l:aimL,r:aimR,width:.78,split:.32},{
    b:[[0,...pistolAim],[.19,-.09,-.22,.04,14,-12,5],[.4,.09,-.28,0,20,-7,9],
        [.58,-.06,-.13,-.08,9,-14,2],[.74,.07,-.19,0,13,-21,-4],[1,...pistolAim]],
    h:[[0,...watch],[.17,-28,-12,9],[.36,-39,17,5],[.55,-25,-6,8],[.74,-14,-9,4],[.88,3,14,0],[1,...watch]],
    leftHand:[[0,-.9,.05,-1.7,0],[.19,.04,.05,-1.34,1],[.25,.04,-.05,-1.34,1],
        [.37,-1.19,-1.05,-.86,1],[.44,-1.3,-.88,-1.01,1],[.54,-.05,-.45,-1.39,1],
        [.585,.1,.33,-1.44,1],[.63,-.23,-.04,-1.49,1],[.71,-.25,.58,-1.75,1],
        [.79,.03,.64,-1.07,1],[.84,-.25,.51,-1.62,1],[1,-.8,.04,-1.6,0]],
    rightHand:[[0,.66,.28,-1.34,0],[.18,.32,.38,-1.36,1],[.4,.29,.26,-1.32,1],
        [.57,.29,.59,-1.42,1],[.67,.29,.4,-1.46,1],[.81,.38,.35,-1.26,1],[1,.77,.17,-1.27,0]]
})

action('ThrowBomb',1.4,neutral,{
    b:[[0,...rest],[.22,.05,-.23,-.1,17,6,6],[.48,.21,-.31,.13,4,36,13],
        [.62,.03,-.18,.06,-6,17,7],[.76,-.22,-.38,-.3,29,-32,-14],[.87,-.13,-.27,-.23,22,-18,-8],[1,...rest]],
    h:[[0,...watch],[.19,-28,3,7],[.44,12,8,-4],[.63,21,0,1],[.8,1,-7,-7],[1,...watch]],
    leftHand:[[0,-.6,.24,-1.23,0],[.16,-.02,.16,-1.37,1],[.26,-.04,.29,-1.39,1],[.4,-1,.87,-1,0],[1,-1,0,-1,0]],
    rightHand:[[0,.53,.2,-1.34,0],[.18,.46,.17,-1.35,1],[.27,.45,.28,-1.38,1],[.44,1.3,.22,-1.19,0],[1,1,0,-1,0]],
    l:[[0,...loose],[.24,74,16,-24,.64,0],[.42,141,37,0,.58,14],[.54,205,23,0,-.32,18],
        [.64,160,12,2,-.45,7],[.79,67,3,-23,.1,-11],[.87,32,12,-16,.38,0],[1,...loose]],
    r:[[0,...pistol],[.28,62,7,22,.58,0],[.51,78,22,10,.21,0],[.75,-19,27,4,.37,0],[1,...pistol]]
},{release:.89})

// Левая рука свободна для команды, правая удерживает оружие.
action('SignalFlank',1.1,neutral,{
    b:[[0,...rest],[.18,.09,-.19,.08,9,-15,6],[.39,-.07,-.11,-.11,12,-22,-3],
        [.68,-.25,-.2,0,8,22,-11],[.81,-.13,-.16,.06,4,17,-6],[1,...rest]],
    h:[[0,...watch],[.28,1,-13,0],[.57,3,58,-6],[.74,0,46,-4],[1,...watch]],
    l:[[0,...loose],[.16,35,17,-5,.56,0],[.36,102,4,16,0,0],[.49,111,12,30,0,8],
        [.68,88,62,12,-.1,18],[.79,66,51,2,.15,9],[1,...loose]],
    r:[[0,...pistol],[.33,55,17,0,.47,0],[.69,23,21,3,.43,0],[1,...pistol]]
})
action('SignalAdvance',1,neutral,{
    b:[[0,...rest],[.3,.09,-.13,.09,-5,14,6],[.58,-.13,-.26,-.23,23,-14,-7],[.76,-.06,-.18,-.16,17,-10,-3],[1,...rest]],
    h:[[0,...watch],[.29,10,12,3],[.58,-12,0,-3],[.76,3,0,0],[1,...watch]],
    l:[[0,...loose],[.16,74,43,0,.5,0],[.31,167,23,-7,.42,14],[.39,173,16,0,.23,8],
        [.57,108,5,11,-.14,0],[.71,80,8,8,0,0],[1,...loose]],
    r:[[0,...pistol],[.32,67,10,10,.4,0],[.63,17,22,0,.1,0],[1,...pistol]]
})
action('SignalHold',.9,neutral,{
    b:[[0,...rest],[.17,.07,-.21,0,13,9,6],[.4,-.08,-.03,0,1,-9,-5],[.72,-.06,-.1,0,5,-7,-3],[1,...rest]],
    h:[[0,...watch],[.29,5,32,0],[.57,1,7,0],[.77,-7,0,3],[1,...watch]],
    l:[[0,...loose],[.13,42,34,2,.44,0],[.4,178,11,0,-.8,12],[.5,168,13,-5,-.62,8],[.73,170,12,-5,-.65,8],[1,...loose]],
    r:[[0,...pistol],[.46,62,11,4,.6,0],[1,...pistol]]
})
action('ShoutAlert',1.2,neutral,{
    b:[[0,...rest],[.21,.06,-.19,.08,12,32,4],[.38,-.07,-.04,.06,-8,40,-5],
        [.58,-.12,-.15,-.06,5,23,-7],[.76,.04,-.08,.04,-4,-9,3],[1,...rest]],
    h:[[0,...watch],[.22,2,63,-7],[.39,17,52,-9],[.56,6,31,-6],[.74,11,-20,2],[1,...watch]],
    leftHand:[[0,-1,0,-1,0],[.25,-.58,1.19,-.86,1],[.42,-.49,1.29,-.9,1],
        [.56,-.52,1.13,-.95,1],[.73,-.34,1.21,-.97,1],[1,-1,0,-1,0]],
    r:[[0,...pistol],[.36,48,31,8,.27,0],[.65,66,22,5,.43,0],[1,...pistol]]
})
action('Spot',.8,neutral,{
    b:[[0,...rest],[.19,.06,-.05,.17,-13,9,6],[.44,-.13,-.21,-.18,19,-19,-8],[.65,-.12,-.17,-.1,12,-16,-4],[1,...rest]],
    h:[[0,...watch],[.14,12,22,7],[.35,-7,-8,-2],[.64,1,-6,-2],[1,...watch]],
    l:[[0,...loose],[.16,35,39,-7,.61,0],[.4,117,6,18,-.19,0],[.54,105,4,15,0,0],[.69,108,5,16,0,0],[1,...loose]],
    r:[[0,...pistol],[.21,66,32,0,.43,0],[.47,23,21,4,.14,0],[1,...pistol]]
})


action('Feint_Sabre',.7,fencing,{
    b:[[0,...guard],[.18,.12,-.29,.1,8,-5,7],[.46,-.15,-.35,-.24,21,34,-9],[.67,.04,-.18,.08,4,9,3],[1,...guard]],
    h:[[0,-5,0,0],[.28,5,8,2],[.52,-12,0,-8],[1,-5,0,0]],
    r:[[0,...blade],[.18,151,34,-13,.5,39],[.47,107,6,-5,0,4],[.57,99,9,3,.11,-9],
        [.76,139,25,4,.79,30],[1,...blade]],
    l:[[0,...balance],[.32,68,16,-14,.56,0],[.55,3,44,0,.2,0],[1,...balance]]
})
action('Taunt_Sabre',1.6,fencing,{
    b:[[0,...guard],[.18,.12,-.15,.06,3,9,6],[.39,.16,-.08,.14,-9,3,10],[.57,.07,-.19,.04,4,-5,4],
        [.74,-.13,-.34,-.21,25,-17,-9],[1,...guard]],
    h:[[0,-5,0,0],[.19,7,5,5],[.36,21,-4,12],[.54,8,8,4],[.72,-15,5,-7],[.84,4,0,0],[1,-5,0,0]],
    r:[[0,...blade],[.19,85,41,-10,.25,57],[.4,29,51,-8,.14,93],[.72,14,39,0,.21,61],[1,...blade]],
    l:[[0,...balance],[.21,83,12,-8,.1,0],[.35,134,9,-14,.81,32],[.47,87,7,-6,.05,12],
        [.59,141,11,-11,.85,37],[.73,106,13,16,.01,15],[.86,66,21,-4,.15,5],[1,...balance]]
})
action('Parry_Sabre',.5,fencing,{
    b:[[0,...guard],[.14,.08,-.32,-.05,18,12,5],[.44,-.17,-.22,.13,3,32,-11],[.61,-.14,-.27,.1,6,25,-8],[1,...guard]],
    h:[[0,-5,0,0],[.38,4,-4,-9],[.56,-8,3,-4],[1,-5,0,0]],
    r:[[0,...blade],[.1,105,24,0,.39,12],[.41,128,2,34,.2,-20],[.53,124,4,30,.38,-15],[.71,136,18,8,.53,17],[1,...blade]],
    l:[[0,...balance],[.33,9,54,-8,.21,0],[.58,20,45,-8,.28,0],[1,...balance]]
})

for (const sign of [-1,1]) {
    const front=sign===1
    action(front?'HitFront':'HitBack',.45,neutral,{
        b:[[0,...rest],[.09,0,-.14,0,7,3,0],[.33,.16*sign,-.19,.23*sign,6-26*sign,20*sign,11*sign],
            [.59,.06,-.33,0,15-7*sign,6*sign,-5*sign],[1,...rest]],
        h:[[0,...watch],[.29,22*sign,19*sign,14*sign],[.62,-13*sign,-6*sign,-6*sign],[1,...watch]],
        r:[[0,...pistol],[.26,front?65:-7,38,7,.14,7],[.63,front?18:56,18,0,.44,0],[1,...pistol]],
        l:[[0,...loose],[.35,front?53:-26,46,-7,.18,0],[.68,front?7:29,16,0,.23,0],[1,...loose]]
    })
}
action('Stagger',1,neutral,{
    b:[[0,...rest],[.17,.29,-.29,.17,-12,-23,22],[.36,.1,-.46,.06,17,-12,8],
        [.54,-.34,-.6,-.19,34,19,-24],[.73,-.17,-.41,-.09,23,11,-11],[.88,.07,-.18,0,5,-1,5],[1,...recover]],
    h:[[0,...watch],[.14,14,-31,17],[.39,-22,-9,10],[.56,-39,23,-25],[.82,-14,4,-8],[1,...watch]],
    r:[[0,...pistol],[.22,66,61,6,.1,0],[.54,18,47,9,.31,0],[.78,44,18,2,.61,0],[1,...recoverR]],
    l:[[0,...loose],[.26,-22,35,0,.13,0],[.46,59,68,0,.11,0],[.69,39,30,-15,.55,0],[1,...recoverL]]
})
action('DiveCover',.8,neutral,{
    b:[[0,...rest],[.14,0,-.26,.11,11,11,0],[.31,-.07,-.17,-.28,28,-6,-5],
        [.59,-.15,-1.07,-.48,56,-11,-13],[.76,-.07,-.86,-.34,32,1,1],[1,.03,-.94,-.28,37,6,5]],
    h:[[0,...watch],[.29,6,2,-4],[.59,-46,17,-12],[.78,-21,5,2],[1,-15,0,0]],
    r:[[0,...pistol],[.24,78,27,6,.19,0],[.55,133,16,13,.4,9],[.74,151,9,16,.74,22],[1,142,7,18,.89,22]],
    l:[[0,...loose],[.19,-18,24,0,.12,0],[.43,81,34,-3,.12,0],[.59,89,29,-12,.12,0],[1,69,9,-30,.58,0]]
})
clip('Suppressed',1.2,true,(t,u) => {
    const [duck]=track([[0,0],[.16,1],[.37,.52],[.51,.91],[.69,.84],[1.04,-.1],[1.2,0]],t)
    const b=[.15*wave(u),-.67-.3*duck,-.26,26+17*duck,-7+10*wave(u),11+6*duck]
    return rig({b,
        h:[-22-21*duck,18*wave(u,.08),11],l:[152+7*wave(u,.13),-6,-37,.18,18],
        leftHand:[...rotate(inv(body(b)),[.04,2.31-.23*duck,-1.29]),1],r:[72+12*wave(u,.19),16,21,.78,11],width:.85,split:.45})
})
clip('SearchLook',4,true,t => {
    const b=track([[0,...rest],[.63,-.14,-.16,0,7,28,-7],[1.05,-.13,-.17,0,9,23,-4],
        [1.73,.19,-.22,0,12,-38,11],[2.16,.22,-.19,0,9,-31,8],[2.81,.43,-.86,-.39,42,-17,24],
        [3.25,.36,-.79,-.32,37,-9,18],[3.62,.08,-.24,-.07,17,4,4],[4,...rest]],t)
    const h=track([[0,...watch],[.53,4,75,-3],[.97,-7,61,-6],[1.6,4,-86,7],[2.13,-8,-68,9],
        [2.83,-39,-34,18],[3.26,-24,18,14],[3.75,4,8,1],[4,...watch]],t)
    return rig({b,h,r:[53-b[1]*46,12,8,.46,4],l:[22-b[1]*33,14-b[1]*25,-7,.27,0]})
})

// Корень переносит игровой скрипт. Ведущая нога принимает вес первой.
for (const dir of [-1,1]) {
    clip(dir<0?'DodgeL':'DodgeR',.7,false,(_,u) => {
        const [x,y,lean,dip,swing]=track([[0,0,-.09,6,0,0],[.15,-.21,-.57,19,7,.2],
            [.33,.19,-.32,31,34,.86],[.48,.29,-.12,26,29,1],[.68,.08,-.36,20,11,.75],
            [.81,.2,-.68,27,-8,.48],[.92,.08,-.27,18,-4,.12],[1,0,-.06,12,0,0]],u)
        const feet=[-1,1].map(side => {
            const lead=side===dir
            const [air]=track([[3/23,0],[lead?.4:.51,1],[lead?16/23:18/23,0]],u)
            const x=side*.65+dir*(lead?.38:-.46)*air
            return leg(x,side<0?.12:-.15,air*(lead?.57:.83),
                (side<0?4:8)-(lead?21:40)*air,side*(9+air*14))
        })
        return rig({b:[dir*x,y,-.15*swing,lean,-6+dir*13*swing,dir*dip],
            h:[-3-15*swing,-dir*10*swing,dir*dip*.44],feet,
            l:mix(recoverL,dir<0?[89,8,-21,.64,9]:[16,48,-16,.27,0],swing),
            r:mix(recoverR,dir>0?[104,9,21,.58,9]:[47,49,12,.36,0],swing)})
    },{},23)
}

// Превью проходит обратно через округлённые Transform, а не через авторские позы.
const previewClips={}
const out=['-- Сгенерировано tools/pirate_anims/build.mjs. Править позы в генераторе.',
    'return {','\tfps = 30,','\tclips = {']
for (const [name,{loop,length,marks,keys}] of Object.entries(clips)) {
    const frames=Array.from({length:8},(_,i) => {
        const t=round(length*i/(loop?8:7))
        return {t,p:preview(keys,t)}
    })
    previewClips[name]={loop,length,frames}
    out.push(`\t\t["${name}"] = {`,`\t\t\tloop = ${loop}, length = ${length},`)
    const events=Object.entries(marks).map(([m,t])=>m+' = '+t)
    if (events.length) out.push('\t\t\tmarks = { '+events.join(', ')+' },')
    out.push('\t\t\tkeys = {')
    for (const {t,p} of keys) {
        out.push(`\t\t\t\t{ t = ${t}, p = {`)
        for (const part of names) out.push(`\t\t\t\t\t["${part}"] = { ${p[part].join(', ')} },`)
        out.push('\t\t\t\t} },')
    }
    out.push('\t\t\t},','\t\t},')
}
out.push('\t},','}','')
writeFileSync(here(storage+'PirateCombatClips.lua'),out.join('\n'))
writeFileSync(here('preview.json'),JSON.stringify({fps:30,clips:previewClips})+'\n')
console.log(Object.keys(clips).length,'клипов')

