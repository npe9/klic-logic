tag("a b", string).
tag(1.5, float).
tag(1, integer).
tag(_, default).

?- tag("a b", X).
?- tag(1.5, X).
?- tag(1, X).
?- tag("missing", X).
?- X = "quoted \"text\"", string(X), X == "quoted \"text\"".
?- X = 1.25, float(X), number(X), \+ integer(X).
?- 1 = 1.0.
?- 1 =:= 1.0.
?- 1.5 < 2.
?- 2 =\= 2.0.
?- X is (1.5 + 2) * 2 - 1.
?- X is 3 / 2.
?- X is -1.25 + 0.5.
?- X is 1 / 0.0.
?- catch(throw("value"), "value", true).
?- X is 1.0e308 * 2.
?- tag("a", X).
