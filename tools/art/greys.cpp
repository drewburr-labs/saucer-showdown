// The Greys. Three builds share one skeleton: pose() places its joints for a
// reference body, and build() fits them to each Grey. Units here are about a
// Grey's height, not pixels; PX converts.
#include "engine.h"
struct M{V x,y,z;V to(V p)const{return{dot(p,x),dot(p,y),dot(p,z)};}V from(V p)const{return x*p.x+y*p.y+z*p.z;}};
static M rot(F yaw,F pitch,F roll){F a=yaw*.0174533f,b=pitch*.0174533f,c=roll*.0174533f;
 auto R=[&](V p){V q{p.x*cosf(c)-p.y*sinf(c),p.x*sinf(c)+p.y*cosf(c),p.z};q={q.x,q.y*cosf(b)-q.z*sinf(b),q.y*sinf(b)+q.z*cosf(b)};return V{q.x*cosf(a)+q.z*sinf(a),q.y,-q.x*sinf(a)+q.z*cosf(a)};};return{R({1,0,0}),R({0,1,0}),R({0,0,1})};}
struct Look{V cr,cc,jr,jc,er,ec;F etilt,eyaw;int mark;F headS;V ch,pv,be,bc;F tl,l1,l2,a1,a2,sw,ar,lr,hs,fs,stoop,nl;};// skull, jaw, eyes; chest, hips, belly; lengths and thicknesses
struct Limb{V a,b,c;};
struct Hand{V o;M f;F curl,spread;};
struct Pose{V pelvis;M mp;V chest;M mc;V neck;M mh;Limb arm[2],leg[2];M foot[2];Hand hand[2];F mouth;V gunO,gunD;V cp,cn,bp,bn;};
static Look L;static Pose P;
enum{SKIN,SUIT,EYEM,BOOT,TRIM,GLOW,SOLE,GOLD,FIN,STEEL,TIP};static bool WAR=false,KIT=false;// armed; and just the armour, for when it drops onto a Grey
static F headSDF(V p,F*eye){V h=P.mh.to(p-P.neck)*(1/L.headS);F d=ell(h-L.cc,L.cr);d=smin(d,ell(h-L.jc,L.jr),.26f);
 V s=h;s.x=fabsf(s.x);d=smin(d,len(s-V(.13f,.145f,.13f))-.085f,.14f);
 // eyes in their sockets
 static thread_local F ct,st,cy,sy;static thread_local F kt=1e9f,ky=1e9f;if(kt!=L.etilt||ky!=L.eyaw){kt=L.etilt;ky=L.eyaw;ct=cosf(kt*.01745f);st=sinf(kt*.01745f);cy=cosf(ky*.01745f);sy=sinf(ky*.01745f);}
 V q=s-L.ec;q={q.x*cy-q.z*sy,q.y,q.x*sy+q.z*cy};q={q.x*ct+q.y*st,-q.x*st+q.y*ct,q.z};
 // almond: pinch toward both ends
 F pinch=1+.55f*cl(fabsf(q.x)/L.er.x,0,1.3f)*cl(fabsf(q.x)/L.er.x,0,1.3f);V qa{q.x,q.y*pinch,q.z};
 F e=ell(qa,L.er)*.7f;
 d=smin(d,ell(q+V(0,0,.03f),L.er+V(.030f,.030f,.008f)),.055f);
 d=smax(d,-(e-.006f),.018f);
 if(eye)*eye=e*L.headS;
 // mouth
 F mz=L.jc.z+L.jr.z-.022f;F mx=s.x/.070f;F my=.052f+P.mouth*mx*mx;V mm{max(s.x-.062f,0.f),h.y-my,cl(fabsf(h.z-mz)-.05f,0,9)};d=smax(d,-(len(mm)-.0085f)*.8f,.02f);
 return d*L.headS;}
static F handSDF(V p,const Hand&H,int side){V h=H.f.to(p-H.o)*(1/L.hs);h.x*=side?1:-1;F B=len(h-V(0,.09f,0));if(B>.34f)return(B-.22f)*L.hs;
 F d=smin(cap(h,V(0,-.05f,0),V(0,.01f,0),.023f,.027f),ell(h-V(.002f,.050f,.002f),V(.047f,.050f,.024f)),.03f);
 for(int i=-1;i<=1;i++){F a=i*H.spread;F c0=H.curl*.5f,c1=H.curl*1.25f,c2=H.curl*1.9f;F q=i==0?1.f:i<0?.93f:.86f;V b{i*.031f,.090f-(i?.010f:0),.002f};
  auto D3=[&](F c){return V(sinf(a)*cosf(c),cosf(a)*cosf(c),-sinf(c));};V m=b+D3(c0)*(.046f*q),e=m+D3(c1)*(.034f*q),f=e+D3(c2)*(.034f*q);
  F g=min(min(cap(h,b,m,.0200f,.0185f),cap(h,m,e,.0185f,.0180f)),cap(h,e,f,.0180f,.0175f));
  g=smin(g,len(h-m-V(0,0,.003f))-.0152f,.008f);g=smin(g,len(h-b-V(0,0,.006f))-.0175f,.012f);d=smin(d,g,.010f);}
 V t0{-.026f,.018f,-.004f},t1{-.066f,.052f,-.018f},t2{-.080f,.100f,-.030f};if(H.curl>.9f){t1={-.045f,.05f,-.045f};t2={-.008f,.075f,-.066f};}
 F t=min(cap(h,t0,t1,.0205f,.0185f),cap(h,t1,t2,.0185f,.0180f));t=smin(t,len(h-t1)-.0160f,.008f);d=smin(d,t,.016f);return d*L.hs;}
static F torsoSDF(V p){V c=P.mc.to(p-P.chest),h=P.mp.to(p-P.pelvis);F d=ell(c-V(0,.01f,0),L.ch);d=smin(d,ell(h,L.pv),.13f);return smin(d,ell(h-L.bc,L.be),.09f);}
// a limb segment whose radius follows a profile r0 -> r1 (at tm) -> r2
static F seg(V p,V a,V b,F r0,F r1,F tm,F r2){V d=b-a,q=p-a;F h=cl(dot(q,d)/dot(d,d));F r=h<tm?r0+(r1-r0)*ss(0,1,h/tm):r1+(r2-r1)*ss(0,1,(h-tm)/(1-tm));return(len(q-d*h)-r)*.93f;}
static F armSDF(V p,const Limb&A,F r){F u=seg(p,A.a,A.b,.050f*r,.047f*r,.22f,.0315f*r),f=seg(p,A.b,A.c,.0315f*r,.043f*r,.30f,.026f*r);
 V bk=nrm(A.b-(A.a+A.c)*.5f);F d=smin(u,f,.012f);d=smin(d,len(p-(A.b+bk*(.006f*r)))-.0275f*r,.022f);return d;}
static F legSDF(V p,const Limb&G,F r){F a=seg(p,G.a,G.b,.080f*r,.076f*r,.3f,.050f*r),b=seg(p,G.b,G.c,.050f*r,.057f*r,.32f,.043f*r);V fr=nrm(G.b-(G.a+G.c)*.5f+V(0,0,.02f));F d=smin(a,b,.018f);d=smin(d,len(p-(G.b+fr*(.012f*r)))-.043f*r,.02f);return d;}
static F suitSDF(V p){V c=P.mc.to(p-P.chest);F d=torsoSDF(p);d=smin(d,cap(c,V(0,L.ch.y*.55f,-.012f),V(0,L.ch.y+.045f,.0f),.070f,.052f),.07f);
 for(int i=0;i<2;i++){V in=P.chest+P.mc.from(V((i?1:-1)*L.sw*.45f,L.ch.y*.50f,-.008f));d=smin(d,cap(p,in,P.arm[i].a,.052f,.046f*L.ar),.05f);d=smin(d,armSDF(p,P.arm[i],L.ar),.022f);d=smin(d,legSDF(p,P.leg[i],L.lr),.045f);}
 return d;}
static Hit shape(V p){Hit r{1e9f,0};
 F bb=len(p-V(0,1.05f,0))-1.45f;if(bb>.3f){U(bb,SUIT);return r;}
 F e;V hc=P.neck+P.mh.from(V(0,.3f,0)*L.headS);F hb=len(p-hc)-.56f*L.headS;
 if(KIT){}else if(hb<.12f){F h=headSDF(p,&e);U(h,SKIN);U(e,EYEM);}else U(hb,SKIN);
 if(WAR){// open-faced helmet: a gold shell with the face cut out, a rim in team colour, a crest
  if(hb<.25f){V q=P.mh.to(p-P.neck)*(1/L.headS);F brow=L.ec.y+L.er.y+.035f;F s1=ell(q-L.cc,L.cr+V(.050f,.050f,.050f));F low=max(.10f-q.y,-(ell(q-L.cc,L.cr)));F face=smax(-(q.z+.02f),q.y-brow,.05f);
   F sh=smax(smax(s1,-face,.02f),low,.02f);U(sh*.8f*L.headS,GOLD);F rim=smax(ell(q-L.cc,L.cr+V(.072f,.072f,.072f)),max(fabsf(face)-.020f,low),.016f);U(rim*.8f*L.headS,FIN);
   F cr=smax(ell(q-L.cc-V(0,.02f,-.03f),L.cr+V(0,.135f,.10f)),max(fabsf(q.x)-.030f,brow+.03f-q.y),.02f);U(cr*.75f*L.headS,FIN);
   V ear=q;ear.x=fabsf(ear.x)-L.cr.x*.98f;U((max(len(V(ear.y-L.ec.y-.02f,ear.z+.05f,0))-.075f,fabsf(ear.x)-.055f))*.8f*L.headS,STEEL);}
  V c=P.mc.to(p-P.chest);F ts0=torsoSDF(p);F pl=smax(ts0-.024f,max(-.045f-c.y,c.y-L.ch.y*.86f),.016f);U(pl,GOLD);
  {V b=c-V(0,.02f,-(L.ch.z+.075f));V a(fabsf(b.x)-.062f,b.y,b.z);U(cap(a,V(0,.055f,0),V(0,-.055f,0),.046f,.046f),STEEL);U(cap(a,V(0,-.085f,0),V(0,-.115f,0),.026f,.038f),BOOT);U(len(V(max(fabsf(a.y-.01f)-.012f,0.f),len(V(a.x,a.z,0))-.047f,0))-.006f,FIN);}
  for(int i=0;i<2;i++){const Limb&A=P.arm[i];V ou=nrm(P.mc.from(V(i?1:-1,.9f,0))),q=p-(A.a+ou*.006f);F R=.070f*(.6f+.4f*L.ar);U(smax(len(q)-R,-dot(q,ou)-.012f,.012f),GOLD);}
  if(!KIT){V f=nrm(P.gunD),u=nrm(V(0,1,0)-f*f.y),x=cross(u,f);V g=P.gunO;V q=p-g;q=V(dot(q,x),dot(q,u),dot(q,f))*(1/1.55f);auto g_=r;r.d=1e9f;
   F b=cap(q,V(0,.035f,-.075f),V(0,.035f,.155f),.046f,.036f);U(b,STEEL);U(cap(q,V(0,-.01f,-.03f),V(0,-.075f,-.055f),.022f,.024f),BOOT);U(max(len(V(q.x,q.y-.035f,0))-.052f,fabsf(q.z-.05f)-.020f),FIN);
   U(smax(len(V(q.x,q.y-.035f,0))-.028f,fabsf(q.z-.215f)-.045f,.01f),TIP);U(max(fabsf(q.x)-.012f,len(V(0,q.y-.075f,(q.z+.03f)*.6f))-.038f),FIN);r.d*=1.55f;if(g_.d<r.d)r=g_;}
 }
 if(KIT)return r;
 V nb=P.chest+P.mc.from(V(0,L.ch.y,-.005f));U(cap(p,nb,P.neck+P.mh.from(V(0,.06f,0)),.056f,.050f),SKIN);
 F su=suitSDF(p);V h=P.mp.to(p-P.pelvis);F ts=torsoSDF(p);
 // belt
 F bt=fabsf(h.y-.085f)-.020f;F belt=smax(ts-.013f,bt,.012f);U(belt,BOOT);
 {V bq=p-P.bp;V z=P.bn,x=nrm(cross(V(0,1,0),z)),y=cross(z,x);V b{dot(bq,x),dot(bq,y),dot(bq,z)-.012f};F bk=len(V(max(fabsf(b.x)-.026f,0.f),max(fabsf(b.y)-.015f,0.f),max(fabsf(b.z)-.008f,0.f)))-.008f;U(bk,TRIM);}
 U(su,SUIT);
 {V ax=nrm(P.neck-nb+P.mc.y*.05f);V q=p-(nb+ax*.026f);F a=dot(q,ax);F t=len(V(len(q-ax*a)-.060f,a*.75f,0))-.0165f;U(t,BOOT);U(len(V(len(q-ax*(a-0.f))-.066f,a-.012f,0))-.0065f,TRIM);}
 // chest light
{V bq=p-P.cp;V z=P.cn,x=nrm(cross(V(0,1,0),z)),y=cross(z,x);V q{dot(bq,x),dot(bq,y),dot(bq,z)};F a=len(V(q.x,q.y,0));if(WAR)q.z-=.024f;U(ell(q,V(.042f,.042f,.016f)),GLOW);}
 for(int i=0;i<2;i++){const Limb&A=P.arm[i];F R=L.ar;V fa=A.c-A.b;F Lf=len(fa);fa=fa*(1/Lf);V q=p-A.b;F ax=dot(q,fa);F ra=len(q-fa*ax);
  {F b=smax(fabsf(ax-Lf*.88f)-.024f,ra-.045f*R,.012f);U(b,TRIM);}
  U(handSDF(p,P.hand[i],i),SKIN);
  const Limb&G=P.leg[i];V f=P.foot[i].to(p-G.c)*(1/L.fs);// ankle at origin, sole at y=-.105
  F b=cap(p,G.c+nrm(G.b-G.c)*.055f,P.foot[i].from(V(0,-.03f,0)*L.fs)+G.c,.056f*L.fs,.062f*L.fs)*(1/L.fs);b=smin(b,ell(f-V(0,-.052f,.070f),V(.070f,.054f,.110f)),.06f);b=smin(b,ell(f-V(0,-.055f,-.02f),V(.066f,.055f,.07f)),.04f);b=smax(b,-(f.y+.088f),.012f);U(b*L.fs,BOOT);
  V sq=f-V(0,-.092f,.045f);F so=smax(ell(V(sq.x,0,sq.z),V(.076f,1,.142f)),fabsf(sq.y)-.013f,.012f);U(so*.9f*L.fs,SOLE);
  V sd=nrm(G.b-G.c);V cq=p-(G.c+sd*.066f);F cx=dot(cq,sd);F cf=smax(fabsf(cx)-.011f,len(cq-sd*cx)-.063f*L.fs,.010f);U(cf,BOOT);}
 return r;}
static V normal(V p){F e=.0009f;return nrm(V(shape(p+V(e,0,0)).d-shape(p-V(e,0,0)).d,shape(p+V(0,e,0)).d-shape(p-V(0,e,0)).d,shape(p+V(0,0,e)).d-shape(p-V(0,0,e)).d));}
static V eyeN(V p){auto E=[&](V q){F e;headSDF(q,&e);return e;};F e=.0012f;return nrm(V(E(p+V(e,0,0))-E(p-V(e,0,0)),E(p+V(0,e,0))-E(p-V(0,e,0)),E(p+V(0,0,e))-E(p-V(0,0,e))));}
static bool hits(V o,V d,F tm,F&t,int&m){for(int i=0;i<150&&t<tm;i++){Hit h=shape(o+d*t);if(h.d<.0005f+t*.00012f){m=h.m;return true;}t+=h.d*.82f;}return false;}
static Limb ik(V a,V t,F l1,F l2,V pole){V d=t-a;F D=len(d);F m=(l1+l2)*.998f;if(D>m){t=a+d*(m/D);d=t-a;D=m;}F x=(l1*l1-l2*l2+D*D)/(2*D),h=sqrtf(max(l1*l1-x*x,0.f));V u=nrm(d);V w=nrm(pole-u*dot(pole,u));return{a,a+u*x+w*h,t};}
static M frame(V y,V zhint){y=nrm(y);V x=nrm(cross(y,zhint));return{x,y,cross(x,y)};}
static void look(int i){// 0 small and slight, 1 heavy, 2 tall and stooped
 L={V(.385f,.335f,.365f),V(0,.385f,-.035f),V(.175f,.165f,.195f),V(0,.13f,.075f),V(.166f,.124f,.086f),V(.185f,.245f,.226f),23,31,0,1};
 L.ch=V(.122f,.120f,.100f);L.pv=V(.118f,.092f,.100f);L.be=V(.10f,.09f,.09f);L.bc=V(0,.09f,.005f);L.tl=.70f;L.l1=.128f;L.l2=.125f;L.a1=.150f;L.a2=.150f;L.sw=.122f;L.ar=1.06f;L.lr=1.0f;L.hs=1.12f;L.fs=1.02f;L.stoop=3;L.nl=.0f;
 if(i==1){L.cr=V(.440f,.285f,.35f);L.cc=V(0,.335f,-.03f);L.jr=V(.235f,.160f,.21f);L.er=V(.146f,.140f,.096f);L.ec=V(.210f,.25f,.222f);L.etilt=8;L.mark=1;
  L.ch=V(.175f,.135f,.140f);L.pv=V(.165f,.105f,.140f);L.be=V(.188f,.135f,.170f);L.bc=V(0,.095f,.02f);L.tl=.78f;L.l1=.112f;L.l2=.112f;L.a1=.150f;L.a2=.155f;L.sw=.180f;L.ar=1.35f;L.lr=1.22f;L.hs=1.30f;L.fs=1.18f;L.headS=.97f;}
 if(i==2){L.cr=V(.315f,.385f,.33f);L.cc=V(0,.425f,-.045f);L.jr=V(.150f,.185f,.18f);L.er=V(.160f,.106f,.080f);L.ec=V(.155f,.265f,.215f);L.etilt=33;
  L.ch=V(.112f,.135f,.092f);L.pv=V(.100f,.092f,.088f);L.be=V(.085f,.10f,.08f);L.bc=V(0,.10f,.0f);L.tl=.90f;L.l1=.165f;L.l2=.160f;L.a1=.185f;L.a2=.185f;L.sw=.120f;L.ar=.96f;L.lr=.90f;L.fs=1.02f;L.stoop=9;L.nl=.03f;L.headS=.93f;}}

// Where everything goes, on the reference body. [0] is the Grey's right side.
struct Q{V pel=V(-.022f,.597f,0);F lean=0,tw=4,pr=3.5f,cr=-3,hy=6,hp=-2,hr=3,mouth=.027f,reach=1;V ft[2]={V(-.115f,.105f,0),V(.15f,.105f,.055f)},wr[2]={V(-.315f,.60f,.05f),V(.315f,.60f,.05f)},ep[2]={V(-.7f,-.2f,-1),V(.7f,-.2f,-1)},hd[2]={V(-.05f,-1,.12f),V(.05f,-1,.12f)},hz[2]={V(-1,0,.35f),V(1,0,.35f)};F fp[2]={0,0},fy[2]={-14,26},cu[2]={.42f,.34f},sp[2]={.19f,.19f};};
static Q blend(const Q&a,const Q&b,F t){Q r=a;const F*x=(const F*)&a,*y=(const F*)&b;F*z=(F*)&r;for(size_t i=0;i<sizeof(Q)/sizeof(F);i++)z[i]=x[i]+(y[i]-x[i])*t;return r;}
static Q idle(F ph){Q q;F s=.5f-.5f*cosf(ph);q.pel.y-=.012f*s;q.hp+=1.5f*s;q.cr+=.6f*s;for(int i=0;i<2;i++)q.wr[i].y-=.010f*s;return q;}
static Q run(F ph){Q q;q.pel=V(0,.575f+.02f*fabsf(cosf(ph)),0);q.lean=13;q.tw=sinf(ph)*12;q.pr=q.cr=q.hy=q.hr=0;q.hp=-9;q.reach=0;for(int i=0;i<2;i++){F k=i?1:-1,a=ph+(i?3.14159f:0),sw=sinf(a),up=max(cosf(a),0.f);
  q.ft[i]=V(k*.075f,.105f+.17f*up+.05f*max(-sw,0.f),.25f*sw-.04f);q.fp[i]=sw<0?38*-sw+18*up:-14*sw;q.fy[i]=k*3;F as=-sw,t=ss(-.35f,.35f,as);q.wr[i]=V(k*(.235f-.05f*max(as,0.f)),.76f+.10f*max(as,0.f),.03f+.235f*as);q.ep[i]=V(k*.45f,-.4f,-1);q.hd[i]=mix(V(0,-.8f,.35f),V(-k*.25f,.35f,1),t);q.hz[i]=V(k,0,0);q.cu[i]=1.35f;q.sp[i]=.06f;}return q;}
static void arms_up(Q&q,F dy,F x,F curl){for(int i=0;i<2;i++){F k=i?1:-1;q.wr[i]=V(k*x,1.15f+dy,.05f);q.ep[i]=V(k*.6f,-.8f,-.2f);q.hd[i]=V(k*.3f,1,.05f);q.hz[i]=V(0,.1f,-1);q.cu[i]=curl;q.sp[i]=.3f;}}
static Q rise(){Q q;q.pel=V(0,.72f,0);q.lean=4;q.tw=q.pr=q.cr=q.hy=q.hr=0;q.hp=-10;q.ft[0]=V(-.12f,.20f,-.17f);q.fp[0]=40;q.ft[1]=V(.12f,.36f,.13f);q.fp[1]=12;q.fy[1]=14;arms_up(q,-.02f,.435f,.12f);q.wr[1].y+=.06f;return q;}
static Q fall(){Q q=rise();q.lean=-3;q.hp=6;q.ft[0]=V(-.14f,.22f,-.05f);q.fp[0]=24;q.ft[1]=V(.14f,.26f,.09f);q.fp[1]=6;arms_up(q,.06f,.46f,.05f);q.mouth=-.012f;return q;}
static Q wide(){Q q;arms_up(q,-.10f,.50f,.05f);q.hp=-6;q.ft[0].x=-.15f;return q;}
static Q wave(F ph){Q q;q.cr=-4;q.hr=-7;q.hp=-3;F s=sinf(ph);q.wr[1]=V(.46f+.035f*s,1.13f,.12f);q.ep[1]=V(.6f,-1,-.2f);q.hd[1]=V(.22f+.38f*s,1,.05f);q.hz[1]=V(0,0,-1);q.cu[1]=.08f;q.sp[1]=.32f;return q;}
static void hold(Q&q){for(int i=0;i<2;i++){F k=i?1:-1;q.wr[i]=V(k*.47f,1.27f,.03f);q.ep[i]=V(k,-.35f,-.1f);q.hd[i]=V(-k*.05f,1,0);q.hz[i]=V(0,0,-1);q.cu[i]=.2f;q.sp[i]=.25f;}q.mouth=.004f;}
static Q lift(){Q q;hold(q);q.ft[0].x=-.15f;q.pel.x=0;q.pr=q.cr=0;q.hp=2;return q;}
static Q lift_run(F ph){Q q=run(ph);hold(q);q.lean=5;q.tw*=.4f;q.hp=0;q.reach=1;return q;}

static void aim(Q&q,F dy=0){F z=L.be.z>.12f?.10f:0;q.wr[0]=V(-.05f,.775f+dy,.215f+z);q.wr[1]=V(.075f,.79f+dy,.36f+z);q.ep[0]=V(-.9f,-.5f,-.4f);q.ep[1]=V(.7f,-.8f,.1f);for(int i=0;i<2;i++){q.hd[i]=V(i?-.45f:.25f,.15f,1);q.hz[i]=V(i?1:-1,.2f,0);q.cu[i]=1.25f;q.sp[i]=.05f;}q.reach=0;q.mouth=-.010f;q.tw=0;}
static Q gun_stand(){Q q;q.ft[0]=V(-.15f,.105f,-.06f);q.ft[1]=V(.13f,.105f,.10f);q.fy[0]=-20;q.fy[1]=8;q.pr=q.cr=q.hr=q.hy=0;q.pel=V(0,.585f,0);aim(q);return q;}
static Q gun_run(F ph){Q q=run(ph);aim(q);q.lean=9;return q;}
static Q hover(){Q q=rise();aim(q,.0f);q.lean=8;q.ft[0]=V(-.10f,.27f,-.14f);q.fp[0]=48;q.ft[1]=V(.10f,.34f,.02f);q.fp[1]=30;return q;}
static void build(Q q){P=Pose();P.mouth=q.mouth;F lz=(L.l1+L.l2)/.48f,az=(L.a1+L.a2)/.44f,an=.105f*L.fs;V p0=q.pel,pel(p0.x*lz,an+(p0.y-.105f)*lz,0);F lean=q.lean+L.stoop;
 P.pelvis=pel;P.mp=rot(0,lean*.3f,q.pr);P.mc=rot(q.tw,lean,q.cr);P.chest=pel+P.mp.from(V(0,.12f*L.tl,0))+P.mc.from(V(0,.155f*L.tl,0));P.neck=P.chest+P.mc.from(V(0,L.ch.y+.035f+L.nl,.01f+L.nl*.35f));P.mh=rot(q.hy+q.tw*.2f,q.lean*.35f+L.stoop*.12f+q.hp,q.hr);
 for(int i=0;i<2;i++){F k=i?1:-1;V sh=P.chest+P.mc.from(V(k*L.sw,L.ch.y*.52f,-.008f)),rs(k*.150f+p0.x,.975f+(p0.y-.597f),0),off=(q.wr[i]-rs)*az;if(q.reach>0)off.x+=k*max(0.f,L.be.x-L.sw+.035f)*ss(.95f,.75f,q.wr[i].y);// hands hang clear of the belly
  P.arm[i]=ik(sh,sh+off,L.a1,L.a2,q.ep[i]);P.hand[i]={P.arm[i].c+nrm(q.hd[i])*(.026f*L.hs),frame(q.hd[i],q.hz[i]),q.cu[i],q.sp[i]};
  V hip=pel+P.mp.from(V(k*L.pv.x*.60f,-.030f,0)),ff(q.ft[i].x*(L.pv.x/.126f*.6f+.4f)*(.6f+.4f*lz),an+(q.ft[i].y-.105f)*lz,q.ft[i].z*lz);{F t=sinf(q.fp[i]*.01745f);ff.y+=(t>0?.135f*t:-.055f*t)*L.fs;}/* a tilted boot pivots on its toe or heel */P.leg[i]=ik(hip,ff,L.l1,L.l2,V(k*.12f,0,1));P.foot[i]=rot(q.fy[i],q.fp[i],0);}
 auto surf=[&](V o,V d,V&pt,V&nn){F t=0;for(int i=0;i<60;i++)t+=torsoSDF(o+d*t)*.8f;pt=o+d*t;F e=.002f;nn=nrm(V(torsoSDF(pt+V(e,0,0))-torsoSDF(pt-V(e,0,0)),torsoSDF(pt+V(0,e,0))-torsoSDF(pt-V(0,e,0)),torsoSDF(pt+V(0,0,e))-torsoSDF(pt-V(0,0,e))));};
 P.gunD=V(P.mc.z.x,.03f,P.mc.z.z);P.gunO=(P.hand[0].o*.75f+P.hand[1].o*.25f)+V(0,.050f*L.hs,0)+P.mc.z*.03f;
 surf(P.chest+P.mc.from(V(0,L.ch.y*.25f,.5f)),P.mc.z*-1.f,P.cp,P.cn);surf(P.pelvis+P.mp.from(V(0,.085f,.6f)),P.mp.z*-1.f,P.bp,P.bn);}

static const F PX=.035f;static int FW=46,FH=54;// a frame, in pixels; its feet stand 2 above the bottom, in the middle
static Img draw(int lk,int team,F yawd,F ppu){const int A=3;int W=lroundf(FW*ppu),H=lroundf(FH*ppu),w=W*A,h=H*A;F yaw=yawd*.01745f,cyy=(FH*.5f-2)*PX;
 V T=team==2?hexc(0xaab8e6):team?hexc(0x5fd35f):hexc(0xa66bff),Tl=mix(T,V(1),.42f),Td=T*.55f,Tdd=T*.36f,INK=hexc(0x140f26);
 V sk[3][3]={{hexc(0xe3e9f2),hexc(0xaab5c6),hexc(0x76819a)},{hexc(0xf0eaee),hexc(0xbfb5c1),hexc(0x877c91)},{hexc(0xc6d2e0),hexc(0x8b9bb1),hexc(0x5a6881)}};
 V tgt(0,cyy,0),cd=nrm(V(sinf(yaw),.05f,cosf(yaw)));V cam=tgt+cd*30.f,fw=cd*-1.f,ri=nrm(cross(fw,V(0,1,0))),up=cross(ri,fw);
 V Lg=nrm(ri*(SIDE*.50f)+up*.80f+cd*.62f);V ELT=nrm(ri*(SIDE*.10f)+up*.42f+cd*.86f);
 F sc=FH*PX/h;struct G{int m;F z;V n,p;};vector<G>g(w*h);vector<V>col(w*h);
 #pragma omp parallel for schedule(dynamic,8)
 for(int y=0;y<h;y++)for(int x=0;x<w;x++){G&q=g[y*w+x];q.m=-1;q.z=99;V o=cam+ri*((x+.5f-w*.5f)*sc)+up*((h*.5f-y-.5f)*sc);F t=28.2f;int m;if(!hits(o,fw,31.8f,t,m))continue;q.m=m;q.z=t;q.p=o+fw*t;q.n=m==EYEM?eyeN(q.p):normal(q.p);
  V n=q.n;F d=dot(n,Lg);F tt=.02f;int mm;V so=q.p+n*.012f;bool sh=d>0&&hits(so,Lg,.9f,tt,mm)&&mm!=m;V k;
  if(m==SKIN){V hh=P.mh.to(q.p-P.neck)*(1/L.headS);bool hd=len(q.p-(P.neck+P.mh.from(V(0,.3f,0)*L.headS)))<.62f*L.headS;
   if(hd){F u=cl(len(V((dot(n,ri)-SIDE*.32f),(dot(n,up)-.42f),0))/1.45f);k=u<.72f?mix(sk[lk][0],sk[lk][1],u/.72f):mix(sk[lk][1],sk[lk][2],(u-.72f)/.28f);
    if(L.mark==1){V sp[4]={{.12f,.50f,.24f},{.215f,.475f,.21f},{.05f,.545f,.2f},{.285f,.42f,.19f}};F rr[4]={.036f,.028f,.024f,.020f};for(int i=0;i<4;i++){V a=V(-hh.x,hh.y,hh.z)-sp[i];if(len(V(a.x,a.y,a.z*.3f))<rr[i])k=mix(k,sk[lk][2],.75f);}}
    V sx=hh;F mz=L.jc.z+L.jr.z-.022f;F mx=sx.x/.070f;if(fabsf(sx.x)<.064f&&fabsf(sx.y-(.052f+P.mouth*mx*mx))<.0095f&&sx.z>mz-.12f)k=sk[lk][2]*.72f;
   }else k=d<-.05f||sh?sk[lk][2]:mix(sk[lk][1],sk[lk][0],cl(d*1.1f));}
  else if(m==SUIT){V hp=P.mp.to(q.p-P.pelvis);F da=1e9f;for(int i=0;i<2;i++)da=min(da,min(cap(q.p,P.arm[i].a+(P.arm[i].b-P.arm[i].a)*.3f,P.arm[i].b,0,0),cap(q.p,P.arm[i].b,P.arm[i].c,0,0)));bool tr=da>.062f*L.ar&&hp.y<.075f;
   if(tr)k=(d<.12f||sh)?Tdd:mix(Td,T,.12f+.18f*cl(d));else k=(d<.10f||sh)?Td:mix(T,Tl,cl((d-.10f)*1.05f));}
  else if(m==EYEM){k=hexc(0x0b0814);V rf=n*(2*dot(n,cd))-cd;if(dot(rf,ELT)>.955f)k=V(.96f);}
  else if(m==BOOT)k=d<.15f||sh?hexc(0x2b2740):hexc(0x4a4568);
  else if(m==SOLE)k=hexc(0x8d86b4);
  else if(m==TRIM)k=d<.05f||sh?hexc(0xb9ab72):hexc(0xfff6a8);
  else if(m==GOLD)k=d<.10f||sh?hexc(0xb8790f):mix(hexc(0xffc42e),hexc(0xfff0a0),cl((d-.1f)*1.15f));
  else if(m==FIN)k=d<.08f||sh?Td:mix(T,Tl,cl(d*.9f));
  else if(m==STEEL)k=d<.08f||sh?hexc(0x5f688a):mix(hexc(0xa9b2ce),hexc(0xeef2ff),cl(d*1.05f));
  else if(m==TIP)k=hexc(0xffcc33);
  else k=hexc(0xfffbe0);
  col[y*w+x]=k;}
 // ink: a heavy line round the figure and wherever one part passes in front of another, a finer one between materials
 F u=ppu*A;auto off=[&](int x,int y){return x<0||y<0||x>=w||y>=h||g[y*w+x].m<0;};
 auto slope=[&](V n,int i,int j){F nz=max(dot(n,cd),.12f);F dx=i*sc,dy=-j*sc;return min(fabsf(dot(n,ri)*dx+dot(n,up)*dy)/nz*1.5f,.6f);};
 int R1=max(1,(int)(u*1.05f)),R2=max(1,(int)(u*.30f)),R3=max(1,(int)(u*.72f));vector<unsigned char>I(W*H*4);vector<V>o2(w*h);vector<F>al(w*h);
 #pragma omp parallel for schedule(dynamic,8)
 for(int y=0;y<h;y++)for(int x=0;x<w;x++){const G&q=g[y*w+x];bool ink=false;for(int j=-R1;j<=R1&&!ink;j++)for(int i=-R1;i<=R1;i++){int X=x+i,Y=y+j;if(X<0||Y<0||X>=w||Y>=h)continue;int dd=i*i+j*j;if(dd>R1*R1)continue;const G&e=g[Y*w+X];
   if(e.m<0)continue;if(q.m<0){ink=true;break;}
   if(dd<=R3*R3&&q.z-e.z>.040f+slope(q.n,i,j)&&!(q.m==EYEM&&e.m==SKIN)&&!(q.m==SKIN&&e.m==EYEM)){ink=true;break;}
   if(dd<=R2*R2&&e.m!=q.m&&q.m!=EYEM&&e.m!=EYEM){ink=true;break;}}
  o2[y*w+x]=ink?INK:!KIT&&q.m>=0?moonrim(col[y*w+x],x,y,u,off):col[y*w+x];al[y*w+x]=ink||q.m>=0?1:0;}
 for(int y=0;y<H;y++)for(int x=0;x<W;x++){V a(0);F s=0;for(int j=0;j<A;j++)for(int i=0;i<A;i++){int k=(y*A+j)*w+x*A+i;a=a+o2[k]*al[k];s+=al[k];}if(s>0)a=a*(1/s);unsigned char*o=&I[(y*W+x)*4];o[0]=255*cl(a.x);o[1]=255*cl(a.y);o[2]=255*cl(a.z);o[3]=255*s/(A*A);}
 return {W,H,I};}
int main(int,char**v){string o=string(v[1])+"/";const F T=6.28318f;
 {vector<Img>f;for(int k=0;k<3;k++){look(k);build(idle(0));f.push_back(draw(k,2,-10,6));}sheet(o+"neutral.png",f,3);}// on neither side, for the lobby
 for(F side:{1.f,-1.f})for(int k=0;k<3;k++)for(int t=0;t<2;t++){SIDE=side;look(k);vector<Img>f;auto add=[&](Q q,F yaw,F ppu=4){build(q);f.push_back(draw(k,t,yaw,ppu));};string n=o+"grey"+to_string(k);
  // The order is GREY's in scripts/view/art.gd.
  for(int i=0;i<6;i++)add(idle(i*T/6),-28);for(int i=0;i<10;i++)add(run(i*T/10),-50);
  add(rise(),-34);add(fall(),-34);add(blend(idle(0),rise(),.5f),-31);add(blend(idle(0),lift(),.35f),-26);add(blend(idle(0),lift(),.7f),-23);add(lift(),-22);
  for(int i=0;i<10;i++)add(lift_run(i*T/10),-32);add(wide(),-24);for(int i=0;i<6;i++)add(wave(i*T/6),-24);
  sheet(n+"_"+to_string(t)+flip()+".png",f,10);
  // and big, for the lobby: standing, then waving
  f.clear();add(idle(0),-28,8);for(int i=0;i<6;i++)add(wave(i*T/6),-24,8);sheet(n+"_big_"+to_string(t)+flip()+".png",f,7);
  // Armed (WARRIOR in art.gd): breathing, running, hovering, falling. Then just the armour.
  FW=56;FH=60;WAR=true;f.clear();n=o+"warrior"+to_string(k);for(int i=0;i<6;i++){Q q=gun_stand(),b=idle(i*T/6);q.pel.y+=b.pel.y-.597f;add(q,-42);}for(int i=0;i<10;i++)add(gun_run(i*T/10),-52);
  add(hover(),-52);{Q q=fall();aim(q);add(q,-48);}sheet(n+"_"+to_string(t)+flip()+".png",f,6);
  KIT=true;f.clear();add(wide(),-24);sheet(o+"armour"+to_string(k)+"_"+to_string(t)+flip()+".png",f,1);WAR=KIT=false;FW=46;FH=54;}}
