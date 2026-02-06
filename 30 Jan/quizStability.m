clear all
syms x10 x20 t real
syms s complex
x0 = [x10; x20] % initial condition
%[text] $\\dot{x} = Ax$
%%
%[text] ## System 1
%[text] $\\ddot{q}+2ab\\dot{q}+b^2=0$
clear a b; syms a b
a = 0
b = 0
%[text] Based on AM equation 7.23, where they choose $x\_1 = q$ and $x\_2 = \\dot{q}/b$, hence we cannot set $b = 0$ with their choice of states and model (there will be a divide by zero, which is not allowed)
% A = [0 b; -b -2*a*b] 
%[text] Better to use $x\_1 = q$ and $x\_2 = \\dot{q}$, then we can use this model for any choice of $a$ and $b$
A = [0 1; -b^2 -2*a*b] 
jordanA = jordan(A)
%[text] Characteristic polynomial is $p(s) = \\mathrm{det}(sI-A)$ 
p(s) = collect(det(s*eye(2)-A)) % characteristic polynomial
%[text] Eigenvalues are roots of characteristic polynomial, i.e.
%[text] $\\sigma(A) = \\{\\lambda: p(\\lambda) = 0\\}$
eigs = eig(A) % eigenvalues
%simplify(eig(A))
%[text] Initial condition response
%[text] $x(t) = e^{At}x\_0$
x(t) = expm(A*t)*x0 % initial condition response
%xinf = limit(x,t,inf) % limit as t tends to infinity
%%
%[text] ## System 2
%[text] $\\dot{x}\_1 = c x\_1 + dx\_2$
%[text] $\\dot{x}\_2 = ex\_2$ 
clear c d e; syms c d e real
%c = xxx
%d = xxx
%e = xxx
assume(c*e>0)
%assume(c*e==0)
A = [c d; 0 e]
jordanA = jordan(A)
p(s) = collect(det(s*eye(2)-A)) % characteristic polynomial
eigs = eig(A) % eigenvalues
%simplify(eig(A))
x(t)=expm(A*t)*x0 % initial condition response
xinf = limit(x,t,inf) % limit as t tends to infinity

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline","rightPanelPercent":40}
%---
