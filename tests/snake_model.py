# snake_model.py SEED STEPS - an independent model of apps/snake (same RNG,
# food placement, rules and autopilot); run.sh compares it with snake --test
import sys
M=2**64-1
W,H=32,24
class R:
    def __init__(s,seed):
        x=seed; s.s=[]
        for _ in range(4):
            x=(x+0x9E3779B97F4A7C15)&M; z=x
            z=((z^(z>>30))*0xBF58476D1CE4E5B9)&M; z=((z^(z>>27))*0x94D049BB133111EB)&M
            s.s.append(z^(z>>31))
    def next(s):
        rot=lambda v,k:((v<<k)|(v>>(64-k)))&M
        a=s.s; r=(rot((a[1]*5)&M,7)*9)&M; t=(a[1]<<17)&M
        a[2]^=a[0]; a[3]^=a[1]; a[1]^=a[2]; a[0]^=a[3]; a[2]^=t; a[3]=rot(a[3],45); return r
    def range(s,n):
        while True:
            m=s.next()*n; lo=m&M
            if lo>=n: return m>>64
            if lo>=(2**64-n)%n: return m>>64
def run(seed,steps):
    rng=R(seed); body=[(14,12),(15,12),(16,12)]  # tail..head
    d=1; DX=[0,1,0,-1]; DY=[-1,0,1,0]; score=0; over=False
    def food():
        free=[(x,y) for y in range(H) for x in range(W) if (x,y) not in body]
        if not free: return None
        k=rng.range(len(free)); return free[k]
    f=food(); n=0
    while n<steps and not over:
        hx,hy=body[-1]; best=d; bd=1<<30
        for c in range(4):
            if c==(d^2): continue
            x,y=hx+DX[c],hy+DY[c]
            if 0<=x<W and 0<=y<H and (x,y) not in body:
                dist=abs(x-f[0])+abs(y-f[1])
                if dist<bd: bd=dist; best=c
        if best!=d and best!=(d^2): d=best
        nx,ny=hx+DX[d],hy+DY[d]; n+=1
        if not(0<=nx<W and 0<=ny<H): over=True; break
        eat=(nx,ny)==f
        if not eat: body.pop(0)
        if (nx,ny) in body: over=True; break
        body.append((nx,ny))
        if eat:
            score+=1
            if len(body)==W*H: over=True
            else: f=food()
    print(f"steps {n}  score {score}  length {3+score}  {'over' if over else 'playing'}")
run(int(sys.argv[1]),int(sys.argv[2]))
