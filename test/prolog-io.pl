?- write(hello), put_code(33), nl.
?- (write(first), nl, fail; write(second), nl).
?- (write(left), fail -> write(wrong); write(right)), nl.
?- catch((write(before), throw(oops)), oops, write(after)), nl.
?- \+ (write(negated), nl, fail).
?- findall(X, ((X = a; X = b), write(X)), L), nl.
:- op(500, xfy, links).
?- write('reading'), nl, read(X).
one links two.
?- read(f(X)), var(X).
f(Fresh).
?- read(unmatched).
different.
?- write(after_failed_read), nl.
?- get_code(C).
Z?- read(X), get_code(C).
