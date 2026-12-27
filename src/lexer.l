%option noyywrap yylineno noinput nounput
%x COMMENT STR

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include "y.tab.h"

#if defined(YY_FLEX_MAJOR_VERSION) && defined(YY_FLEX_MINOR_VERSION) && \
    (YY_FLEX_MAJOR_VERSION > 2 || \
     (YY_FLEX_MAJOR_VERSION == 2 && YY_FLEX_MINOR_VERSION >= 6))
#define BTL_HAVE_YYLEX_DESTROY 1
extern int yylex_destroy(void);
#endif

/*
 * Flex 2.5.4 still emits input() even when %option noinput is set.
 * Suppress the resulting unused-function warning for this generated file.
 */
#if defined(__GNUC__)
#pragma GCC diagnostic ignored "-Wunused-function"
#endif

#define YY_USER_ACTION do { \
    yylloc.first_line = yylloc.last_line = yylineno; \
    yylloc.first_column = yylloc.last_column = 0; \
} while (0);

extern int verbose_mode;

int lexical_errors = 0;
int token_count = 0;
static int last_token = 0;
static int string_start_line = 0;
static int comment_start_line = 0;
#define MAX_OPEN_BRACES 1024
static int open_brace_lines[MAX_OPEN_BRACES];
static int open_brace_count = 0;

typedef struct NameNode {
    struct NameNode *next;
    char text[];
} NameNode;

static NameNode *names = NULL;

static char *copy_text(const char *s)
{
    size_t n = strlen(s) + 1;
    NameNode *node = (NameNode *)malloc(sizeof(*node) + n);
    if (node == NULL) {
        fprintf(stderr, "out of memory\n");
        exit(2);
    }
    memcpy(node->text, s, n);
    node->next = names;
    names = node;
    return node->text;
}

static void lexical_error_at(int line, const char *message)
{
    fflush(stdout);
    fprintf(stderr, "Lexical error at line %d: %s\n", line, message);
    lexical_errors++;
}

static void lexical_error(const char *message)
{
    lexical_error_at(yylineno, message);
}

int unclosed_brace_line(void)
{
    if (open_brace_count <= 0 || open_brace_count > MAX_OPEN_BRACES) {
        return 0;
    }
    return open_brace_lines[open_brace_count - 1];
}

int at_statement_boundary(void)
{
    return last_token == '{' || last_token == '}' || last_token == ';';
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
    last_token = token;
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
    last_token = STRING_LIT;
    token_count++;
    if (!verbose_mode) {
        return;
    }
    printf("%-6d %-12s \"%s\"\n", line, token_name(STRING_LIT),
           string_buffer != NULL ? string_buffer : "");
}

void release_lexer(void)
{
    NameNode *node = names;

    while (node != NULL) {
        NameNode *next = node->next;
        free(node);
        node = next;
    }
    names = NULL;

    free(string_buffer);
    string_buffer = NULL;
    string_length = 0;
    string_capacity = 0;

#ifdef BTL_HAVE_YYLEX_DESTROY
    yylex_destroy();
#else
    if (YY_CURRENT_BUFFER != NULL) {
        yy_delete_buffer(YY_CURRENT_BUFFER);
    }
#endif
}

#define RETURN_TOKEN(token) \
    do { trace_token((token), yytext, yylineno); return (token); } while (0)

static int parse_integer_text(const char *s, unsigned long long *out)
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

    *out = value;
    return 1;
}

static int parse_money_cents(const char *s, unsigned long long *out)
{
    unsigned long long whole = 0;
    unsigned long long fraction = 0;
    unsigned long long total;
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

    if (whole > ULLONG_MAX / 100) {
        return 0;
    }

    total = whole * 100;
    if (total > ULLONG_MAX - fraction) {
        return 0;
    }

    *out = total + fraction;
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
"/*"                {
                        comment_start_line = yylineno;
                        BEGIN(COMMENT);
                    }

<COMMENT>"*/"       BEGIN(INITIAL);
<COMMENT>\n         ;
<COMMENT>.          ;
<COMMENT><<EOF>>    {
                        lexical_error_at(comment_start_line,
                                         "unterminated block comment");
                        BEGIN(INITIAL);
                        return 0;
                    }

\"                  {
                        string_start_line = yylineno;
                        string_reset();
                        BEGIN(STR);
                    }
<STR>\"             {
                        trace_string_token(yylineno);
                        BEGIN(INITIAL);
                        return STRING_LIT;
                    }
<STR>\n             {
                        lexical_error_at(string_start_line,
                                         "unterminated string literal");
                        BEGIN(INITIAL);
                        string_reset();
                        return 0;
                    }
<STR><<EOF>>        {
                        lexical_error_at(string_start_line,
                                         "unterminated string literal");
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
                        unsigned long long value = 0;
                        yylval.lit.overflow = parse_money_cents(yytext, &value) ? 0 : 1;
                        yylval.lit.magnitude = value;
                        trace_token(MONEY_LIT, yytext, yylineno);
                        return MONEY_LIT;
                    }
{INTEGER}           {
                        unsigned long long value = 0;
                        yylval.lit.overflow = parse_integer_text(yytext, &value) ? 0 : 1;
                        yylval.lit.magnitude = value;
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

"{"                 {
                        if (open_brace_count < MAX_OPEN_BRACES) {
                            open_brace_lines[open_brace_count] = yylineno;
                        }
                        open_brace_count++;
                        RETURN_TOKEN('{');
                    }
"}"                 {
                        if (open_brace_count > 0) {
                            open_brace_count--;
                        }
                        RETURN_TOKEN('}');
                    }
[+\-*/%();,=<>!]    RETURN_TOKEN(yytext[0]);

.                   {
                        char message[80];
                        snprintf(message, sizeof(message), "invalid character '%s'", yytext);
                        lexical_error(message);
                        return 0;
                    }

%%
