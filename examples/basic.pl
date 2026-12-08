append([], Ys, Ys).
append([X|Xs], Ys, [X|Zs]) :- append(Xs, Ys, Zs).

member(X, [X|_]).
member(X, [_|T]) :- member(X, T).

?- append([1,2], [3], L).
?- append(X, Y, [a,b]).
?- member(Z, [p,q,r]), Z \= q.
