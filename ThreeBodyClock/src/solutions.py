"""Build high precision reference states. See README for sources and units."""
from pathlib import Path
import numpy as np
from scipy.integrate import solve_ivp
from scipy.optimize import root
from math import sqrt, pi

OUT=Path(__file__).resolve().parents[1]/'package'
opt=dict(method='DOP853',rtol=3e-14,atol=1e-15)

def gravity(t,s):
    p=s[:9].reshape(3,3)
    d=np.roll(p,-1,axis=0)-p
    f=d/np.linalg.norm(d,axis=1)[:,None]**3
    return np.r_[s[9:],(f-np.roll(f,1,axis=0)).ravel()]

def spatial(p,q,guess):
    # Symmetric pair ±r on a rotating diameter at z. Third mass at -2z.
    # Find a simultaneous r,z turning point after 1/4 vertical cycle.
    def shoot(x):
        L,u=x
        def field(t,s):
            r,z,a,b,theta=s
            k=(r*r+9*z*z)**(-1.5)
            return a,b,L*L/r**3-.25/r**2-r*k,-3*z*k,L/r**2
        def turn(t,s):return s[3]
        turn.terminal=True
        sol=solve_ivp(field,[0,5],[1,0,0,u,0],events=turn,**opt)
        end=sol.y[:,-1]
        return end[2],end[4]*2/pi-p/q,sol.t[-1]*4*q
    fit=root(lambda x:shoot(x)[:2],guess,tol=1e-12)
    assert max(abs(fit.fun))<1e-11
    L,u=fit.x
    return shoot(fit.x)[2],[1,0,0,-1,0,0,0,0,0,0,L,u,0,-L,u,0,0,-2*u]

def line(x,y,T):
    return T,[-1,0,0,1,0,0,0,0,0,x,y,0,x,y,0,-2*x,-2*y,0]

def central(triangle):
    p=np.array([[1,0,0],[-.5,sqrt(.75),0],[-.5,-sqrt(.75),0]] if triangle
               else [[1,0,0],[-1,0,0],[0,0,0]])
    mu,e=(1/sqrt(3),.29) if triangle else (1.25,.39)
    v=np.cross([0,0,sqrt(mu*(1-e))],p)
    return 2*pi/sqrt(mu*(1+e)**3),np.r_[p.ravel(),v.ravel()]

def build(key,params):
    T,initial=params
    sol=solve_ivp(gravity,[0,T],initial,t_eval=np.linspace(0,T,193),**opt)
    error=max(abs(sol.y[:,-1]-initial))
    p=sol.y[:9].T.reshape(-1,3,3)
    radius=np.max(np.linalg.norm(p,axis=2))
    assert sol.success and error<2e-6 and np.linalg.matrix_rank(p.reshape(-1,3))==(3 if key.startswith('space') else 2)
    print(key,round(T,6),'closure %.3g'%error,'radius %.3f'%radius,flush=True)
    # Save little endian IEEE-754 binary32. Records contain phase-space data only.
    data=np.r_[T,radius,sol.y[:,:-1].T.ravel()]
    (OUT/(key+'.orb')).write_bytes(data.astype('<f4').tobytes())

if __name__=='__main__':
    build('space11',spatial(1,1,[.63,.58]))
    build('space34',spatial(3,4,[.9,.42]))
    build('space43',spatial(4,3,[.421,.623]))
    build('eight',(6.32591398,[-.97000436,.24308753,0,.97000436,-.24308753,0,0,0,0,
        .466203685,.43236573,0,.466203685,.43236573,0,-.93240737,-.86473146,0]))
    build('lagrange',central(True))
    build('euler',central(False))
    build('butterfly',line(.3068934204607443,.1255065670161311,6.234674838697238))
    build('yin',line(.5139385374603544,.304735919346861,17.32883401860571))
