// общее состояние макета защиты: люди, пушки, посты, катера
const P={anya:['Аня',3],jo:['Джо',2],storm:['Шторм',4],otto:['Отто',2],ruta:['Рута',3],leo:['Лео',3],volt:['Вольт',4],kira:['Кира',2],marina:['Марина',2],person:['Том',1]};
const G={Cannon:['Бульдог','ядром по одному катеру'],IceCannon:['Пингвин','замедляет катер'],Ballista:['Китобой','тянет катер к себе'],Deffender:['Ёж','сбивает снаряды'],Mortar:['Жаба','бьёт по площади'],Pulemet_lvl_1:['Трещотка','очередь по экипажу'],Pulemet_lvl_2:['Кофемолка','длинная очередь'],MagmaCannon:['Горнило','поджигает катер'],Big_Magma_Cannon:['Вулкан','сильный взрыв'],StormBeacon:['Маяк','молния по трём катерам']};
const S={tab:'def',sel:'p3',view:null,cat:'guns',item:'Cannon',log:[],queue:[],
 posts:{p1:{gun:'Cannon',man:'otto',am:18,max:26},p2:{gun:'IceCannon',man:'storm',am:22,max:26},p3:{gun:'Ballista',man:null,am:12,max:20},p4:{gun:'Deffender',man:'ruta',am:30,max:40},p5:{gun:null,man:null,am:0,max:0}},
 boats:{b1:{name:'Патрульный',img:'Patrol',hp:86,drv:'leo',man:'volt',g1:'MagmaCannon',g2:'Pulemet_lvl_1',am:8,max:34,ord:0},b2:{name:'Моторка',img:'OpenBoat',hp:34,drv:'kira',man:'marina',g1:'Cannon',am:15,max:26,ord:0}},
 store:['Mortar','Pulemet_lvl_2'],mats:{part:4,wood:16,rope:5,ing:7}};
const ORD=[['Охранять','ходит вокруг плота'],['За мной','плывёт рядом с тобой'],['Нападать','сам ищет и бьёт пиратов'],['Стоять','ждёт у плота']];
const COST={Cannon:{part:2,wood:8,ing:2},Pulemet_lvl_1:{part:3,wood:6,ing:3},Deffender:{part:4,wood:10,ing:3},Ballista:{part:4,wood:16,rope:8,ing:3},MagmaCannon:{part:4,wood:12,ing:6}},LOCK={Mortar:12,IceCannon:14,Pulemet_lvl_2:18,Big_Magma_Cannon:22};
const MN={part:['Детали','r_hammer'],wood:['Доски','r_wood'],rope:['Верёвка','r_rope'],ing:['Слитки','r_stone']};
const SH={ball:['Ядра','q_cannoni',{ing:2,wood:2}],belt:['Патроны','g_Pulemet_lvl_1',{ing:3}]};
const lack=c=>Object.entries(c).find(([k,n])=>S.mats[k]<n),pay=c=>{for(const k in c)S.mats[k]-=c[k]};
const where=m=>{for(const k in S.posts)if(S.posts[k].man==m)return S.posts[k].gun?'у пушки '+G[S.posts[k].gun][0]:'на плоту';for(const b of Object.values(S.boats))if(b.drv==m||b.man==m)return b.name;return null};
const freeMan=m=>{for(const o of [...Object.values(S.posts),...Object.values(S.boats)]){if(o.man==m)o.man=null;if(o.drv==m)o.drv=null}};
const setMan=(o,f,m)=>{freeMan(m);o[f]=m};
const setGun=(o,f,g)=>{const old=o[f];const i=S.store.indexOf(g);if(i<0)return;S.store.splice(i,1);if(old)S.store.push(old);o[f]=g;if(!o.max){o.max=26;o.am=0}};

// какие снаряды нужны пушке или катеру и у кого их мало
const shellOf=o=>/Pulemet/.test(o.g2||o.gun||o.g1)?'belt':'ball';
const users=s=>[...Object.values(S.posts).filter(o=>o.gun),...Object.values(S.boats)].filter(o=>shellOf(o)==s).sort((a,b)=>a.am/a.max-b.am/b.max);
const nameOf=o=>o.name||G[o.gun][0],low=o=>o.am/o.max<.3;
