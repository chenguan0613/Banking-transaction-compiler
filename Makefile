CC = gcc
CFLAGS = -Wall -Wextra -O2

all: btl

parser.tab.c parser.tab.h: parser.y symbols.h
	bison -d -Wall -o parser.tab.c parser.y

lex.yy.c: lexer.l parser.tab.h
	flex -o lex.yy.c lexer.l

btl: parser.tab.c lex.yy.c main.c symbols.c symbols.h
	$(CC) $(CFLAGS) -o $@ parser.tab.c lex.yy.c main.c symbols.c

clean:
	rm -f btl parser.tab.c parser.tab.h lex.yy.c

.PHONY: all clean
