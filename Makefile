CC = gcc
CFLAGS = -Wall -Wextra -O2
SRC = src
BISON_CMD = bison -dy -Wall -o $(SRC)/y.tab.c $(SRC)/parser.y

all: btl

ifeq ($(filter grouped-target,$(.FEATURES)),grouped-target)
$(SRC)/y.tab.c $(SRC)/y.tab.h &: $(SRC)/parser.y $(SRC)/symbols.h
	$(BISON_CMD)
else
$(SRC)/y.tab.c: $(SRC)/parser.y $(SRC)/symbols.h
	$(BISON_CMD)

$(SRC)/y.tab.h: $(SRC)/y.tab.c
	@if test ! -f $@; then \
		rm -f $(SRC)/y.tab.c; \
		$(MAKE) $(SRC)/y.tab.c; \
	fi
endif

$(SRC)/lex.yy.c: $(SRC)/lexer.l $(SRC)/y.tab.h
	flex -o $(SRC)/lex.yy.c $(SRC)/lexer.l

btl: $(SRC)/y.tab.c $(SRC)/lex.yy.c $(SRC)/main.c $(SRC)/symbols.c $(SRC)/symbols.h
	$(CC) $(CFLAGS) -o $@ $(SRC)/lex.yy.c $(SRC)/y.tab.c $(SRC)/main.c $(SRC)/symbols.c

test: btl
	./scripts/run-tests.sh

clean:
	rm -f btl $(SRC)/y.tab.c $(SRC)/y.tab.h $(SRC)/lex.yy.c $(SRC)/parser.tab.c $(SRC)/parser.tab.h

.PHONY: all clean test
