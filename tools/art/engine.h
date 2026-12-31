#pragma once
// Draws the game's sprites. Each is a small 3D shape (a signed distance field)
// drawn flat: two tones and a soft light from the upper right, where the moon is,
// cast shadows, and ink round its outline and wherever one part passes in front of another.
// Units are game pixels, y up, z toward the viewer. See render.sh.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <string>
#include <map>
#include <functional>
#include <algorithm>
using namespace std; typedef float F;
struct V{F x,y,z;V(F a=0):x(a),y(a),z(a){}V(F a,F b,F c):x(a),y(b),z(c){}};
static inline V operator+(V a,V b){return{a.x+b.x,a.y+b.y,a.z+b.z};}static inline V operator-(V a,V b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
static inline V operator*(V a,F s){return{a.x*s,a.y*s,a.z*s};}static inline V operator*(V a,V b){return{a.x*b.x,a.y*b.y,a.z*b.z};}static inline V operator/(V a,V b){return{a.x/b.x,a.y/b.y,a.z/b.z};}
static inline F dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}static inline F len(V a){return sqrtf(dot(a,a));}static inline F len(F a,F b){return sqrtf(a*a+b*b);}static inline V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}static inline V nrm(V a){return a*(1/(len(a)+1e-9f));}
static inline F cl(F x,F a=0,F b=1){return x<a?a:x>b?b:x;}static inline V mix(V a,V b,F t){return a*(1-t)+b*t;}static inline F mixf(F a,F b,F t){return a*(1-t)+b*t;}
static inline F ss(F a,F b,F x){x=cl((x-a)/(b-a));return x*x*(3-2*x);}
static inline F smin(F a,F b,F k){F h=max(k-fabsf(a-b),0.f)/k;return min(a,b)-h*h*k*.25f;}static inline F smax(F a,F b,F k){return -smin(-a,-b,k);}
static inline F ell(V p,V r){F k0=len(p/r),k1=len(p/(r*r));return k0<1e-4f?-min(r.x,min(r.y,r.z)):k0*(k0-1)/k1;}
static inline F cap(V p,V a,V b,F r0,F r1){V d=b-a,q=p-a;F h=cl(dot(q,d)/dot(d,d));return len(q-d*h)-(r0+(r1-r0)*h);}
static inline F box(V p,V b,F r){V q(fabsf(p.x)-b.x+r,fabsf(p.y)-b.y+r,fabsf(p.z)-b.z+r);return len(V(max(q.x,0.f),max(q.y,0.f),max(q.z,0.f)))+min(max(q.x,max(q.y,q.z)),0.f)-r;}
static inline V roty(V p,F d){F a=d*.0174533f,c=cosf(a),s=sinf(a);return{p.x*c+p.z*s,p.y,-p.x*s+p.z*c};}
static inline V rotx(V p,F d){F a=d*.0174533f,c=cosf(a),s=sinf(a);return{p.x,p.y*c-p.z*s,p.y*s+p.z*c};}
static inline V rotz(V p,F d){F a=d*.0174533f,c=cosf(a),s=sinf(a);return{p.x*c-p.y*s,p.x*s+p.y*c,p.z};}
static F rnd(F a,F b=0){F s=sinf(a*127.1f+b*311.7f)*43758.5453f;return s-floorf(s);}
static F noise(V p){V i{floorf(p.x),floorf(p.y),floorf(p.z)};auto h=[&](F a,F b,F c){F s=sinf(a*127.1f+b*311.7f+c*74.7f)*43758.5453f;return s-floorf(s);};V f=p-i;f=f*f*(V(3)-f*2.f);F r=0;for(int a=0;a<2;a++)for(int b=0;b<2;b++)for(int c=0;c<2;c++)r+=h(i.x+a,i.y+b,i.z+c)*(a?f.x:1-f.x)*(b?f.y:1-f.y)*(c?f.z:1-f.z);return r;}
static V hexc(unsigned h){auto f=[](int v){return v/255.f;};return V(f(h>>16&255),f(h>>8&255),f(h&255));}
// Which side the light is on: 1 for the right. The game turns a sprite round by
// mirroring it, so whatever turns is drawn again with -1 (its "_flip" sheet).
static F SIDE=1;
static const char*flip(){return SIDE<0?"_flip":"";}
struct Hit{F d;int m;};
struct Mat{V hi,mid,lo;int flags;};enum{NOINK=1,FLAT=2,EYE=4,GLOSS=8};
struct Scene{function<Hit(V,bool)>map;function<V(V,V,int,V)>tint;vector<Mat>mats;V tilt;F wx,wy,W,H;F ao=0,jump=1.5f,step=.85f,zr=70,ink=1.05f;function<V(V,V)>glass;bool rim=false;};// wx,wy: world of the canvas's top-left
struct Img{int w,h;vector<unsigned char>px;};
// Moonlight along the outside of the ink, on the side that faces the moon. It
// lifts a unit off whatever is behind it. `u` is samples to a game pixel.
static void moonrim(vector<V>&col,vector<F>&al,int w,int h,F u){const V RIM=hexc(0xdfe6ff);const vector<F>in=al;int n=max(1,(int)(u*1.25f));
 for(int y=0;y<h;y++)for(int x=0;x<w;x++){if(in[y*w+x]>0)continue;for(int i=1;i<=n;i++){int X=x-(int)lroundf(SIDE*.75f*i),Y=y+(int)lroundf(.66f*i);if(X<0||Y<0||X>=w||Y>=h)break;if(in[Y*w+X]>0){col[y*w+x]=RIM;al[y*w+x]=1;break;}}}}
static Img render(const Scene&S,F scale){const int A=3;int W=lroundf(S.W*scale),H=lroundf(S.H*scale),w=W*A,h=H*A;F sc=1/(scale*A);
 V L=nrm(V(SIDE*.50f,.80f,.62f)),EL=nrm(V(SIDE*.10f,.42f,.86f)),cd(0,0,1),INK=hexc(0x140f26);
 auto view=[&](V p){return roty(rotx(p,S.tilt.x),S.tilt.y);};// world -> model
 auto M=[&](V p,bool g){return S.map(view(p),g);};
 auto N=[&](V p,bool g){F e=.03f;return nrm(V(M(p+V(e,0,0),g).d-M(p-V(e,0,0),g).d,M(p+V(0,e,0),g).d-M(p-V(0,e,0),g).d,M(p+V(0,0,e),g).d-M(p-V(0,0,e),g).d));};
 auto march=[&](V o,V d,F tm,F&t,int&m,bool g){for(int i=0;i<260&&t<tm;i++){Hit q=M(o+d*t,g);if(q.d<.012f){m=q.m;return true;}t+=max(q.d*S.step,.01f);}return false;};
 struct G{int m;F z;V n;};vector<G>g(w*h);vector<V>col(w*h),o2(w*h);vector<F>al(w*h);
 auto shade=[&](V p,int m,V n){const Mat&k=S.mats[m];if(k.flags&FLAT)return S.tint?S.tint(view(p),n,m,k.mid):k.mid;
  if(k.flags&EYE){V r=n*(2*n.z)-cd;return dot(r,EL)>.945f?V(.96f):k.mid;}
  F d=dot(n,L);F t=.25f;int mm;bool sh=d>0&&march(p+n*.35f,L,60,t,mm,false);bool dark=d<.10f||sh;V hi=S.tint?S.tint(view(p),n,m,k.hi):k.hi,mi=S.tint?S.tint(view(p),n,m,k.mid):k.mid,lo=S.tint?S.tint(view(p),n,m,k.lo):k.lo;
  V c=dark?lo:mix(mi,hi,cl((d-.10f)*1.1f));
  if((k.flags&GLOSS)&&!sh){V r=n*(2*n.z)-cd;if(dot(r,nrm(V(SIDE*.42f,.72f,.55f)))>.955f)c=mix(c,V(1),.75f);}
  if(S.ao>0){F a=0;for(int i=1;i<=3;i++){F r=i*S.ao;a+=cl((r-M(p+n*r,false).d)/r)/i;}c=mix(c,c*V(.42f,.38f,.55f),cl(a*.45f));}return c;};
 #pragma omp parallel for schedule(dynamic,6)
 for(int y=0;y<h;y++)for(int x=0;x<w;x++){G&q=g[y*w+x];q.m=-1;q.z=-999;V o(S.wx+(x+.5f)*sc,S.wy-(y+.5f)*sc,S.zr);F t=0;int m;bool gl=(bool)S.glass;if(!march(o,V(0,0,-1),S.zr*2,t,m,gl))continue;V p=o-V(0,0,t);V n=N(p,gl);q.m=m;q.z=p.z;q.n=n;
  if(gl&&m==0){V bg=hexc(0x24486e);F t2=t;int m2;if(march(o,V(0,0,-1),S.zr*2,t2,m2,false)){V p2=o-V(0,0,t2);V n2=N(p2,false);bg=shade(p2,m2,n2);}col[y*w+x]=S.glass(n,bg);}
  else col[y*w+x]=shade(p,m,n);}
 F u=scale*A;int R1=max(1,(int)(u*S.ink)),R2=max(1,(int)(u*.32f)),R3=max(1,(int)(u*.72f));
 #pragma omp parallel for schedule(dynamic,6)
 for(int y=0;y<h;y++)for(int x=0;x<w;x++){const G&q=g[y*w+x];bool ink=false;bool qn=q.m>=0&&(S.mats[q.m].flags&NOINK);
  for(int j=-R1;j<=R1&&!ink;j++)for(int i=-R1;i<=R1;i++){int X=x+i,Y=y+j;if(X<0||Y<0||X>=w||Y>=h)continue;int dd=i*i+j*j;if(dd>R1*R1)continue;const G&e=g[Y*w+X];if(e.m<0)continue;if(q.m<0){ink=true;break;}
   bool en=S.mats[e.m].flags&NOINK;if(qn||en)continue;
   if(dd<=R3*R3){F sl=min(fabsf(q.n.x*i*sc-q.n.y*j*sc)/max(q.n.z,.12f)*1.5f,18.f);if(e.z-q.z>S.jump+sl){ink=true;break;}}
   if(dd<=R2*R2&&e.m!=q.m){ink=true;break;}}
  o2[y*w+x]=ink?INK:col[y*w+x];al[y*w+x]=ink||q.m>=0;}
 if(S.rim)moonrim(o2,al,w,h,u);
 vector<unsigned char>I(W*H*4);for(int y=0;y<H;y++)for(int x=0;x<W;x++){V a(0);F s=0;for(int j=0;j<A;j++)for(int i=0;i<A;i++){int k=(y*A+j)*w+x*A+i;a=a+o2[k]*al[k];s+=al[k];}if(s>0)a=a*(1/s);unsigned char*o=&I[(y*W+x)*4];o[0]=255*cl(a.x);o[1]=255*cl(a.y);o[2]=255*cl(a.z);o[3]=255*s/(A*A);}
 return {W,H,I};}

// Lays frames out in rows of `cols` and saves them as one PNG.
static void sheet(const string&out,const vector<Img>&f,int cols){int fw=f[0].w,fh=f[0].h,rows=((int)f.size()+cols-1)/cols,W=fw*min(cols,(int)f.size()),H=fh*rows;vector<unsigned char>I(W*H*4,0);
 for(size_t k=0;k<f.size();k++)for(int y=0;y<fh;y++)memcpy(&I[((k/cols*fh+y)*W+k%cols*fw)*4],&f[k].px[y*fw*4],fw*4);
 string cmd="ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -s "+to_string(W)+"x"+to_string(H)+" -i - "+out;FILE*p=popen(cmd.c_str(),"w");fwrite(I.data(),1,I.size(),p);if(pclose(p)){fprintf(stderr,"can't write %s\n",out.c_str());exit(1);}printf("%s\n",out.c_str());}
#define U(D,MM) {F _d=(D);if(_d<r.d)r={_d,MM};}
