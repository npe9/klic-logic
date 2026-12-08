choose(X, f(X)).
choose(a, a).
choose(b, b).
hidden :- X = f(X).
ordinary :- X = f(X), nonvar(X).

?- ordinary.
?- with_occurs_check(ordinary).
?- with_occurs_check(X = f(X)).
?- with_occurs_check((X = Y, X = f(Y))).
?- with_occurs_check(choose(X, X)).
?- with_occurs_check((choose(X, X), !)).
?- with_occurs_check((X \= f(X), var(X))).
?- with_occurs_check(\+ hidden).
?- with_occurs_check(findall(X, choose(X, X), L)).
?- ordinary.
