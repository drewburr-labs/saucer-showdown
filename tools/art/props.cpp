// The barn, silos, platforms, Probe Station, bull pens and ground.
#include "engine.h"
// Kept dark and low in contrast, the doors most of all: units fight right in front of it.
// boards, shingles and trim, all with real thickness so the light catches their edges
static auto barn(){Stage S;S.tilt=V(-3,0,0);S.wx=-2;S.wy=192;S.W=284;S.H=194;S.jump=1.8f;S.ao=2.2f;S.zr=70;S.step=.8f;S.ink=1.2f;
 enum{WALL,ROOF,CREAM,DOOR,LAMP,HAY,STRAP,IRON,HOLE,BULB,DOORTRIM};
 S.mats={{hexc(0x6b2a35),hexc(0x54222f),hexc(0x2f1521),0},{hexc(0x4d4060),hexc(0x3b3048),hexc(0x241c30),0},{hexc(0xb0a2aa),hexc(0x92848d),hexc(0x5c5164),0},{hexc(0x4a1d2a),hexc(0x3d1824),hexc(0x26101a),0},{0,hexc(0xffcf6a),0,FLAT},{hexc(0xa8854a),hexc(0x8d6a38),hexc(0x5c4327),0},{hexc(0x75502f),hexc(0x5c3c22),hexc(0x3b2618),0},{hexc(0x5a5570),hexc(0x3c384e),hexc(0x221f30),0},{0,hexc(0x1e0c13),0,FLAT},{0,hexc(0xffe9a0),0,FLAT},{hexc(0x76626e),hexc(0x64505c),hexc(0x41333f),0}};
 auto map=[](V p,bool){Hit r{1e9f,0};auto B=[&](F x0,F y0,F x1,F y1,F z0,F z1,F rd){return box(p-V((x0+x1)*.5f,190-(y0+y1)*.5f,(z0+z1)*.5f),V((x1-x0)*.5f,(y1-y0)*.5f,(z1-z0)*.5f),rd);};
  // vertical siding: one bevelled board every 14 px, each set a hair differently
  {F k=floorf(p.x/14),lx=p.x-(k+.5f)*14;F j=rnd(k)*.9f;F w=box(V(lx,p.y-71,p.z+10-j),V(6.55f,72,10),.9f);w=max(w,max(20-p.x,p.x-260));w=max(w,-B(116,66,164,98,-9,9,0));U(w*.8f,WALL);}
  U(B(19,50,261,192,-30,-3,0),HOLE);
  // roof: five overlapping courses of shingles leaning back
  for(int c=0;c<5;c++){F y1=15+c*9.2f,z=2+c*3.1f;F off=(c&1)?8:0;F k=floorf((p.x-off)/16);F lx=p.x-off-(k+.5f)*16;F jy=(rnd(k,c)-.5f)*1.3f;V q=rotx(p-V(0,190-(y1-4.0f)-jy,z),16);F s=box(V(lx,q.y,q.z),V(7.7f,6.6f,1.7f),.9f);F edge=mixf(9.f,1.f,cl((190-p.y-6)/46.f));s=max(s,max(edge-p.x,p.x-(280-edge)));U(s*.7f,ROOF);}
  U(B(5,2.5f,275,8.5f,-10,7,1.2f),STRAP);
  U(B(-1,51.5f,281,58,-4,21,1.2f),CREAM);U(B(4,48,276,53,-6,15,0),IRON);
  U(B(18.5f,56,26,191,-4,4.5f,.8f),CREAM);U(B(254,56,261.5f,191,-4,4.5f,.8f),CREAM);
  // hayloft
  {F f=max(B(110,60,170,103,-2,6,1),-B(116,66,164,97.5f,-20,20,.6f));U(f,CREAM);U(B(138.4f,64,141.6f,100,0,4,.6f),CREAM);U(B(114,64,166,100,-4,-1.5f,0),LAMP);
   F h=1e9f;for(int i=0;i<5;i++)h=smin(h,ell(p-V(120+i*10,190-99,0),V(8,9+4*rnd(i,3),4)),3);h=max(h,B(116,66,164,98,-9,3,0));U(h*.8f,HAY);}
  // big doors: planks in a cream frame with cross braces
  for(int s=0;s<2;s++){F x0=s?141:87,x1=x0+52;F k=floorf((p.x-x0)/8.7f),lx=p.x-x0-(k+.5f)*8.7f;F d=box(V(lx,p.y-39,p.z-2-rnd(k,s)*.5f),V(4.05f,40,2.2f),.6f);d=max(d,max(x0-p.x,p.x-x1));U(d*.85f,DOOR);
   F f=max(B(x0,111,x1,191,1,7,.9f),-B(x0+5,116,x1-5,185,-9,20,.5f));V a(x0+4,190-115,4.6f),b(x1-4,190-186,4.6f);
   for(int k2=0;k2<2;k2++){V A=k2?V(b.x,a.y,4.4f):a,C=k2?V(a.x,b.y,4.4f):b;V dd=C-A;F L=len(dd);dd=dd*(1/L);V q=p-(A+C)*.5f;F al=dot(q,dd);V nn(-dd.y,dd.x,0);f=min(f,box(V(al,dot(q,nn),q.z),V(L*.5f,2.1f,1.5f),.7f));}
   U(f,DOORTRIM);U(ell(p-V(s?146.5f:133.5f,190-152,8.4f),V(1.3f,3.6f,1.6f)),IRON);}
  U(B(82,104.5f,198,109.5f,-2,9.5f,1),DOORTRIM);
  // windows, with sills
  for(int s=0;s<2;s++){F x=s?210:36;F f=max(B(x,78,x+34,112,-2,5.2f,.9f),-B(x+4,82,x+30,108,-9,20,.5f));f=min(f,B(x+15.4f,80,x+18.6f,110,0,4,.5f));f=min(f,B(x+2,93.4f,x+32,96.6f,0,4,.5f));f=min(f,B(x-2,110,x+36,114.5f,-2,8,.9f));U(f,CREAM);U(B(x+3,81,x+31,109,-3,1.4f,0),LAMP);}
  // lantern over the door
  U(cap(p,V(140,190-103,2),V(140,190-101,15),1.1f,1.1f),IRON);U(ell(p-V(140,190-107.5f,15),V(2.9f,3.8f,2.9f)),BULB);U(smax(ell(p-V(140,190-104,15),V(4.4f,2.6f,4.4f)),-(p.y-85.5f),.4f),IRON);
  // bales
  struct Bl{F x0,y0,x1,y1,z;}bl[]={{26,166,64,191,14},{42,146,76,167,13},{212,166,254,191,14}};
  for(auto&b:bl){V c((b.x0+b.x1)*.5f,190-(b.y0+b.y1)*.5f,b.z);V h((b.x1-b.x0)*.5f,(b.y1-b.y0)*.5f,8);F d=box(p-c,h,4.0f)+.35f*sinf(p.y*2.3f+3*noise(p*.4f))*1.0f;U(d*.75f,HAY);for(int i=-1;i<=1;i+=2){F s2=box(p-c-V(i*h.x*.45f,0,0),V(1.0f,h.y+.35f,8.5f),.8f);U(s2,STRAP);}}
  return r;};
 auto tint=[](V p,V n,int m,V c){F y=190-p.y;
  if(m==WALL){F k=floorf(p.x/14);c=c*(.90f+.20f*rnd(k,7));F g=noise(V(p.x*1.4f,p.y*.10f,k));if(g>.70f)c=c*.86f;c=c*(1-.22f*ss(120,192,y));}
  if(m==ROOF){F r=floorf((y-6)/9.2f);c=c*(.84f+.32f*rnd(floorf((p.x-((int)r&1?8:0))/16),r));}
  if(m==DOOR)c=c*(.92f+.16f*rnd(floorf(p.x/8.7f)));
  if(m==LAMP){bool lo=y<101&&p.x>100&&p.x<180;V o=lo?V(140,190-84,0):V(p.x<140?53:227,95,0);F d=len(V(p.x-o.x,p.y-o.y,0))/(lo?30:20);c=mix(hexc(0xffefb0),hexc(0xf09a3c),cl(d));}
  // light spilling out of the windows and the lantern
  if(m!=LAMP&&m!=BULB){V g[4]={{53,95,10},{227,95,10},{140,106,10},{140,82,16}};F s=0;for(auto&q:g){F d=len(p-q);s+=.30f*ss(34,12,d);}c=c+V(1,.62f,.22f)*(s*.42f);}
  return c;};return scene(S,map,tint);}
// a platform is boards side by side, with a brace under each end and maybe a lantern.
// Dull on purpose: they must not outshine the units.
static const Mat WOODS[]={{hexc(0x93795f),hexc(0x6c564b),hexc(0x3e3137),0},{hexc(0x54423f),hexc(0x3e3135),hexc(0x241c27),0},{hexc(0x8b86a4),hexc(0x4a4660),hexc(0x2a2638),NOINK},{0,hexc(0xffdf8a),0,FLAT},{hexc(0x5a5570),hexc(0x3c384e),hexc(0x221f30),0},{hexc(0x7f88aa),hexc(0x565e7e),hexc(0x2a2f49),0},{hexc(0x6a5c7c),hexc(0x453951),hexc(0x271f34),0}};
enum{WOOD,BEAM,NAIL,LANTERN,HOOK,STEEL,SLATE};
// Steel plate, for the silo ledges and under the Probe Stations.
static auto steel(int k){Stage S;S.tilt=V(-9,0,0);S.wx=-17;S.wy=4;S.W=34;S.H=20;S.ao=1.6f;S.jump=1.2f;S.zr=50;S.ink=1.2f;S.mats=Mats(WOODS,WOODS+7);
 auto map=[](V p,bool){Hit r{1e9f,0};V q=p-V(0,-5.4f,0);F d=min(box(q,V(14.8f,5.4f,6.5f),.6f),min(box(q-V(0,4.1f,0),V(14.9f,1.5f,8.2f),.6f),box(q+V(0,4.1f,0),V(14.9f,1.5f,8.2f),.6f)));U(d*.9f,STEEL);
  for(int s=-1;s<=1;s+=2)U(len(q-V(s*10.8f,0,6.6f))-1.0f,NAIL);return r;};
 auto tint=[=](V,V,int m,V c){return m==STEEL?c*(.92f+.16f*rnd(k,11)):c;};return scene(S,map,tint);}
// The top of the barn's roof: two courses of its shingles.
static auto ridge(int k){Stage S;S.tilt=V(-9,0,0);S.wx=-17;S.wy=4;S.W=34;S.H=20;S.ao=1.6f;S.jump=1.2f;S.zr=50;S.ink=1.2f;S.mats=Mats(WOODS,WOODS+7);
 auto map=[](V p,bool){Hit r{1e9f,0};V q=p-V(0,-5.4f,0);U(box(q-V(0,3.0f,0),V(14.9f,2.8f,8.2f),.8f)*.9f,SLATE);
  for(int s=-1;s<=1;s+=2)U(box(q-V(s*7.45f,-2.6f,0),V(7.2f,3.0f,6.8f),.8f)*.9f,SLATE);return r;};
 auto tint=[=](V p,V,int m,V c){return p.y<-5?c*(.84f+.24f*rnd(k,p.x<0?3:5)):c;};return scene(S,map,tint);}
static auto board(int k){Stage S;S.tilt=V(-9,0,0);S.wx=-17;S.wy=4;S.W=34;S.H=20;S.ao=1.6f;S.jump=1.6f;S.zr=50;S.ink=1.2f;S.mats=Mats(WOODS,WOODS+5);
 auto map=[=](V p,bool){Hit r{1e9f,0};V q=rotz(p-V(0,-5.4f+(rnd(k,1)-.5f)*.7f,(rnd(k,4)-.5f)*1.2f),(rnd(k,6)-.5f)*1.2f);F d=box(q,V(14.55f,5.6f,8),1.5f);d+=.18f*sinf(q.y*2.2f+2.5f*noise(V(q.x*.12f+9*k,q.y*.5f,k)));U(d*.8f,WOOD);
  for(int s=-1;s<=1;s+=2)U(len(q-V(s*10.8f,.3f,8.0f))-1.0f,NAIL);return r;};
 auto tint=[=](V p,V,int m,V c){if(m==WOOD){c=c*(.88f+.24f*rnd(k,9));if(noise(V(p.x*.11f+k*7,p.y*.95f,3))>.66f)c=c*.80f;}return c;};return scene(S,map,tint);}
static auto brace(int right,int metal){Stage S;S.tilt=V(-9,0,0);S.wx=-6;S.wy=-8;S.W=34;S.H=24;S.jump=1.6f;S.zr=50;S.ink=1.2f;S.mats=Mats(WOODS,WOODS+7);if(right)S.wx=-28;if(metal)S.mats[BEAM]={hexc(0x565e7e),hexc(0x3f4662),hexc(0x23273d),0};
 auto map=[=](V p,bool){Hit r{1e9f,0};F d=right?-1:1;U(box(p-V(0,-16,-1),V(2.3f,7.5f,2.8f),.8f),BEAM);V a(0,-24,0),b(d*15,-11,0);V dd=nrm(b-a),z=p-(a+b)*.5f;U(box(V(dot(z,dd),dot(z,V(-dd.y,dd.x,0)),z.z),V(10.5f,2.0f,2.2f),.7f),BEAM);return r;};
 auto tint=[](V p,V,int,V c){return c*(.62f+.38f*ss(-9,-15,p.y));};return scene(S,map,tint);}// in the deck's shadow at the top
static auto lantern(){Stage S;S.tilt=V(-9,0,0);S.wx=-7;S.wy=-9;S.W=14;S.H=20;S.zr=50;S.mats=Mats(WOODS,WOODS+5);
 auto map=[](V p,bool){Hit r{1e9f,0};V c(0,-22,0);U(cap(p,V(0,-10,0),V(0,-17,0),.8f,.8f),HOOK);U(ell(p-c,V(2.7f,3.5f,2.7f)),LANTERN);U(smax(ell(p-c-V(0,2.6f,0),V(3.8f,2.4f,3.8f)),-(p.y-c.y-2.0f),.3f),HOOK);return r;};return scene(S,map);}
static auto silo(int team){Stage S;S.tilt=V(0,0,0);S.wx=-4;S.wy=404;S.W=88;S.H=406;S.ao=2;S.jump=2;S.zr=60;S.ink=1.2f;
 V T=team?hexc(0x5fd35f):hexc(0xa66bff);enum{TIN,DOME,BAND,DARK,FRAME,IRON,CAP,RING};
 S.mats={{hexc(0x9aa3c4),hexc(0x737c9e),hexc(0x363c5a),0},{mix(T,V(1),.45f),T,T*.48f,GLOSS},{mix(T,V(1),.35f),T,T*.5f,0},{0,hexc(0x0e0f1e),0,FLAT},{hexc(0xc4cbe4),hexc(0x8b93b3),hexc(0x474d6c),0},{hexc(0x5c6284),hexc(0x3f4462),hexc(0x20233a),0},{0,mix(T,V(1),.25f),0,FLAT},{hexc(0xaab2d0),hexc(0x828bab),hexc(0x40466a),0}};
 auto map=[=](V p0,bool){Hit r{1e9f,0};V p((team?80-p0.x:p0.x)-40,p0.y,p0.z);F y=400-p.y;F R=len(p.x,p.z);
  F rib=.28f*cosf(y*6.28318f/11.f);F bd=max(R-31.2f-rib,max(42-y,y-402));V w=p-V(0,400-222,30);F cut=box(w,V(12.5f,149,16),6);bd=smax(bd,-cut,.6f);V hq=p-V(27,400-163,20);F hc=box(hq,V(9.5f,46,24),2.5f);bd=smax(bd,-hc,.5f);U(bd*.75f,TIN);
  U(max(R-22,max(42-y,y-402)),DARK);
  {F f=box(w-V(0,0,-0.f),V(15,151.5f,3.2f),7);f=max(f,-box(w,V(12.0f,148.5f,30),5.5f));U(f*.9f,FRAME);}
  {F d=ell(p-V(0,400-41,0),V(34.5f,35.5f,34.5f));d=smax(d,y-41,.8f);U(d*.85f,DOME);U(len(V(R-34.2f,y-41.5f,0))-2.5f,RING);}
  U(max(fabsf(y-56)-5,R-33.6f)*.9f,BAND);
  for(int i=0;i<3;i++){F yy=100+i*110;U(len(V(max(R-32.4f,-3.f),max(fabsf(y-yy)-1.6f,0.f),0))-1.4f,RING);}
  U(box(p-V(0,400-4.5f,0),V(5.4f,4,5.4f),1.4f),IRON);
  U(max(box(hq-V(0,0,2),V(11.5f,48.5f,14),2.5f),-box(hq,V(8.6f,45,40),1.5f)),FRAME);U(box(hq-V(0,49.5f,4),V(12.5f,3.8f,15),1.4f),BAND);
  // ladder
  for(int s=0;s<2;s++){V q=p-V(-26+s*9.5f,0,25.5f+s*2.6f);U(max(len(q.x,q.z)-1.15f,max(62-y,y-402)),IRON);}
  {F k=roundf((y-70)/9.5f)*9.5f+70;if(k>66&&k<400){V a(-26,400-k,25.5f),b(-16.5f,400-k,28.1f);U(cap(p,a,b,.95f,.95f),IRON);}}
  return r;};
 auto tint=[=](V p,V n,int m,V c){if(m==TIN||m==RING||m==BAND){F u=(p.x-40)/33;c=c*(1.06f-.42f*ss(-.05f,-1.f,u)-.20f*ss(.55f,1.f,u));}return c;};return scene(S,map,tint);}
// The Probe Station's floor pad. Its light, the cow over it and what it hands out
// are drawn in code.
static auto station(){Stage S;S.tilt=V(-14,0,0);S.wx=-28;S.wy=-12;S.W=56;S.H=18;S.ao=1.5f;S.jump=1.6f;S.ink=1.2f;enum{METAL,BASE,BOLT};
 S.mats={{hexc(0xe9eefc),hexc(0xaab2cc),hexc(0x555d7c),0},{hexc(0x757da0),hexc(0x545b7a),hexc(0x2e334e),0},{hexc(0xc9d0e6),hexc(0x7c84a4),hexc(0x3f4562),NOINK}};
 auto map=[](V p,bool){Hit r{1e9f,0};V q=p;q.x=fabsf(q.x);
  U(smax(box(p-V(0,-21.6f,0),V(24,2.6f,7),1.1f),(q.x-22.5f)*.75f+(p.y+21)*.6f,.6f),BASE);
  U(box(p-V(0,-18.9f,0),V(20,1.3f,5.6f),1),METAL);
  U(ell(q-V(21.0f,-21.6f,6.4f),V(1.2f,1.2f,.9f)),BOLT);
  return r;};return scene(S,map);}
static auto ground(){Stage S;S.tilt=V(-10,0,0);S.wx=-16;S.wy=14;S.W=1312;S.H=74;S.ao=1.8f;S.jump=1.6f;S.zr=40;S.step=.6f;S.ink=.9f;
 enum{TURF,DIRT,STONE,BLADE};S.mats={{hexc(0x72c46e),hexc(0x4f9a5a),hexc(0x26573a),0},{hexc(0x3f3a55),hexc(0x322e46),hexc(0x1c1a2b),0},{hexc(0x6c6788),hexc(0x514c6a),hexc(0x2e2a42),0},{hexc(0x9be07f),hexc(0x62b45f),hexc(0x2f6a42),0}};
 auto map=[](V p,bool){Hit r{1e9f,0};F lo=-9-2.6f*sinf(p.x*.21f)-2.0f*sinf(p.x*.087f+1)-1.2f*sinf(p.x*.53f);
  F t=box(V(0,p.y-(lo*.5f),p.z+4),V(9,-lo*.5f,14),2.2f)+.35f*sinf(p.x*.9f)*sinf(p.x*.37f+2);U(t*.7f,TURF);
  F d=max(p.y+6,p.z-5)+ .9f*noise(p*.16f);U(d*.8f,DIRT);
  {F k=floorf(p.x/38);for(int e=-1;e<=1;e++){F kk=k+e;for(int s=0;s<2;s++){V c((kk+.2f+.6f*rnd2(kk,s+2))*38,-22-34*rnd2(kk,s+5),4.5f);F q=1.8f+3.0f*rnd2(kk,s+8);U(ell(p-c,V(q*1.5f,q,q*.8f)),STONE);}}}
  {F k=floorf(p.x/5);for(int e=-1;e<=1;e++){F kk=k+e;F h=2.2f+6.5f*powf(rnd(kk,1),2.4f);F x=(kk+.2f+.6f*rnd(kk,2))*5,z=9-7*rnd(kk,4),le=(rnd(kk,3)-.5f)*4;U(cap(p,V(x,-1,z),V(x+le,h,z),1.25f,.25f)*.85f,BLADE);}}
  return r;};
 auto tint=[](V p,V n,int m,V c){if(m==DIRT||m==STONE)c=c*(1-.55f*ss(-18,-62,p.y));if(m==DIRT&&noise(p*.35f)>.68f)c=c*1.16f;if(m==TURF&&noise(V(p.x*.12f,p.y*.3f,1))>.6f)c=c*.88f;return c;};return scene(S,map,tint);}
// A team's bull pen: its ground slants down the picture (lay() does that), so there's
// room inside for the bull to stand, and the fences still face the light. x is from where the bull wins, toward the middle of the map
// (so team 1's is the mirror of team 0's), and z from the ground line toward the viewer.
// The back is drawn behind the bull and the front over it, with the gate going from one
// to the other as it swings shut. The far end has no fence: Greys run through there from
// where they spawn, so nothing may look like a wall. arena_view.gd's draw_pen() puts them
// together.
enum{PWOOD,PRAIL,PAINT,MUD,STRAW,PNAIL};
static const F PEN_BACK=-8,PEN_FRONT=58,HINGE=34,LATCH=66,FAR=-38,GATE_SHUT=64;// the far end's posts are the gate's mirrored about FAR/2
static Stage pen(int team,F cx){Stage S;S.tilt=V(0,0,0);S.wx=(team?-cx:cx)-96;S.wy=50;S.W=192;S.H=94;S.ao=1.8f;S.jump=1.8f;S.zr=90;S.step=.62f;S.ink=1.2f;V T=team?hexc(0x5fd35f):hexc(0xa66bff);
 S.mats={{hexc(0xa5825e),hexc(0x7c5d47),hexc(0x443338),0},{hexc(0x97755a),hexc(0x6f5343),hexc(0x3d2e36),0},{mix(T,V(1),.35f),T,T*.5f,0},{hexc(0x5a4438),hexc(0x493730),hexc(0x2b2129),0},{hexc(0xd9b866),hexc(0xb08f4c),hexc(0x6a5434),NOINK},{hexc(0x8b86a4),hexc(0x4a4660),hexc(0x2a2638),NOINK}};return S;}
DRAWN_BEGIN
static inline V lay(V p,int team){return V(team?-p.x:p.x,(p.y+.6f*p.z)*1.25f,p.z);}
static inline F post(V p,F x,F z,F h,F w,F k){V q=p-V(x,h*.5f-2,z);q=rotz(q,(rnd(k,3)-.5f)*3);return smax(box(q,V(w,h*.5f+2,w),1.0f),(q.y-h*.5f)*.8f+fabsf(q.x)*.35f-.6f,.8f);}
static inline F postcap(V p,F x,F z,F h,F w){return box(p-V(x,h-1.5f,z),V(w+1.1f,3.2f,w+1.1f),1.1f);}
// a rail from a to b, a little bowed and rough
static inline F rail(V p,V a,V b,F hh,F k){V d=b-a;F L=len(d);d=d*(1/L);V q=p-(a+b)*.5f;F al=dot(q,d);V side=nrm(cross(d,V(0,1,0)));V up=cross(side,d);F y=dot(q,up)+.5f*sinf(al*.045f+k*2)+.25f*sinf(al*.31f+k*5);return box(V(al,y,dot(q,side)),V(L*.5f,hh,1.5f),.9f)*.85f;}
DRAWN_END
static auto pen_wood(int seed){return [=](V p,V,int m,V c){if(m==PWOOD||m==PRAIL){F g=m==PWOOD?noise(V(p.x*1.1f,p.y*.14f,p.z*1.1f+seed)):noise(V((p.x+p.z)*.10f,p.y*1.1f,seed));if(g>.66f)c=c*.82f;if(m==PWOOD)c=c*(.72f+.28f*ss(0,9,p.y));}
 if(m==MUD)c=c*(.84f+.3f*noise(V(p.x*.13f,p.z*.13f,seed)));return c;};}
static auto pen_back(int team){Stage S=pen(team,-18);
 auto map=[=](V p,bool){p=lay(p,team);Hit r{1e9f,0};F zk=(p.z-PEN_BACK)/(PEN_FRONT-PEN_BACK);
  F l=mixf(-72,-104,zk),rr=mixf(HINGE,LATCH,zk),e=2.2f*noise(V(p.x*.16f,p.z*.16f,2));
  F f=max(max(l-p.x,p.x-rr)*.9f,max(PEN_BACK+3-p.z,p.z-PEN_FRONT))+e;U(smax(max(f,-3-p.y),p.y-.8f-.5f*noise(V(p.x*.2f,p.z*.2f,5)),1)*.8f,MUD);
  if(p.y<4&&f<2){F k=floorf(p.x/7),j=floorf(p.z/7);for(int a=-1;a<=1;a++)for(int b=-1;b<=1;b++){F u=k+a,v=j+b;if(rnd(u+200,v+3)>.4f)continue;F an=rnd(u,v+40)*6.28f,L=2+2.2f*rnd(u+9,v);V c((u+.5f)*7+3*(rnd(u,v)-.5f),1.2f,(v+.5f)*7+3*(rnd(v,u)-.5f));
   F zz=(c.z-PEN_BACK)/(PEN_FRONT-PEN_BACK);if(zz<.1f||zz>.95f||c.x<mixf(-72,-104,zz)+6||c.x>mixf(HINGE,LATCH,zz)-5)continue;V d(cosf(an)*L,0,sinf(an)*L);U(cap(p,c-d,c+d,.6f,.5f),STRAW);}}
  F zb=PEN_BACK;for(int i=0;i<2;i++){F h=17+i*16;U(rail(p,V(-73,h,zb+2.6f),V(-18,h+(i?-.8f:.8f),zb+2.6f),2.9f,i),PRAIL);U(rail(p,V(-20,h,zb+2.6f),V(HINGE,h,zb+2.6f),2.9f,i+4),PRAIL);}
  U(post(p,-19,zb,42,3.1f,2),PWOOD);
  for(int e=0;e<2;e++){F x=e?HINGE:FAR-HINGE;U(post(p,x,zb,46,3.7f,.5f+e),PWOOD);U(postcap(p,x,zb,47,3.7f),PAINT);}
  return r;};return scene(S,map,pen_wood(1));}
static auto pen_front(int team){Stage S=pen(team,-18);
 auto map=[=](V p,bool){p=lay(p,team);Hit r{1e9f,0};F z=PEN_FRONT;
  for(int i=0;i<2;i++)for(int k=0;k<3;k++){F h=13+i*14,a=-104+k*56.7f;U(rail(p,V(a-1.5f,h+(rnd(k,i)-.5f)*2,z+2.8f),V(a+58.2f,h+(rnd(k,i+2)-.5f)*2,z+2.8f),2.9f,i*3+k),PRAIL);
   U(ell(p-V(a+(k?0:1),h,z+4.6f),V(.9f,.9f,.7f)),PNAIL);}
  for(int k=1;k<3;k++)U(post(p,-104+k*56.7f,z,36,3.3f,k+3),PWOOD);
  for(int e=0;e<2;e++){F x=e?LATCH:FAR-LATCH;U(post(p,x,z,38,3.7f,.5f+e),PWOOD);U(postcap(p,x,z,39,3.7f),PAINT);}
  return r;};return scene(S,map,pen_wood(2));}
// The gate, `k` of the way from open to shut.
static auto pen_gate(int team,F k){Stage S=pen(team,0);S.wx=(team?-1:1)*(HINGE+35)-45;S.W=90;
 F an=k*GATE_SHUT*.0174533f,c=cosf(an),s=sinf(an);
 auto map=[=](V p,bool){p=lay(p,team);Hit r{1e9f,0};V q=p-V(HINGE,0,PEN_BACK);q=V(q.x*c+q.z*s,q.y,-q.x*s+q.z*c);// along the gate, up, and out from it
  for(int i=0;i<3;i++){F h=9+i*13.5f;F d=box(q-V(37,h,0),V(31,2.5f,1.5f),.9f)*.85f;U(d,i==2?PAINT:PRAIL);}
  {V a(8,9,-1.8f),b(66,36,-1.8f);V dd=nrm(b-a),z=q-(a+b)*.5f;U(box(V(dot(z,dd),dot(z,V(-dd.y,dd.x,0)),z.z),V(31,2.1f,1.0f),.7f)*.85f,PRAIL);}
  U(box(q-V(7.5f,22.5f,0),V(2.5f,17.5f,2.1f),.9f),PWOOD);U(box(q-V(67,22.5f,0),V(2.5f,17.5f,2.1f),.9f),PWOOD);
  for(int i=0;i<2;i++)U(cap(q,V(2,11+i*23,0),V(8,11+i*23,0),1.3f,1.3f),PNAIL);
  return r;};return scene(S,map,pen_wood(3));}
int main(int c,char**v){start(c,v);
 SPRITE("barn")One("barn",1).add(barn(),3);
 SPRITE("station")One("station",1).add(station(),4);
 SPRITE("ground")One("ground",1).add(ground(),3);
 SPRITE("silo")for(int t=0;t<2;t++)One("silo_"+to_string(t),1).add(silo(t),3);
 SPRITE("board"){One s("board",4);for(int k=0;k<8;k++)s.add(board(k),4);}
 SPRITE("steel"){One s("steel",4);for(int k=0;k<4;k++)s.add(steel(k),4);}
 SPRITE("ridge"){One s("ridge",4);for(int k=0;k<4;k++)s.add(ridge(k),4);}
 SPRITE("brace"){One s("brace",2);for(int metal=0;metal<2;metal++)for(int right=0;right<2;right++)s.add(brace(right,metal),4);}
 SPRITE("lantern")One("lantern",1).add(lantern(),4);
 SPRITE("pen_back")for(int t=0;t<2;t++)One("pen_back_"+to_string(t),1).add(pen_back(t),4);
 SPRITE("pen_front")for(int t=0;t<2;t++)One("pen_front_"+to_string(t),1).add(pen_front(t),4);
 SPRITE("pen_gate")for(int t=0;t<2;t++){One s("pen_gate_"+to_string(t),4);for(int k=0;k<16;k++)s.add(pen_gate(t,k/15.f),3);}
 return finish();}
