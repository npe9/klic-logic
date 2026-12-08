?- path(a,X).
?- findall(X, path(a,X), L).
?- prefer(X).
?- report(X).
?- with_occurs_check(choose(X,X)).
?- text("quoted", T).
?- text(2.5, T).
?- zero.
:- dynamic bridge/2.
bridge(a,next).
?- bounce(a,Y).
path(X,Y) :- bridge(X,Y).
?- path(a,X).
:- table edge/2.
?- edge(a,X).
