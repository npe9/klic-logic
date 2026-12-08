:- op(550, xfy, joins).
a joins b joins c.
?- X joins b joins c.
?- joins(a, joins(b, c)).
:- op(550, yfx, joins).
d joins e joins f.
?- d joins e joins X.
?- joins(joins(d, e), f).
:- op(300, fy, [mark, wrap]).
mark mark a.
wrap b.
?- mark X.
?- wrap X.
:- op(0, xfx, joins).
?- joins(a, joins(b, c)).
:- op(1201, xfx, ignored).
:- op(300, unknown, ignored).
:- op(300, fy, [other|bad]).
:- op(300, fx, '?-').
?- wrap X.
