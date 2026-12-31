#pragma once
// Draws the game's sprites. Each is a small 3D shape (a signed distance field)
// drawn flat: two tones and a soft light from the upper right, where the moon is,
// cast shadows, and ink round its outline and wherever one part passes in front of another.
// Units are game pixels, y up, z toward the viewer. See render.sh.
//
// The same source runs on the GPU, built by hipcc, or on the CPU, built by g++:
// each() is all that differs. So shapes and shading are written once, but in what
// both can run: no std::vector, std::function or changing globals in anything
// drawn; what a lambda needs, it captures by value.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <string>
#include <initializer_list>
#include <algorithm>
#include <functional>
#include <chrono>
#include <thread>
#include <atomic>
// Functions between these run in both places; so do lambdas, wherever they are.
#ifdef __HIP__
#include <hip/hip_runtime.h>
#define DRAWN_BEGIN _Pragma("clang force_cuda_host_device begin")
#define DRAWN_END _Pragma("clang force_cuda_host_device end")
#else
#define DRAWN_BEGIN
#define DRAWN_END
#endif
using namespace std; typedef float F;
DRAWN_BEGIN
struct V{F x,y,z;constexpr V(F a=0):x(a),y(a),z(a){}constexpr V(F a,F b,F c):x(a),y(b),z(c){}};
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
// Scatter. The last bit of the sum decides what comes out, so each of these spells
// out how it's rounded: the GPU and the CPU must agree on where a stone lies.
#ifdef __HIP_DEVICE_COMPILE__
#define ROUNDED(x) asm volatile("":"+v"(x))
#else
#define ROUNDED(x) asm volatile("":"+m"(x))
#endif
// The two have different sinf()s, too, hence the sine worked out here.
static F frac(F x){ROUNDED(x);double r=x*.15915494309189535;r=(r-floor(r+.5))*2;r=r>.5?1-r:r<-.5?-1-r:r;r*=3.141592653589793;double q=r*r;
 F s=(F)(r*(1+q*(-1./6+q*(1./120+q*(-1./5040+q*(1./362880+q*(-1./39916800+q*(1./6227020800-q/1307674368000.))))))))*43758.5453f;ROUNDED(s);return s-floorf(s);}
static F scatter(F a,F b,F c){ROUNDED(a);ROUNDED(b);ROUNDED(c);return frac(fmaf(c,74.7f,fmaf(b,311.7f,a*127.1f)));}
static F rnd(F a,F b=0){ROUNDED(a);ROUNDED(b);return frac(fmaf(a,127.1f,b*311.7f));}
static F rnd2(F a,F b){ROUNDED(a);ROUNDED(b);F x=a*127.1f,y=b*311.7f;ROUNDED(x);ROUNDED(y);return frac(x+y);}// the ground's stones are laid out by this one
static F noise(V p){V i{floorf(p.x),floorf(p.y),floorf(p.z)},f=p-i;f=f*f*(V(3)-f*2.f);F r=0;for(int a=0;a<2;a++)for(int b=0;b<2;b++)for(int c=0;c<2;c++)r+=scatter(i.x+a,i.y+b,i.z+c)*(a?f.x:1-f.x)*(b?f.y:1-f.y)*(c?f.z:1-f.z);return r;}
static V hexc(unsigned h){auto f=[](int v){return v/255.f;};return V(f(h>>16&255),f(h>>8&255),f(h&255));}
struct Hit{F d;int m;};
#define U(D,MM) {F _d=(D);if(_d<r.d)r={_d,MM};}
struct Mat{V hi,mid,lo;int flags;};enum{NOINK=1,FLAT=2,EYE=4,GLOSS=8};
struct Mats{Mat a[16];int n=0;Mats(){}Mats(initializer_list<Mat>l){for(auto&m:l)push_back(m);}Mats(const Mat*b,const Mat*e){while(b<e)push_back(*b++);}void push_back(const Mat&m){a[n++]=m;}Mat&operator[](int i){return a[i];}const Mat&operator[](int i)const{return a[i];}};

// What a sample's ray met: how deep, and which part, or -1 for nothing.
struct Pix{F z;int m;};
// What paint() needs of a picture. `side` is which side the light is on, 1 for
// the right. The game turns a sprite round by mirroring it, so whatever turns is
// drawn again with -1 (its "_flip" sheet).
//   Pix hit(x,y,n)                  what's at a sample, and its normal
//   V light(x,y,q,n,side)           what depends on the light but not the team
//   V colour(x,y,q,n,lit,side,team) its colour, given that
//   bool line(q,n,e,i,j,dd)         whether it's inked, for a sample `e` that's i,j away
//   F u, int reach, bool rim        samples to a pixel; how many of them line() looks; whether moonlight catches its edge

// A sprite's canvas and its materials.
struct Stage{Mats mats;V tilt;F wx,wy,W,H;F ao=0,jump=1.5f,step=.85f,zr=70,ink=1.05f;bool rim=false;};// wx,wy: world of the canvas's top-left
struct Plain{V operator()(V,V,int,V c)const{return c;}};// no tint
struct Solid{V operator()(V,V bg,F)const{return bg;}};// no glass
// A stage with its shape, map(p,glass); its tint(p,n,material,colour); and its
// glass(n,behind,side), which is material 0.
template<class Map,class Tint,class Glass>struct Scene:Stage{Map map;Tint tint;Glass glass;static constexpr bool GLASS=!is_same<Glass,Solid>::value;
 F u,sc;int reach,r2,r3;V vx,vy,vz;// samples to a pixel, and one's size; ink's reach in samples; the view's axes
 Scene(const Stage&s,Map m,Tint t,Glass g):Stage(s),map(m),tint(t),glass(g){auto v=[&](V p){return roty(rotx(p,tilt.x),tilt.y);};vx=v(V(1,0,0));vy=v(V(0,1,0));vz=v(V(0,0,1));}
 void scale(F k){u=k;sc=1/u;reach=max(1,(int)(u*ink));r2=max(1,(int)(u*.32f));r3=max(1,(int)(u*.72f));}
 V view(V p)const{return vx*p.x+vy*p.y+vz*p.z;}// world -> model
 Hit M(V p,bool g)const{return map(view(p),g);}
 V N(V p,bool g)const{F e=.03f,d[3];for(int i=0;i<3;i++){d[i]=0;for(int s=1;s>=-1;s-=2)d[i]+=s*M(p+V(i==0?e*s:0,i==1?e*s:0,i==2?e*s:0),g).d;}return nrm(V(d[0],d[1],d[2]));}
 bool march(V o,V d,F tm,F&t,int&m,bool g)const{for(int i=0;i<260&&t<tm;i++){Hit q=M(o+d*t,g);if(q.d<.012f){m=q.m;return true;}t+=max(q.d*step,.01f);}return false;}
 V eye(int x,int y)const{return V(wx+(x+.5f)*sc,wy-(y+.5f)*sc,zr);}
 Pix hit(int x,int y,V&n)const{F t=0;int m;V o=eye(x,y);if(!march(o,V(0,0,-1),zr*2,t,m,GLASS))return{-999,-1};n=N(o-V(0,0,t),GLASS);return{o.z-t,m};}
 V shade(V p,int m,V n,F side)const{V L=nrm(V(side*.50f,.80f,.62f)),EL=nrm(V(side*.10f,.42f,.86f)),cd(0,0,1);const Mat&k=mats[m];if(k.flags&FLAT)return tint(view(p),n,m,k.mid);
  if(k.flags&EYE){V r=n*(2*n.z)-cd;return dot(r,EL)>.945f?V(.96f):k.mid;}
  F d=dot(n,L);F t=.25f;int mm;bool sh=d>0&&march(p+n*.35f,L,60,t,mm,false);bool dark=d<.10f||sh;
  V c=dark?tint(view(p),n,m,k.lo):mix(tint(view(p),n,m,k.mid),tint(view(p),n,m,k.hi),cl((d-.10f)*1.1f));
  if((k.flags&GLOSS)&&!sh){V r=n*(2*n.z)-cd;if(dot(r,nrm(V(side*.42f,.72f,.55f)))>.955f)c=mix(c,V(1),.75f);}
  if(ao>0){F a=0;for(int i=1;i<=3;i++){F r=i*ao;a+=cl((r-M(p+n*r,false).d)/r)/i;}c=mix(c,c*V(.42f,.38f,.55f),cl(a*.45f));}return c;}
 V light(int x,int y,Pix q,V n,F side)const{V p=eye(x,y);F t=p.z-q.z;p.z=q.z;
  if(GLASS&&q.m==0){V bg=hexc(0x24486e);int m2;V o=eye(x,y);if(march(o,V(0,0,-1),zr*2,t,m2,false)){V p2=o-V(0,0,t);bg=shade(p2,m2,N(p2,false),side);}return glass(n,bg,side);}
  return shade(p,q.m,n,side);}
 V colour(int,int,Pix,V,V lit,F,int)const{return lit;}
 bool line(Pix q,V n,Pix e,int i,int j,int dd)const{if((mats[q.m].flags|mats[e.m].flags)&NOINK)return false;
  if(dd<=r3*r3&&e.z-q.z>jump+min(fabsf(n.x*i*sc-n.y*j*sc)/max(n.z,.12f)*1.5f,18.f))return true;
  return dd<=r2*r2&&e.m!=q.m;}
};
template<class Map,class Tint=Plain,class Glass=Solid>static Scene<Map,Tint,Glass>scene(const Stage&s,Map m,Tint t=Tint(),Glass g=Glass()){return{s,m,t,g};}

struct Rgba{unsigned char r,g,b,a;};
DRAWN_END
#ifdef __HIP__
static void gpu(hipError_t e){if(e!=hipSuccess){fprintf(stderr,"GPU: %s. render.sh --cpu does without it.\n",hipGetErrorString(e));exit(1);}}
// The desktop is on this GPU too, so its work goes first.
static hipStream_t queue(){static hipStream_t s=[]{hipStream_t q;int lo,hi;gpu(hipDeviceGetStreamPriorityRange(&lo,&hi));gpu(hipStreamCreateWithPriority(&q,hipStreamNonBlocking,lo));return q;}();return s;}
template<class Fn>__global__ void kernel(Fn f,int x0,int y0,int x1,int y1){int x=x0+blockIdx.x*blockDim.x+threadIdx.x,y=y0+blockIdx.y*blockDim.y+threadIdx.y;if(x<x1&&y<y1)f(x,y);}
template<class Fn>static void go(const Fn&f,int x0,int y0,int x1,int y1){kernel<Fn><<<dim3((x1-x0)/8+1,(y1-y0)/8+1),dim3(8,8),0,queue()>>>(f,x0,y0,x1,y1);gpu(hipGetLastError());gpu(hipStreamSynchronize(queue()));}
static double longest=0;// ms, of any one dispatch
// Does f(x,y) for every sample, a tile at a time, each meant to take about 4 ms: a
// long dispatch would stall the desktop, and a very long one makes the driver
// reset the GPU.
template<class Fn>static void each(int w,int h,const Fn&f){static double rate=0;// samples per microsecond; measured as it goes
 if(!rate){go(f,0,0,0,0);rate=8;}// the first does nothing but load it
 for(int x=0,W=min(w,2048);x<w;x+=W)for(int y=0;y<h;){int X=min(w,x+W),Y=min(h,y+max(8,(int)(min(rate*4000,262144.)/W)&~7));auto t0=chrono::steady_clock::now();
  go(f,x,y,X,Y);double us=chrono::duration<double,micro>(chrono::steady_clock::now()-t0).count();longest=max(longest,us/1000);rate=min(rate*2,max(.5,(X-x)*(double)(Y-y)/us));y=Y;}}
// Room for n of something where it's drawn, kept from one picture to the next.
template<class T>struct Buf{T*p=nullptr;size_t n=0;T*need(size_t k){if(k>n){if(p)gpu(hipFree(p));gpu(hipMalloc(&p,k*sizeof(T)));n=k;}return p;}void read(T*to,size_t k){gpu(hipMemcpy(to,p,k*sizeof(T),hipMemcpyDeviceToHost));}};
#define DRAWN __host__ __device__
#else
template<class Fn>static void each(int w,int h,const Fn&f){
 #pragma omp parallel for schedule(dynamic,6)
 for(int y=0;y<h;y++)for(int x=0;x<w;x++)f(x,y);}
template<class T>struct Buf{vector<T>v;T*need(size_t k){if(k>v.size())v.resize(k);return v.data();}void read(T*to,size_t k){memcpy(to,v.data(),k*sizeof(T));}};
#define DRAWN
#endif
struct Img{int w,h;vector<Rgba>px;};
// Which of a shape's pictures to draw: its light's side, its team, and where it goes.
struct Sheet;struct Take{F side;int team;Sheet*to;};
static void put(const Take&,Img&&);
// Draws a picture W by H, once for each take. The takes share its outline, and
// those lit from the same side its shadows, which is most of the work.
template<class S>static void paint(const S&s,int W,int H,const vector<Take>&takes){if(takes.empty())return;const int A=3;int w=W*A,h=H*A;size_t n=(size_t)w*h;const V INK=hexc(0x140f26),MOON=hexc(0xdfe6ff);
 static Buf<Pix>B;static Buf<V>NB,LB;static Buf<unsigned char>IB;static Buf<Rgba>OB;Pix*g=B.need(n);V*nn=NB.need(n),*lit=LB.need(n);unsigned char*inked=IB.need(n);Rgba*o=OB.need(W*H);
 each(w,h,[=]DRAWN(int x,int y){V v;g[y*w+x]=s.hit(x,y,v);nn[y*w+x]=v;});
 int R=s.reach;F u=s.u;
 each(w,h,[=]DRAWN(int x,int y){Pix q=g[y*w+x];V v=nn[y*w+x];bool ink=false;
  for(int j=max(-R,-y);j<=min(R,h-1-y)&&!ink;j++)for(int i=max(-R,-x);i<=min(R,w-1-x);i++){int dd=i*i+j*j;if(dd>R*R)continue;Pix e=g[(y+j)*w+x+i];if(e.m<0)continue;if(q.m<0||s.line(q,v,e,i,j,dd)){ink=true;break;}}
  inked[y*w+x]=ink;});
 // Moonlight on a unit's own edge, just inside its ink, on the side that faces the moon.
 bool rim=s.rim;int far=max(1,(int)(u*1.15f));F lit_side=0;
 for(const Take&t:takes){F side=t.side;int team=t.team;
  if(side!=lit_side){lit_side=side;each(w,h,[=]DRAWN(int x,int y){int k=y*w+x;if(g[k].m>=0&&!inked[k])lit[k]=s.light(x,y,g[k],nn[k],side);});}
  each(W,H,[=]DRAWN(int X,int Y){V a(0);F c=0;for(int j=0;j<A;j++)for(int i=0;i<A;i++){int x=X*A+i,y=Y*A+j,k=y*w+x;if(inked[k]){a=a+INK;c+=1;continue;}if(g[k].m<0)continue;
    V v=s.colour(x,y,g[k],nn[k],lit[k],side,team);
    if(rim)for(int r=1;r<=far;r++){int ex=x+(int)roundf(side*.75f*r),ey=y-(int)roundf(.66f*r);if(ex<0||ey<0||ex>=w||ey>=h||g[ey*w+ex].m<0){v=mix(v,MOON,.8f);break;}}
    a=a+v;c+=1;}
   if(c>0)a=a*(1/c);o[Y*W+X]={(unsigned char)(255*cl(a.x)),(unsigned char)(255*cl(a.y)),(unsigned char)(255*cl(a.z)),(unsigned char)(255*c/(A*A))};});
  Img m{W,H,vector<Rgba>(W*H)};OB.read(m.px.data(),W*H);put(t,std::move(m));}}

// Where pictures go: a folder of sheets, or for a preview one PNG with a single
// sheet, or just some of its frames.
static string OUT,PICK;static vector<int>FRAMES;static bool found=false;static atomic<bool>failed{false};
static vector<thread>saving;
// Frames laid out in rows of `cols` and saved as one PNG.
struct Sheet{string name;int cols;int next=0;vector<Img>f;Sheet(string n,int c):name(n),cols(c){}Sheet(const Sheet&)=delete;
 // Whether to draw the next frame.
 bool wants(){int k=next++;if(PICK.empty())return true;return name==PICK&&(FRAMES.empty()||find(FRAMES.begin(),FRAMES.end(),k)!=FRAMES.end());}
 ~Sheet(){if(f.empty())return;found=true;string out=PICK.empty()?OUT+"/"+name+".png":OUT;saving.emplace_back([f=std::move(f),cols=cols,out]{int fw=f[0].w,fh=f[0].h,rows=((int)f.size()+cols-1)/cols,W=fw*min(cols,(int)f.size()),H=fh*rows;vector<Rgba>I(W*H,Rgba{0,0,0,0});
  for(size_t k=0;k<f.size();k++)for(int y=0;y<fh;y++)memcpy(&I[(k/cols*fh+y)*W+k%cols*fw],&f[k].px[y*fw],fw*sizeof(Rgba));
  string cmd="ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -s "+to_string(W)+"x"+to_string(H)+" -i - \""+out+"\"";FILE*p=popen(cmd.c_str(),"w");fwrite(I.data(),sizeof(Rgba),I.size(),p);if(pclose(p)){fprintf(stderr,"can't write %s\n",out.c_str());failed=true;return;}printf("%s\n",out.c_str());});}};
static void put(const Take&t,Img&&m){t.to->f.push_back(std::move(m));}
// The takes whose sheets want this frame.
static vector<Take>wanted(initializer_list<Take>l){vector<Take>r;for(const Take&t:l)if(t.to->wants())r.push_back(t);return r;}
template<class S>static void render(S s,F scale,initializer_list<Take>l){s.scale(scale*3);paint(s,lroundf(s.W*scale),lroundf(s.H*scale),wanted(l));}
// A sheet for a sprite that turns, and its "_flip" twin.
struct Pair{Sheet a,b;Pair(string n,int cols):a(n,cols),b(n+"_flip",cols){}template<class S>void add(const S&s,F scale){render(s,scale,{{1,0,&a},{-1,0,&b}});}};
struct One{Sheet a;One(string n,int cols):a(n,cols){}template<class S>void add(const S&s,F scale){render(s,scale,{{1,0,&a}});}};
// A preview needs only one sprite, so render.sh names it in ONLY and the rest
// aren't compiled, which is most of the wait. `name` is what a sprite's sheets start with.
#ifndef ONLY
#define ONLY ""
#endif
static constexpr bool only(const char*name){const char*o=ONLY;if(!*o)return true;while(*name)if(*name++!=*o++)return false;return true;}
#define SPRITE(name) if constexpr(only(name))
// Usage: <folder>, or for a preview <file.png> <sheet> [frame]...
static chrono::steady_clock::time_point began;
static void start(int c,char**v){began=chrono::steady_clock::now();if(c<2){fprintf(stderr,"see render.sh\n");exit(2);}OUT=v[1];if(c>2)PICK=v[2];for(int i=3;i<c;i++)FRAMES.push_back(atoi(v[i]));}
static int finish(){for(auto&t:saving)t.join();
 if(getenv("ART_TIMES")){fprintf(stderr,"drew in %.2f s\n",chrono::duration<double>(chrono::steady_clock::now()-began).count());
#ifdef __HIP__
  fprintf(stderr,"longest GPU dispatch: %.1f ms\n",longest);
#endif
 }
 if(!PICK.empty()&&!found){fprintf(stderr,"no sheet called %s%s\n",PICK.c_str(),FRAMES.empty()?"":" with those frames");return 1;}return failed;}
