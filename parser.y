%error-verbose

%{
#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
#include "symbols.h"

int yylex(void);
void yyerror(const char *s);

extern int yylineno;
extern int lexical_errors;

int semantic_errors = 0;
int syntax_errors = 0;

static void semantic_errorf(const char *fmt, ...)
{
    char message[512];
    va_list args;

    va_start(args, fmt);
    vsnprintf(message, sizeof(message), fmt, args);
    va_end(args);

    fprintf(stderr, "Semantic error at line %d: %s\n", yylineno, message);
    semantic_errors++;
}

static int value_type(const char *name)
{
    Type t;
    int initialized;

    if (!lookup_symbol(name, &t, &initialized)) {
        semantic_errorf("undeclared identifier '%s'", name);
        return TY_INVALID;
    }
    if (t == TY_ACCOUNT) {
        semantic_errorf("account '%s' cannot be used as a value", name);
        return TY_INVALID;
    }
    if (!initialized) {
        semantic_errorf("variable '%s' must be initialized before use", name);
        return TY_INVALID;
    }
    return (int)t;
}

static int check_account_argument(const char *name)
{
    Type t;

    if (!lookup_symbol(name, &t, NULL)) {
        semantic_errorf("undeclared account '%s'", name);
        return 0;
    }
    if (t != TY_ACCOUNT) {
        semantic_errorf("'%s' is not an account", name);
        return 0;
    }
    return 1;
}

static int check_money_expression(int expression_type)
{
    if (expression_type == TY_INVALID) {
        return 0;
    }
    if (expression_type != TY_MONEY) {
        semantic_errorf("transaction amount must be money");
        return 0;
    }
    return 1;
}

static int arithmetic_type(int left, int right, int operator)
{
    Type a = (Type)left;
    Type b = (Type)right;

    if (a == TY_INVALID || b == TY_INVALID) {
        return TY_INVALID;
    }

    if (a == TY_INT && b == TY_INT) {
        return TY_INT;
    }

    if (a == TY_MONEY && b == TY_MONEY && (operator == '+' || operator == '-')) {
        return TY_MONEY;
    }

    if (((a == TY_MONEY && b == TY_INT) || (a == TY_INT && b == TY_MONEY))
        && operator == '*') {
        return TY_MONEY;
    }

    if (a == TY_MONEY && b == TY_INT && operator == '/') {
        return TY_MONEY;
    }

    semantic_errorf("invalid arithmetic operation: %s %c %s",
                    type_name(a), operator, type_name(b));
    return TY_INVALID;
}

static int comparison_type(int left, int right, int equality)
{
    Type a = (Type)left;
    Type b = (Type)right;

    if (a == TY_INVALID || b == TY_INVALID) {
        return TY_INVALID;
    }

    if (a != b) {
        semantic_errorf("incompatible comparison operands: %s and %s",
                        type_name(a), type_name(b));
        return TY_INVALID;
    }

    if (a == TY_INT || a == TY_MONEY) {
        return TY_BOOL;
    }

    if (equality && a == TY_BOOL) {
        return TY_BOOL;
    }

    semantic_errorf("incompatible comparison operands: %s and %s",
                    type_name(a), type_name(b));
    return TY_INVALID;
}

static int logical_type(int left, int right)
{
    if (left == TY_INVALID || right == TY_INVALID) {
        return TY_INVALID;
    }
    if (left == TY_BOOL && right == TY_BOOL) {
        return TY_BOOL;
    }

    semantic_errorf("logical operands must be bool");
    return TY_INVALID;
}

static int unary_type(int operand, int operator)
{
    if (operand == TY_INVALID) {
        return TY_INVALID;
    }
    if (operator == '-') {
        if (operand == TY_INT || operand == TY_MONEY) {
            return operand;
        }
        semantic_errorf("unary '-' requires int or money");
        return TY_INVALID;
    }
    if (operator == '!') {
        if (operand == TY_BOOL) {
            return TY_BOOL;
        }
        semantic_errorf("unary '!' requires bool");
        return TY_INVALID;
    }
    semantic_errorf("unsupported unary operator");
    return TY_INVALID;
}

static void check_condition(int expression_type)
{
    if (expression_type != TY_BOOL && expression_type != TY_INVALID) {
        semantic_errorf("condition must be bool");
    }
}
%}

%union {
    char *str;
    int type;
}

%token ACCOUNT INT MONEY BOOL DEPOSIT WITHDRAW BALANCE IF ELSE WHILE TRUE FALSE
%token <str> IDENT
%token INT_LIT MONEY_LIT
%token EQ NE LE GE AND OR

%type <type> type expr or_expr and_expr eq_expr rel_expr add_expr mul_expr unary primary

%start program

%%

program : statements
    ;

statements : /* empty */
    | statements statement
    ;

statement : ACCOUNT IDENT ';'
    {
        if (scope_depth() != 0) {
            semantic_errorf("account '%s' must be declared at top level", $2);
        } else if (!declare_symbol($2, TY_ACCOUNT, 1)) {
            semantic_errorf("duplicate declaration of '%s'", $2);
        }
        free($2);
    }
    | type IDENT ';'
    {
        if (!declare_symbol($2, (Type)$1, 0)) {
            semantic_errorf("duplicate declaration of '%s'", $2);
        }
        free($2);
    }
    | type IDENT '=' expr ';'
    {
        Type declared = (Type)$1;
        int valid_initializer = ($4 != TY_INVALID && (Type)$4 == declared);

        if (!declare_symbol($2, declared, valid_initializer)) {
            semantic_errorf("duplicate declaration of '%s'", $2);
        }
        if ($4 != TY_INVALID && (Type)$4 != declared) {
            semantic_errorf("initializer for '%s' must have type %s, got %s",
                            $2, type_name(declared), type_name((Type)$4));
        }
        free($2);
    }
    | IDENT '=' expr ';'
    {
        Type target_type;
        int initialized;

        if (!lookup_symbol($1, &target_type, &initialized)) {
            semantic_errorf("undeclared identifier '%s'", $1);
        } else if (target_type == TY_ACCOUNT) {
            semantic_errorf("account '%s' cannot be assigned", $1);
        } else if ($3 != TY_INVALID && (Type)$3 != target_type) {
            semantic_errorf("cannot assign %s to %s variable '%s'",
                            type_name((Type)$3), type_name(target_type), $1);
        } else if ($3 != TY_INVALID) {
            set_initialized($1);
        }
        free($1);
    }
    | DEPOSIT '(' IDENT ',' expr ')' ';'
    {
        check_account_argument($3);
        check_money_expression($5);
        free($3);
    }
    | WITHDRAW '(' IDENT ',' expr ')' ';'
    {
        check_account_argument($3);
        check_money_expression($5);
        free($3);
    }
    | BALANCE '(' IDENT ')' ';'
    {
        check_account_argument($3);
        free($3);
    }
    | IF '(' expr ')'
    {
        check_condition($3);
        push_init_snapshot();
    }
    block optional_else
    {
        pop_init_snapshot();
    }
    | WHILE '(' expr ')'
    {
        check_condition($3);
        push_init_snapshot();
    }
    block
    {
        pop_init_snapshot();
    }
    | block
    ;

optional_else : /* empty */
    | ELSE block
    ;

block : '{'
    {
        enter_scope();
    }
    statements
    '}'
    {
        leave_scope();
    }
    ;

type : INT   { $$ = TY_INT; }
    | MONEY { $$ = TY_MONEY; }
    | BOOL  { $$ = TY_BOOL; }
    ;

expr : or_expr { $$ = $1; }
    ;

or_expr : and_expr
    {
        $$ = $1;
    }
    | or_expr OR and_expr
    {
        $$ = logical_type($1, $3);
    }
    ;

and_expr : eq_expr
    {
        $$ = $1;
    }
    | and_expr AND eq_expr
    {
        $$ = logical_type($1, $3);
    }
    ;

eq_expr : rel_expr
    {
        $$ = $1;
    }
    | rel_expr EQ rel_expr
    {
        $$ = comparison_type($1, $3, 1);
    }
    | rel_expr NE rel_expr
    {
        $$ = comparison_type($1, $3, 1);
    }
    ;

rel_expr : add_expr
    {
        $$ = $1;
    }
    | add_expr '<' add_expr
    {
        $$ = comparison_type($1, $3, 0);
    }
    | add_expr LE add_expr
    {
        $$ = comparison_type($1, $3, 0);
    }
    | add_expr '>' add_expr
    {
        $$ = comparison_type($1, $3, 0);
    }
    | add_expr GE add_expr
    {
        $$ = comparison_type($1, $3, 0);
    }
    ;

add_expr : mul_expr
    {
        $$ = $1;
    }
    | add_expr '+' mul_expr
    {
        $$ = arithmetic_type($1, $3, '+');
    }
    | add_expr '-' mul_expr
    {
        $$ = arithmetic_type($1, $3, '-');
    }
    ;

mul_expr : unary
    {
        $$ = $1;
    }
    | mul_expr '*' unary
    {
        $$ = arithmetic_type($1, $3, '*');
    }
    | mul_expr '/' unary
    {
        $$ = arithmetic_type($1, $3, '/');
    }
    | mul_expr '%' unary
    {
        $$ = arithmetic_type($1, $3, '%');
    }
    ;

unary : primary
    {
        $$ = $1;
    }
    | '-' unary
    {
        $$ = unary_type($2, '-');
    }
    | '!' unary
    {
        $$= unary_type($2, '!');
    }
    ;

primary : INT_LIT
    {
        $$ = TY_INT;
    }
    | MONEY_LIT
    {
        $$ = TY_MONEY;
    }
    | TRUE
    {
        $$ = TY_BOOL;
    }
    | FALSE
    {
        $$ = TY_BOOL;
    }
    | IDENT
    {
        $$ = value_type($1);
        free($1);
    }
    | BALANCE '(' IDENT ')'
    {
        if (check_account_argument($3)) {
            $$ = TY_MONEY;
        } else {
            $$ = TY_INVALID;
        }
        free($3);
    }
    | '(' expr ')'
    {
        $$ = $2;
    }
    ;

%%

void yyerror(const char *s)
{
    if (lexical_errors == 0) {
        fprintf(stderr, "Syntax error at line %d: %s\n", yylineno, s);
        syntax_errors++;
    }
}
