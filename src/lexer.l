%option noyywrap yylineno
%x COMMENT STR

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include "y.tab.h"

extern int verbose_mode;

int lexical_errors = 0;
int token_count = 0;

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
    fflush(stdout);
    fprintf(stderr, "Lexical error at line %d: %s\n", yylineno, message);
    lexical_errors++;
}

static const char *token_name(int token)
{
    switch (token) {
    case ACCOUNT: return "ACCOUNT";
    case INT: return "INT";
    case MONEY: return "MONEY";
    case BOOL: return "BOOL";
    case STRING: return "STRING";
    case DEPOSIT: return "DEPOSIT";
    case WITHDRAW: return "WITHDRAW";
    case TRANSFER: return "TRANSFER";
    case BALANCE: return "BALANCE";
    case IF: return "IF";
    case ELSE: return "ELSE";
    case WHILE: return "WHILE";
    case TRUE: return "TRUE";
    case FALSE: return "FALSE";
    case PRINT: return "PRINT";
    case IDENT: return "IDENT";
    case INT_LIT: return "INT_LIT";
    case MONEY_LIT: return "MONEY_LIT";
    case STRING_LIT: return "STRING_LIT";
    case EQ: return "EQ";
    case NE: return "NE";
    case LE: return "LE";
    case GE: return "GE";
    case AND: return "AND";
    case OR: return "OR";
    case '+': return "+";
    case '-': return "-";
    case '*': return "*";
    case '/': return "/";
    case '%': return "%";
    case '(': return "(";
    case ')': return ")";
    case '{': return "{";
    case '}': return "}";
    case ',': return ",";
    case ';': return ";";
    case '=': return "=";
    case '<': return "<";
    case '>': return ">";
    case '!': return "!";
    default: return "TOKEN";
    }
}

static void trace_token(int token, const char *lexeme, int line)
{
    token_count++;
    if (!verbose_mode) {
        return;
    }
    printf("%-6d %-12s %s\n", line, token_name(token), lexeme);
}

static char *string_buffer = NULL;
static size_t string_length = 0;
static size_t string_capacity = 0;

static void string_reset(void)
{
    string_length = 0;
    if (string_buffer != NULL) {
        string_buffer[0] = '\0';
    }
}

static void string_append(char ch)
{
    if (string_length + 2 > string_capacity) {
        size_t new_capacity = (string_capacity == 0) ? 32 : string_capacity * 2;
        char *grown = (char *)realloc(string_buffer, new_capacity);
        if (grown == NULL) {
            fprintf(stderr, "out of memory\n");
            exit(2);
        }
        string_buffer = grown;
        string_capacity = new_capacity;
    }
    string_buffer[string_length] = ch;
    string_length++;
    string_buffer[string_length] = '\0';
}

static void trace_string_token(int line)
{
    token_count++;
    if (!verbose_mode) {
        return;
    }
    printf("%-6d %-12s \"%s\"\n", line, token_name(STRING_LIT),
           string_buffer != NULL ? string_buffer : "");
}

#define RETURN_TOKEN(token) \
    do { trace_token((token), yytext, yylineno); return (token); } while (0)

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

\"                  {
                        string_reset();
                        BEGIN(STR);
                    }
<STR>\"             {
                        trace_string_token(yylineno);
                        BEGIN(INITIAL);
                        return STRING_LIT;
                    }
<STR>\n             {
                        lexical_error("unterminated string literal");
                        BEGIN(INITIAL);
                        string_reset();
                        return 0;
                    }
<STR><<EOF>>        {
                        lexical_error("unterminated string literal");
                        BEGIN(INITIAL);
                        string_reset();
                        return 0;
                    }
<STR>.              {
                        string_append(yytext[0]);
                    }

"account"           RETURN_TOKEN(ACCOUNT);
"int"               RETURN_TOKEN(INT);
"money"             RETURN_TOKEN(MONEY);
"bool"              RETURN_TOKEN(BOOL);
"string"            RETURN_TOKEN(STRING);
"deposit"           RETURN_TOKEN(DEPOSIT);
"withdraw"          RETURN_TOKEN(WITHDRAW);
"transfer"          RETURN_TOKEN(TRANSFER);
"balance"           RETURN_TOKEN(BALANCE);
"if"                RETURN_TOKEN(IF);
"else"              RETURN_TOKEN(ELSE);
"while"             RETURN_TOKEN(WHILE);
"true"              RETURN_TOKEN(TRUE);
"false"             RETURN_TOKEN(FALSE);
"print"             RETURN_TOKEN(PRINT);

"=="                RETURN_TOKEN(EQ);
"!="                RETURN_TOKEN(NE);
"<="                RETURN_TOKEN(LE);
">="                RETURN_TOKEN(GE);
"&&"                RETURN_TOKEN(AND);
"||"                RETURN_TOKEN(OR);

"0"[0-9]+           {
                        lexical_error("integer literal must not have leading zeros");
                        return 0;
                    }

{MONEY}             {
                        long long value = 0;
                        yylval.lit.overflow = parse_money_cents(yytext, &value) ? 0 : 1;
                        yylval.lit.value = value;
                        trace_token(MONEY_LIT, yytext, yylineno);
                        return MONEY_LIT;
                    }
{INTEGER}           {
                        long long value = 0;
                        yylval.lit.overflow = parse_integer_text(yytext, &value) ? 0 : 1;
                        yylval.lit.value = value;
                        trace_token(INT_LIT, yytext, yylineno);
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
                        trace_token(IDENT, yytext, yylineno);
                        return IDENT;
                    }

[+\-*/%(){};,=<>!]  RETURN_TOKEN(yytext[0]);

.                   {
                        char message[80];
                        snprintf(message, sizeof(message), "invalid character '%s'", yytext);
                        lexical_error(message);
                        return 0;
                    }

%%
