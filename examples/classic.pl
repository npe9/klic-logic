append([], Ys, Ys).
append([X|Xs], Ys, [X|Zs]) :- append(Xs, Ys, Zs).

nrev([], []).
nrev([H|T], R) :- nrev(T, RT), append(RT, [H], R).

len([], 0).
len([_|T], N) :- len(T, M), N is M + 1.

max(X, Y, X) :- X >= Y, !.
max(_, Y, Y).

classify(N, neg) :- N < 0, !.
classify(0, zero) :- !.
classify(_, pos).

sel(X, [X|T], T).
sel(X, [H|T], [H|R]) :- sel(X, T, R).

perm([], []).
perm(L, [H|T]) :- sel(H, L, R), perm(R, T).

range(L, H, []) :- L > H, !.
range(L, H, [L|T]) :- L1 is L + 1, range(L1, H, T).

queens(N, Qs) :- range(1, N, Ns), perm(Ns, Qs), safe(Qs).
safe([]).
safe([Q|Qs]) :- noattack(Q, Qs, 1), safe(Qs).
noattack(_, [], _).
noattack(Q, [Q1|Qs], D) :-
    Q =\= Q1 + D, Q =\= Q1 - D, D1 is D + 1, noattack(Q, Qs, D1).

fact(0, 1) :- !.
fact(N, F) :- N1 is N - 1, fact(N1, F1), F is N * F1.

edge(a,b). edge(b,c). edge(c,d). edge(b,d).
path(X,Y) :- edge(X,Y).
path(X,Y) :- edge(X,Z), path(Z,Y).

?- nrev([1,2,3,4,5], R).
?- len([a,b,c], N).
?- max(3, 7, M), max(9, 2, M2).
?- classify(-5, A), classify(0, B), classify(8, C).
?- findall(Y, path(a, Y), L).
?- findall(X-Y, (edge(X,Y), \+ Y = d), L).
?- (edge(a, Q) -> R = yes(Q) ; R = no).
?- (edge(z, Q) -> R = yes(Q) ; R = no).
?- queens(6, Qs).
?- fact(10, F).
?- foo(1).
?- X is 3 // 0.
