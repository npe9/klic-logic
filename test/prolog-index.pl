p(a, first).
p(_, wildcard).
p(b, second).
p(a, third).
p(f(X), X).

q(a, first).
q(_, wildcard) :- !.
q(a, unreachable).

?- p(a, X).
?- p(f(nested), X).
?- p(Z, X).
?- Z = b, p(Z, X).
?- q(a, X).
p(a, added).
?- p(a, X).
