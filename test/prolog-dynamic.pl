:- dynamic item/1.
item(a).
item(b).

?- asserta(item(first)), assertz(item(last)), findall(X, item(X), L).
?- item(X), (X = first -> assertz(item(new)), retract(item(b)); true).
?- findall(X, item(X), L).

?- (assertz(item(persisted)), fail; true).
?- catch((assertz(item(caught)), throw(ball)), ball, true).
?- retract(item(X)).
?- item(_).

:- dynamic rule/1.
value(3).
value(5).
?- assertz((rule(X) :- value(X))), var(X).
?- findall(X, rule(X), L).
?- retract((rule(X) :- value(X))), var(X).
?- rule(_).

?- assertz(value(7)).
?- retract(value(_)).
?- findall(X, value(X), L).
