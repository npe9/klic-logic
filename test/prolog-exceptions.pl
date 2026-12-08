?- catch(throw(oops), oops, true).
?- catch((X = inner, throw(error(X))), error(Y), X = outer).
?- catch((X = a; throw(oops); X = unreachable), oops, X = recovered).
?- catch((throw(oops); X = unreachable), oops, (X = first; X = second)).
?- catch(catch(throw(oops), different, fail), oops, true).
?- catch(catch(throw(oops), oops, throw(next)), next, true).
?- catch((throw(oops) -> fail; fail), oops, true).
?- catch(\+ throw(oops), oops, true).
?- catch(findall(X, (X = a; throw(oops)), L), oops, L = recovered).
?- catch((X = a, throw(pair(Y,Y))), pair(U,V), (var(X), U == V, U = new, var(Y))).
?- catch((X = a; X = b), any, fail).
?- (catch(throw(oops), oops, !), fail; true).
?- catch(throw(ball), other, fail).
