:- table path/2.
path(X, Y) :- path(X, Z), edge(Z, Y).
path(X, Y) :- edge(X, Y).
edge(a, b).
edge(b, c).
edge(c, a).
edge(a, b).
edge(z).

?- findall(X, path(a, X), L).
?- path(a, absent).
?- path(X, X).
edge(c, d).
?- findall(X, path(a, X), L).
?- (path(a, X), !).
:- table unsupported/0.
unsupported :- write(wrong).
?- unsupported.
:- table unsafe/1.
unsafe(_).
?- unsafe(a).
:- dynamic changing/1.
changing(a).
:- table depends/1.
depends(X) :- changing(X).
?- depends(a).
?- edge(z).
