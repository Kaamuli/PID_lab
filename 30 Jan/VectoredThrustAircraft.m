clear all
%[text] ## Open-loop stability of a vectored thrust aircraft
%[text] A vectored thrust aircraft can be described as in Example 3.12 in Astrom and Murray, i.e. the set of coupled differential equations
%[text] $m\\ddot{p\_1} = -mg\\sin\\theta -c\\dot{p\_1}+u\_1\\cos\\theta-u\_2\\sin\\theta$
%[text] $m\\ddot{p\_2}=mg(\\cos\\theta-1)-c\\dot{p\_2}+u\_1\\sin\\theta+u\_2\\cos\\theta$
%[text] $J\\ddot{\\theta} = ru\_1$
%[text] where $u=\[u\_1\\ u\_2\]^T$ is the control input. The measured output 
%[text] $y=\[p\_1\\ p\_2\\ \\theta\]^T$ 
%[text] is the position and orientation of the centre of mass of the aircraft.
%%
%[text] ### Convert the above equations into an equivalent state space form
%[text] $\\dot{x} = f(x,u)$
%[text] $y = h(x,u)$
syms p1 p2 theta m g c J r u1 u2 x0_1 x0_2 t real
syms p1_d p2_d theta_d real % derivatives of p1 p2 theta

x = [p1; p2; theta; p1_d; p2_d; theta_d]
u = [u1; u2]
f = [p1_d;
     p2_d;
     theta_d;
    -g*sin(theta)-c*p1_d/m+u1*cos(theta)/m-u2*sin(theta)/m;
    g*(cos(theta)-1)-c*p2_d/m+u1*sin(theta)/m+u2*cos(theta)/m;
    r/J*u1]
h = [p1; p2; theta]
%[text] The above expression for $f$ can be compared against equation 6.12 in Astrom and Murray.
%%
%[text] ### Compute equilibrium state if $u=0$
%[text] Solve for $x$ in $f(x,0) = 0$
xeq = solve(subs(f,u,zeros(2,1)) == 0,x)
%%
%[text] ### Linearize the above nonlinear model about $(x\_e,u\_e)=0$ to get the linearized state-space model
%[text] $\\dot{x} = Ax+Bu$
%[text] $y = Cx$
%[text] Compute Jacobians as general functions of $x$ and $u$:
Axu = jacobian(f,x)
Bxu = jacobian(f,u)
C = jacobian(h,x)
D = jacobian(h,u)
%[text] Evaluate Jacobians at $(x,u)=(0,0$) to get same dynamics matrix as in Example 6.4 in Astrom and Murray:
A = subs(Axu,[x; u],zeros(8,1))
B = subs(Bxu,[x; u],zeros(8,1))
%%
%[text] ### Explore the stability of the origin of the open-loop system
%[text] Compute eigenvalues of dynamics matrix
eigs = eig(A)
%[text] Compute Jordan form of dynamics matrix
jordanA = jordan(A) 
%[text] Note that one of the Jordan blocks associated with three of the eigenvalues at $0$ is not scalar, hence the origin is unstable. To verify, we compute initial condition response $x(t) = e^{At}x\_0$ from a non-zero initial condition $x\_0$
x0 = ones(6,1)
eAt = expm(jordan(A)*t)
x(t) = eAt*x0
xinf = limit(x,t,inf) % limit as t tends to infinity

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline","rightPanelPercent":40}
%---
