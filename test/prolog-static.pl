edge(a,b).
edge(b,c).
edge(b,d).
edge(c,e).

path(X,Y) :- edge(X,Y).
path(X,Y) :- edge(X,Z), path(Z,Y).

prefer(X) :- path(a,X), !.
report(X) :- path(a,X), write(X), nl.
bounce(X,Y) :- bridge(X,Y).
choose(X,f(X)).
choose(ok,ok).
text("quoted", string).
text(2.5, float).
zero.
