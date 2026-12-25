%option noyywrap yylineno
%x COMMENT STR

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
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

static int parse_integer_text(const char *s, long long *out)
{
    unsigned long long value = 0;

    while (*s != '\0') {
        unsigned digit = (unsigned)(*s - '0');
        if (value > (ULLONG_MAX - digit) / 10) {
            return 0;
        }
        value = value * 10 + digit;
        s++;
    }

    if (value > (unsigned long long)LLONG_MAX) {
        return 0;
    }

    *out = (long long)value;
    return 1;
}

static int parse_money_cents(const char *s, long long *out)
{
    unsigned long long whole = 0;
    unsigned long long fraction = 0;
    int fraction_digits = 0;

    while (*s != '\0' && *s != '.') {
        unsigned digit = (unsigned)(*s - '0');
        if (whole > (ULLONG_MAX - digit) / 10) {
            return 0;
        }
        whole = whole * 10 + digit;
        s++;
    }

    if (*s != '.') {
        return 0;
    }
    s++;

    while (*s != '\0') {
        unsigned digit = (unsigned)(*s - '0');
        if (fraction_digits >= 2) {
            return 0;
        }
        fraction = fraction * 10 + digit;
        fraction_digits++;
        s++;
    }

    if (fraction_digits == 0) {
        return 0;
    }
    if (fraction_digits == 1) {
        fraction *= 10;
    }

    if (whole > (unsigned long long)LLONG_MAX / 100) {
        return 0;
    }

    if (whole * 100 + fraction > (unsigned long long)LLONG_MAX) {
        return 0;
    }

    *out = (long long)(whole * 100 + fraction);
    return 1;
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

\"                  BEGIN(STR);
<STR>\"             {
                        BEGIN(INITIAL);
                        return STRING_LIT;
                    }
<STR>\n             {
                        lexical_error("unterminated string literal");
                        BEGIN(INITIAL);
                        return 0;
                    }
<STR><<EOF>>        {
                        lexical_error("unterminated string literal");
                        BEGIN(INITIAL);
                        return 0;
                    }
<STR>.              ;

"account"           return ACCOUNT;
"int"               return INT;
"money"             return MONEY;
"bool"              return BOOL;
"string"            return STRING;
"deposit"           return DEPOSIT;
"withdraw"          return WITHDRAW;
"transfer"          return TRANSFER;
"balance"           return BALANCE;
"if"                return IF;
"else"              return ELSE;
"while"             return WHILE;
"true"              return TRUE;
"false"             return FALSE;
"print"             return PRINT;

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

{MONEY}             {
                        long long value = 0;
                        yylval.lit.overflow = parse_money_cents(yytext, &value) ? 0 : 1;
                        yylval.lit.value = value;
                        return MONEY_LIT;
                    }
{INTEGER}           {
                        long long value = 0;
                        yylval.lit.overflow = parse_integer_text(yytext, &value) ? 0 : 1;
                        yylval.lit.value = value;
                        return INT_LIT;
                    }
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
