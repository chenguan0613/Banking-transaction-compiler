%option noyywrap yylineno
%x COMMENT

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "y.tab.h"

int lexical_errors = 0;

static char *copy_text(const char *s)
{
    size_t n = strlen(s) + 1;
    char *copy = (char *)malloc(n);
    if (copy == NULL) {
        fprintf(stderr, "out of memory\n");
        exit(2);
    }
    memcpy(copy, s, n);
    return copy;
}

static void lexical_error(const char *message)
{
    fprintf(stderr, "Lexical error at line %d: %s\n", yylineno, message);
    lexical_errors++;
}
%}

DIGIT    [0-9]
INTEGER  (0|[1-9][0-9]*)
MONEY    (0|[1-9][0-9]*)\.[0-9]{1,2}
IDENT    [A-Za-z_][A-Za-z0-9_]*
%%

[ \t\r\n]+          ;
"//"[^\n]*           ;
"/*"                BEGIN(COMMENT);

<COMMENT>"*/"       BEGIN(INITIAL);
<COMMENT>\n         ;
<COMMENT>.          ;
<COMMENT><<EOF>>    {
                        lexical_error("unterminated block comment");
                        BEGIN(INITIAL);
                        return 0;
                    }

"account"           return ACCOUNT;
"int"               return INT;
"money"             return MONEY;
"bool"              return BOOL;
"deposit"           return DEPOSIT;
"withdraw"          return WITHDRAW;
"balance"           return BALANCE;
"if"                return IF;
"else"              return ELSE;
"while"             return WHILE;
"true"              return TRUE;
"false"             return FALSE;

"=="                return EQ;
"!="                return NE;
"<="                return LE;
">="                return GE;
"&&"                return AND;
"||"                return OR;

"0"[0-9]+           {
                        lexical_error("integer literal must not have leading zeros");
                        return 0;
                    }
{MONEY}             return MONEY_LIT;
{INTEGER}           return INT_LIT;
{DIGIT}+"."{DIGIT}+ {
                        lexical_error("invalid money literal");
                        return 0;
                    }
{DIGIT}+"."         {
                        lexical_error("invalid money literal");
                        return 0;
                    }

{IDENT}             {
                        yylval.str = copy_text(yytext);
                        return IDENT;
                    }

[+\-*/%(){};,=<>!]  return yytext[0];

.                   {
                        char message[80];
                        snprintf(message, sizeof(message), "invalid character '%s'", yytext);
                        lexical_error(message);
                        return 0;
                    }

%%
