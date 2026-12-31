// The cow, the bull, the saucers and their blaster pod.
#include "engine.h"
// `team` is who probed it, or -1: a probed cow is painted and wears an antenna.
static auto cow(F walk,int tuck,int team=-1){Stage S;S.rim=true;S.tilt=V(-6,34,0);S.wx=-30;S.wy=32;S.W=62;S.H=48;
 enum{HIDE,PINK,EYEM,HOOF,HORN,GOLD,TUFT,STRAP,WIRE,BULB};V T=team==1?hexc(0x5fd35f):hexc(0xa66bff);
 S.mats={{hexc(0xffffff),hexc(0xe4e7f0),hexc(0xa3aac2),0},{hexc(0xffc2cb),hexc(0xf598a8),hexc(0xb7607a),0},{0,hexc(0x0b0814),0,NOINK|EYE},{hexc(0x5a4c62),hexc(0x43384c),hexc(0x2a2234),0},{hexc(0xf4ead2),hexc(0xd9c8a4),hexc(0x9a8a72),0},{hexc(0xffe98a),hexc(0xffc93a),hexc(0xb87a18),0},{hexc(0x4a4058),hexc(0x332b40),hexc(0x211b2c),0},{hexc(0xd4574f),hexc(0xb03a3c),hexc(0x6e2230),0},{hexc(0xd9def0),hexc(0x9aa2bf),hexc(0x565d7c),0},{0,mix(T,V(1),.35f),0,FLAT}};
 if(team>=0){S.mats[HIDE]={mix(T,V(1),.45f),mix(T,V(1),.12f),T*.62f,0};S.mats[TUFT]={T*.6f,T*.42f,T*.3f,0};}
 auto map=[=](V p,bool){Hit r{1e9f,0};V s=p;s.z=fabsf(s.z);
  F b=ell(p-V(-4,1.2f,0),V(13.5f,8.6f,8.6f));b=smin(b,ell(p-V(5,2.2f,0),V(8.5f,8.2f,7.8f)),5);b=smin(b,ell(s-V(-12,2.0f,3.2f),V(5.5f,6.4f,5.2f)),4);
  b=smin(b,cap(p,V(8,4,0),V(14.5f,8,0),6.2f,5.2f),4);
  for(int i=0;i<4;i++){F fx=i<2?7.0f:-11.0f,z=(i&1)?4.3f:-4.3f;F sw=tuck?0:sinf(walk+(i==0||i==3?0:3.14159f))*3.2f;F lift=tuck?0:max(0.f,cosf(walk+(i==0||i==3?0:3.14159f)))*(walk==0?0:1.6f);V hip(fx,-2,z),kn(fx+sw*.35f+(i<2?.5f:-.4f),-5.8f+lift*.5f,z),ho(fx+sw,(tuck?-7.2f:-9.6f)+lift,z);if(tuck){kn=V(fx+(i<2?3:-3),-5,z);}
   F l=smin(cap(p,hip,kn,3.7f,2.35f),cap(p,kn,ho,2.35f,2.15f),1.2f);b=smin(b,l,2.2f);V q=p-ho;F h=smax(cap(p,ho+V(.1f,.2f,0),ho+V(.4f,-1.4f,0),2.35f,2.9f),-(q.y+2.0f),.5f);U(h,HOOF);}
  V H(16.5f,9.6f,0);F hd=ell(p-H,V(6.4f,6.6f,6.6f));hd=smin(hd,ell(p-V(19.4f,6.2f,0),V(4.6f,4.4f,5.0f)),3);b=smin(b,hd,1.6f);
  F ear=ell(rotx(s-V(14.2f,12.0f,8.6f),-22),V(1.5f,2.3f,4.2f));b=smin(b,ear,.8f);b=min(b,cap(p,V(-16.6f,6.0f,0),V(-20.2f,2.0f,0),1.15f,.9f));U(b*.92f,HIDE);
  U(ell(s-V(22.4f,4.6f,0),V(4.0f,3.9f,5.6f)),PINK);
  {V n=s-V(25.9f,5.8f,2.3f);U(ell(n,V(.75f,.95f,1.05f)),TUFT);}
  U(ell(rotx(s-V(20.7f,11.0f,3.9f),0),V(1.7f,2.7f,2.0f)),EYEM);
  U(cap(s,V(14.8f,15.2f,3.0f),V(14.6f,18.6f,4.6f),1.45f,.55f),HORN);
  U(cap(p,V(-20.2f,2.0f,0),V(-20.6f,-2.2f,0),1.3f,2.0f),TUFT);
  U(ell(s-V(-6.5f,-6.4f,0),V(3.6f,2.3f,3.2f)),PINK);
  {V q=rotz(p-V(10.8f,5.0f,0),-38);F t=len(V(len(q.y,q.z)-7.2f,q.x,0))-1.05f;U(t,STRAP);}
  {V q=p-V(15.6f,-1.2f,0);F g=smax(ell(q,V(2.3f,2.6f,2.3f)),-(q.y+1.6f),.4f);U(g,GOLD);}
  if(team>=0){U(cap(p,V(15.5f,14.5f,0),V(13.0f,24.0f,0),.75f,.75f),WIRE);U(len(p-V(12.8f,25.6f,0))-2.7f,BULB);}
  return r;};
 auto tint=[=](V p,V n,int m,V c){if(m==HIDE){V s=p;static constexpr V a[]={{-9,6.5f,6},{1.5f,6.5f,7},{-3.5f,-2.5f,8.2f},{17,14.5f,5},{8.5f,-1,6.5f},{-15,-1.5f,5},{-6,8,-6},{14,12,9}};static constexpr F q[]={5.0f,3.4f,3.3f,4.4f,2.6f,3.0f,5,3.6f};F b=9;for(int i=0;i<8;i++)b=min(b,len((s-a[i])*V(.85f,1.05f,.75f))-q[i]);b+=(noise(p*.55f)-.5f)*2.2f;if(b<0)return team>=0?c*.46f:V(c.x*.24f,c.y*.21f,c.z*.29f);}return c;};return scene(S,map,tint);}
static auto bull(F walk,F lean){Stage S;S.rim=true;S.tilt=V(-6,34,0);S.wx=-44;S.wy=40;S.W=96;S.H=64;S.jump=2.2f;S.ink=1.2f;
 enum{HIDE,PINK,EYEM,HOOF,HORN,GOLD,MANE};
 S.mats={{hexc(0xa56a4c),hexc(0x7d4a36),hexc(0x40231f),0},{hexc(0xf0aea2),hexc(0xd48a80),hexc(0x8a4c50),0},{0,hexc(0x0b0814),0,NOINK|EYE},{hexc(0x4a3c4a),hexc(0x352a38),hexc(0x201824),0},{hexc(0xfff6de),hexc(0xe6d2a6),hexc(0xa08458),0},{hexc(0xffe98a),hexc(0xffc93a),hexc(0xb87a18),GLOSS},{hexc(0x5c3428),hexc(0x432420),hexc(0x261416),0}};
 auto map=[=](V p0,bool){Hit r{1e9f,0};V p=p0,s=p;s.z=fabsf(s.z);
  F b=ell(p-V(-9,1,0),V(17,11.5f,11.5f));b=smin(b,ell(p-V(8,4.5f,0),V(14.5f,14.2f,13.2f)),8);b=smin(b,ell(s-V(-18,1,4.5f),V(7.5f,8.8f,7)),5);b=smin(b,ell(p-V(9,13,0),V(9,6.5f,7)),6);
  for(int i=0;i<4;i++){F fx=i<2?12.5f:-18.f,z=(i&1)?6.6f:-6.6f;F ph=walk+(i==0||i==3?0:3.14159f);F sw=sinf(ph)*5,lift=walk==0?0:max(0.f,cosf(ph))*2.6f;V hip(fx,-4,z),kn(fx+sw*.35f+(i<2?.8f:-.8f),-10+lift*.5f,z),ho(fx+sw,-16.2f+lift,z);
   F l=smin(cap(p,hip,kn,i<2?6.6f:6.2f,3.3f),cap(p,kn,ho,3.3f,2.9f),1.6f);b=smin(b,l,3.5f);V q=p-ho;U(smax(cap(p,ho+V(.1f,.6f,0),ho+V(.5f,-1.6f,0),3.2f,4.0f),-(q.y+2.3f),.6f),HOOF);}
  V h=rotz(p-V(17,6,0),lean)+V(17,6,0);V hs=h;hs.z=fabsf(hs.z);
  F hd=ell(h-V(23.5f,5.5f,0),V(8.6f,8.6f,8.4f));hd=smin(hd,ell(h-V(29,.8f,0),V(6,5.6f,6.2f)),4);
  hd=smin(hd,cap(hs,V(27.0f,11.6f,1.8f),V(29.2f,9.0f,2.6f),2.0f,1.5f),1.6f);hd=smin(hd,cap(hs,V(29.4f,9.2f,2.2f),V(27.6f,12.4f,7.0f),1.5f,1.5f),1.2f); // scowling brow
  hd=smin(hd,ell(rotx(hs-V(19.6f,8.4f,11.2f),12),V(1.9f,2.8f,5)),1);b=smin(b,hd,2.5f);
  F tl=min(cap(p,V(-25.2f,8,0),V(-30.5f,5,0),1.6f,1.3f),cap(p,V(-30.5f,5,0),V(-31.5f,-4,0),1.3f,1.1f));b=min(b,tl);U(b*.92f,HIDE);
  U(cap(p,V(-31.5f,-4,0),V(-31.5f,-9,0),1.7f,2.7f),MANE);
  F mn=ell(h-V(22.5f,13.2f,0),V(5.0f,3.4f,4.6f));for(int i=0;i<3;i++)mn=smin(mn,ell(h-V(26.0f-i*.6f,12.4f-i*.2f,(i-1)*2.8f),V(2.3f,2.8f,1.8f)),1);U(mn,MANE);
  U(ell(hs-V(32.2f,-1.6f,0),V(5.2f,5.0f,7.0f)),PINK);U(ell(hs-V(36.8f,.2f,3.0f),V(1,1.3f,1.5f)),MANE);
  U(ell(hs-V(29.6f,7.0f,4.9f),V(1.9f,2.5f,2.3f)),EYEM);
  {V q=h-V(36.6f,-4.6f,0);F t=len(V(len(q.y,q.z)-3.0f,q.x,0))-.95f;U(t,GOLD);}
  F hn=smin(cap(hs,V(20.5f,12.0f,5.5f),V(21.5f,13.8f,12.5f),2.9f,2.5f),cap(hs,V(21.5f,13.8f,12.5f),V(24.5f,20.5f,15.0f),2.5f,1.7f),1.8f);hn=smin(hn,cap(hs,V(24.5f,20.5f,15.0f),V(28.0f,25.5f,13.0f),1.7f,.35f),1.2f);U(hn*.95f,HORN);
  return r;};
 auto tint=[=](V p,V n,int m,V c){if(m==HIDE){F k=ss(5,13,p.y+(noise(p*.5f)-.5f)*7)*ss(-8,2,p.x)*ss(23,17,p.x);c=mix(c,c*V(.62f,.58f,.66f),k>.5f?1.f:0.f);}return c;};return scene(S,map,tint);}
static auto saucer(int team){Stage S;S.rim=true;S.tilt=V(-7,0,0);S.wx=-48;S.wy=32;S.W=96;S.H=56;S.jump=1.6f;S.ink=1.2f;
 V T=team?hexc(0x5fd35f):hexc(0xa66bff);enum{GLASS,METAL,BAND,BELLY,LAMP,JET,SKIN,EYEM,SUIT,TRIM};
 S.mats={{0,0,0,0},{hexc(0xf6f8ff),hexc(0xb6bed6),hexc(0x69718f),GLOSS},{mix(T,V(1),.42f),T,T*.5f,0},{hexc(0x5a6184),hexc(0x424865),hexc(0x262a40),0},{0,hexc(0xfff6a8),0,FLAT},{0,mix(T,V(1),.62f),0,FLAT},{hexc(0xe3e9f2),hexc(0xb7c2d2),hexc(0x76819a),0},{0,hexc(0x0b0814),0,NOINK|EYE},{mix(T,V(1),.35f),T,T*.5f,0},{hexc(0xd9def0),hexc(0x9aa2bf),hexc(0x565d7c),0}};
 auto map=[=](V p,bool gl){Hit r{1e9f,0};F R=len(p.x,p.z);
  V q(R,p.y,0);
  F top=ell(p-V(0,-1.5f,0),V(37,10.2f,37));top=smax(top,-(p.y+.5f),.6f);U(top*.75f,METAL);
  F lip=len(V(R-16.0f,(p.y-7.2f)*1.0f,0))-1.7f;U(lip,TRIM);
  F rim=len(V(max(fabsf(R-37.2f)-.2f,0.f),p.y+2.2f,0))-4.7f;U(rim*.9f,BAND);
  F bel=ell(p-V(0,-3.5f,0),V(33,10.5f,33));bel=smax(bel,p.y+3,.6f);U(bel*.72f,BELLY);
  F jet=len(V(max(R-7.5f,0.f),max(fabsf(p.y+13.2f)-1.0f,0.f),0))-1.2f;U(jet,JET);U(len(V(R-9.6f,p.y+12.6f,0))-1.5f,TRIM);
  {F a=atan2f(p.x,p.z),st=6.28318f/14;F k=roundf(a/st)*st;V c(sinf(k)*42.0f,-2.2f,cosf(k)*42.0f);U(len((p-c)*V(1,1,1))-1.75f,LAMP);}
  if(gl){F d=smax(ell(p-V(0,7,0),V(15.2f,15.6f,15.2f)),-(p.y-7),.3f);U(d,GLASS);}
  V s=p;s.x=fabsf(s.x);F hd=ell(p-V(0,14.6f,0),V(7.2f,5.6f,6.6f));hd=smin(hd,ell(p-V(0,10.6f,1.4f),V(3.4f,3.4f,3.6f)),4);U(hd,SKIN);U(ell(rotz(roty(s-V(3.3f,13.3f,5.2f),-28),-24),V(3.0f,2.1f,1.6f)),EYEM);
  U(smin(ell(p-V(0,5.2f,0),V(6.6f,3.6f,4.5f)),cap(s,V(4,6,0),V(7.6f,3.5f,2.5f),1.8f,1.5f),1.5f),SUIT);
  return r;};
 auto tint=[=](V p,V n,int m,V c){if(m==METAL){F a=atan2f(p.x,p.z)/6.28318f*10;F f=fabsf(a-roundf(a));F R=len(p.x,p.z);if(f*6.28f*R/10<.42f||fabsf(R-28.5f)<.40f)c=c*V(.62f,.62f,.70f);}return c;};
 auto glass=[=](V n,V bg,F side){V c=mix(bg,hexc(0x8fdcff),.26f+.35f*powf(1-cl(n.z),1.5f));V r=n*(2*n.z)-V(0,0,1);if(dot(r,nrm(V(side*.80f,.52f,.30f)))>.93f)c=mix(c,V(1),.80f);if(dot(r,nrm(V(-side*.62f,.10f,.6f)))>.965f)c=mix(c,V(1),.35f);return c;};
 return scene(S,map,tint,glass);}
static auto pod(){Stage S;S.tilt=V(-6,0,0);S.wx=-13;S.wy=8;S.W=26;S.H=16;enum{METAL,DARK,TIP};
 S.mats={{hexc(0xe9eefc),hexc(0xaab2cc),hexc(0x555d7c),0},{hexc(0x5a6184),hexc(0x424865),hexc(0x262a40),0},{0,hexc(0xffcc33),0,FLAT}};
 auto map=[](V p,bool){Hit r{1e9f,0};U(cap(p,V(-5,0,0),V(3,0,0),3.6f,3.0f),METAL);U(max(len(p.y,p.z)-3.9f,fabsf(p.x+2.5f)-1.2f)*.9f,DARK);U(smax(len(p.y,p.z)-2.2f,fabsf(p.x-7)-2.4f,.5f),TIP);return r;};return scene(S,map);}
// A downed saucer, nose in the dirt.
static auto wreck(int team){auto whole=saucer(team);Stage S=whole;S.rim=false;S.tilt=V(-7,0,0);S.wx=-48;S.wy=26;S.W=96;S.H=48;auto up=whole.map;auto clean=whole.tint;V T=team?hexc(0x5fd35f):hexc(0xa66bff);
 enum{SOOT=10,DIRT};S.mats[1]={hexc(0xb4bad0),hexc(0x858ca8),hexc(0x474d68),0};S.mats[2]={mix(T*.8f,V(.8f),.2f),T*.75f,T*.36f,0};S.mats[4]={0,hexc(0x4a4560),0,FLAT};S.mats[5]={0,hexc(0x3a3650),0,FLAT};
 S.mats.push_back({hexc(0x4a4358),hexc(0x2e2938),hexc(0x18141f),0});S.mats.push_back({hexc(0x5a4a44),hexc(0x41352f),hexc(0x261d1a),0});
 auto map=[=](V p0,bool){V p=rotz(p0-V(0,1,0),-9);Hit r=up(p,false);if(r.m>=6)r={1e9f,0};
  // the dome is a broken bowl, the rim is bitten through, and a panel hangs loose
  {F d=smax(fabsf(ell(p-V(0,7,0),V(14.6f,15,14.6f)))-.7f,-(p.y-7),.3f);F a=atan2f(p.x,p.z)*1.6f,tri=fabsf(a-roundf(a))*2;F cut=(p.y-(8.6f+5.0f*tri*(.5f+.5f*sinf(roundf(a)*2.3f+1))+p.x*-.12f))*.7f;U(smax(d,cut,.2f)*.8f,0);}
  F bite=len((p-V(24,2,36))*V(1,.9f,1))-(8.5f+1.1f*sinf(p.x*1.1f+1)+.8f*sinf(p.y*1.4f));if(r.m!=0)r.d=smax(r.d,-bite*.8f,.3f);
  U(ell(p-V(0,-2.2f,0),V(36,5.5f,36))*.7f,SOOT);
  {V q=rotz(rotx(p-V(-21,8.2f,22),-38),24);U(box(q,V(7.5f,.8f,5.5f),.5f),1);}
  {V q=p0-V(0,-20,0);F g=ell(q-V(0,-1,6),V(43,5.5f+1.0f*sinf(q.x*.5f)+.7f*sinf(q.x*1.3f),26));U(g*.6f,DIRT);for(int i=0;i<5;i++){V c(-36+i*17.5f+3*rnd(i),2.5f*rnd(i,2),25+4*rnd(i,3));U(ell(q-c,V(3.2f+2*rnd(i,4),2.4f+1.2f*rnd(i,5),3)),DIRT);}}
  return r;};
 S.mats[0]={hexc(0xd6f4ff),hexc(0x9fd8ee),hexc(0x4f8fb0),0};
 auto tint=[=](V p0,V n,int m,V c){V p=rotz(p0-V(0,1,0),-9);if(m==1||m==2){c=clean(p,n,m,c);if(m==1&&noise(p*.22f)>.60f)c=c*.62f;F b=len((p-V(25,1,34)))-14;c=c*mixf(.5f,1,ss(-3,6,b));}return c;};return scene(S,map,tint);}
// The warriors' ray gun on its own: gripped at (0,0), muzzle at about (20,2). Team 2 is nobody's.
static auto raygun(int team){Stage S;S.tilt=V(-6,-14,0);S.wx=-6;S.wy=8;S.W=30;S.H=16;S.jump=1;enum{STEEL,GRIP,FIN,TIP};V T=team==2?hexc(0xc9d6ff):team?hexc(0x5fd35f):hexc(0xa66bff);
 S.mats={{hexc(0xeef2ff),hexc(0xa9b2ce),hexc(0x5f688a),0},{hexc(0x4a4568),hexc(0x3c3858),hexc(0x2b2740),0},{mix(T,V(1),.42f),T,T*.55f,0},{0,hexc(0xffcc33),0,FLAT}};
 auto map=[](V p,bool){Hit r{1e9f,0};U(cap(p,V(-1,2,0),V(12,2,0),3.3f,2.6f),STEEL);U(cap(p,V(1.5f,-1,0),V(.2f,-4.6f,0),1.7f,1.9f),GRIP);U(max(len(p.y-2,p.z)-3.9f,fabsf(p.x-7)-1.3f)*.9f,FIN);U(smax(len(p.y-2,p.z)-2.1f,fabsf(p.x-17.5f)-3,.6f),TIP);
  U(max(fabsf(p.z)-.8f,len((p.x-1.5f)*.6f,p.y-4.8f)-2.2f)*.8f,FIN);return r;};return scene(S,map);}
int main(int c,char**v){start(c,v);const F T=6.28318f;
 // standing, held up, and 8 steps of a walk; then the same probed by each team
 SPRITE("cow")for(int t=-1;t<2;t++){Pair s(t<0?"cow":"cow_probed_"+to_string(t),5);s.add(cow(0,0,t),4);s.add(cow(0,1,t),4);for(int i=0;i<8;i++)s.add(cow(i*T/8+.001f,0,t),4);}
 // standing, 8 steps of a walk, head down, and 8 of a charge
 SPRITE("bull"){Pair s("bull",6);for(int lean:{0,16}){s.add(bull(0,lean),4);for(int i=0;i<8;i++)s.add(bull(i*T/8+.001f,lean),4);}}
 SPRITE("saucer")for(int t=0;t<2;t++)Pair("saucer_"+to_string(t),1).add(saucer(t),6);
 SPRITE("wreck")for(int t=0;t<2;t++)Pair("wreck_"+to_string(t),1).add(wreck(t),4);
 SPRITE("raygun")for(int t=0;t<3;t++)Pair("raygun_"+to_string(t),1).add(raygun(t),6);
 SPRITE("pod")Pair("pod",1).add(pod(),4);
 // For the game's icon, at its size. tools/make_icon.gd asks for these; they aren't in assets/art.
 if constexpr(*ONLY){
  SPRITE("icon_saucer")One("icon_saucer",1).add(saucer(0),8.6f);
  SPRITE("icon_cow"){auto s=cow(.9f,0);s.wx=-36;s.wy=36;s.W=s.H=72;F a=-14*.0174533f;V x=s.vx,y=s.vy;s.vx=x*cosf(a)+y*sinf(a);s.vy=y*cosf(a)-x*sinf(a);One("icon_cow",1).add(s,6.6f);}}// nose up
 return finish();}
