?- unify_with_occurs_check(X, f(X)).
?- X = Y, unify_with_occurs_check(Y, f(X)).
?- unify_with_occurs_check(p(X, Y), p(Y, f(X))).
?- unify_with_occurs_check(p(X, X), p(Y, a)).
?- (unify_with_occurs_check(p(Y, X), p(a, f(X))); Y = b), var(X).
