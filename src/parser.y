%error-verbose

%code requires {
#include "symbols.h"
}

%{
#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
#include <string.h>
#include <limits.h>
#include <setjmp.h>
#include "symbols.h"

int yylex(void);
void yyerror(const char *s);

extern int yylineno;
extern int lexical_errors;

int semantic_errors = 0;
int syntax_errors = 0;
jmp_buf compile_abort_jmp;

static ExprInfo make_expr(int type, int is_literal, long long value)
{
    ExprInfo result;
    result.type = type;
    result.is_literal = is_literal;
    result.value = value;
    return result;
}

static ExprInfo invalid_expr(void)
{
    return make_expr(TY_INVALID, 0, 0);
}

static void semantic_errorf(const char *fmt, ...)
{
    char message[512];
    va_list args;

    va_start(args, fmt);
    vsnprintf(message, sizeof(message), fmt, args);
    va_end(args);

    fflush(stdout);
    fprintf(stderr, "Semantic error at line %d: %s\n", yylineno, message);
    semantic_errors++;
    longjmp(compile_abort_jmp, 1);
}

static ExprInfo value_type(const char *name)
{
    Type t;
    int initialized;

    if (!lookup_symbol(name, &t, &initialized)) {
        semantic_errorf("undeclared identifier '%s'", name);
        return invalid_expr();
    }
    if (t == TY_ACCOUNT) {
        semantic_errorf("account '%s' cannot be used as a value", name);
        return invalid_expr();
    }
    if (!initialized) {
        semantic_errorf("variable '%s' must be initialized before use", name);
        return invalid_expr();
    }
    return make_expr((int)t, 0, 0);
}

static void check_account_argument(const char *name)
{
    Type t;

    if (!lookup_symbol(name, &t, NULL)) {
        semantic_errorf("undeclared account '%s'", name);
        return;
    }
    if (t != TY_ACCOUNT) {
        semantic_errorf("'%s' is not an account", name);
    }
}

static void check_money_expression(ExprInfo amount)
{
    if (amount.type != TY_MONEY) {
        semantic_errorf("transaction amount must be money, got %s",
                        type_name((Type)amount.type));
    }
}

static void check_condition(ExprInfo condition)
{
    if (condition.type != TY_BOOL) {
        semantic_errorf("condition must be bool, got %s",
                        type_name((Type)condition.type));
    }
}

static void check_printable(ExprInfo expression)
{
    if (expression.type != TY_INT && expression.type != TY_MONEY
        && expression.type != TY_BOOL && expression.type != TY_STRING) {
        semantic_errorf("print argument must be int, money, bool, or string");
    }
}

static void check_transfer_amount(ExprInfo amount)
{
    check_money_expression(amount);
    if (amount.is_literal && amount.value <= 0) {
        semantic_errorf("transfer amount literal must be greater than zero");
    }
}

static ExprInfo int_literal_expr(LiteralInfo literal)
{
    if (literal.overflow || literal.value > 2147483647LL) {
        semantic_errorf("integer literal out of 32-bit range");
        return invalid_expr();
    }
    return make_expr(TY_INT, 1, literal.value);
}

static ExprInfo money_literal_expr(LiteralInfo literal)
{
    if (literal.overflow) {
        semantic_errorf("money literal out of 64-bit cent range");
        return invalid_expr();
    }
    return make_expr(TY_MONEY, 1, literal.value);
}

static ExprInfo arithmetic_type(ExprInfo left, ExprInfo right, int operator)
{
    Type a = (Type)left.type;
    Type b = (Type)right.type;
    Type result = TY_INVALID;

    if (a == TY_INT && b == TY_INT) {
        result = TY_INT;
    } else if (a == TY_MONEY && b == TY_MONEY
               && (operator == '+' || operator == '-')) {
        result = TY_MONEY;
    } else if (a == TY_MONEY && b == TY_MONEY && operator == '/') {
        result = TY_INT;
    } else if (a == TY_MONEY && b == TY_MONEY && operator == '%') {
        result = TY_MONEY;
    } else if (((a == TY_MONEY && b == TY_INT) || (a == TY_INT && b == TY_MONEY))
               && operator == '*') {
        result = TY_MONEY;
    } else if (a == TY_MONEY && b == TY_INT && operator == '/') {
        result = TY_MONEY;
    }

    if (result == TY_INVALID) {
        semantic_errorf("invalid arithmetic operation: %s %c %s",
                        type_name(a), operator, type_name(b));
        return invalid_expr();
    }

    if ((operator == '/' || operator == '%') && right.is_literal
        && right.value == 0) {
        semantic_errorf("division by zero");
        return invalid_expr();
    }

    return make_expr((int)result, 0, 0);
}

static ExprInfo comparison_type(ExprInfo left, ExprInfo right, int equality)
{
    Type a = (Type)left.type;
    Type b = (Type)right.type;

    if (a != b) {
        semantic_errorf("incompatible comparison operands: %s and %s",
                        type_name(a), type_name(b));
        return invalid_expr();
    }

    if (a == TY_INT || a == TY_MONEY) {
        return make_expr(TY_BOOL, 0, 0);
    }

    if (equality && (a == TY_BOOL || a == TY_STRING)) {
        return make_expr(TY_BOOL, 0, 0);
    }

    semantic_errorf("incompatible comparison operands: %s and %s",
                    type_name(a), type_name(b));
    return invalid_expr();
}

static ExprInfo logical_type(ExprInfo left, ExprInfo right)
{
    if (left.type != TY_BOOL || right.type != TY_BOOL) {
        semantic_errorf("logical operands must be bool, got %s and %s",
                        type_name((Type)left.type), type_name((Type)right.type));
        return invalid_expr();
    }
    return make_expr(TY_BOOL, 0, 0);
}

static ExprInfo unary_type(ExprInfo operand, int operator)
{
    if (operator == '-') {
        if (operand.type != TY_INT && operand.type != TY_MONEY) {
            semantic_errorf("unary '-' requires int or money, got %s",
                            type_name((Type)operand.type));
            return invalid_expr();
        }
        if (operand.is_literal) {
            return make_expr(operand.type, 1, -operand.value);
        }
        return make_expr(operand.type, 0, 0);
    }

    if (operator == '!') {
        if (operand.type != TY_BOOL) {
            semantic_errorf("unary '!' requires bool, got %s",
                            type_name((Type)operand.type));
            return invalid_expr();
        }
        return make_expr(TY_BOOL, 0, 0);
    }

    semantic_errorf("unsupported unary operator");
    return invalid_expr();
}
%}

%union {
    char *str;
    int type;
    LiteralInfo lit;
    ExprInfo expr;
}

%token ACCOUNT INT MONEY BOOL STRING DEPOSIT WITHDRAW TRANSFER BALANCE IF ELSE WHILE TRUE FALSE PRINT
%token <str> IDENT
%token <lit> INT_LIT MONEY_LIT
%token STRING_LIT
%token EQ NE LE GE AND OR

%type <type> type
%type <expr> expr or_expr and_expr eq_expr rel_expr add_expr mul_expr unary primary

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

        if ((Type)$4.type != declared) {
            semantic_errorf("initializer for '%s' must have type %s, got %s",
                            $2, type_name(declared), type_name((Type)$4.type));
        }
        if (!declare_symbol($2, declared, 1)) {
            semantic_errorf("duplicate declaration of '%s'", $2);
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
        } else if ((Type)$3.type != target_type) {
            semantic_errorf("cannot assign %s to %s variable '%s'",
                            type_name((Type)$3.type), type_name(target_type), $1);
        } else {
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
    | TRANSFER '(' IDENT ',' IDENT ',' expr ')' ';'
    {
        check_account_argument($3);
        check_account_argument($5);
        if (strcmp($3, $5) == 0) {
            semantic_errorf("cannot transfer to the same account");
        }
        check_transfer_amount($7);
        free($3);
        free($5);
    }
    | BALANCE '(' IDENT ')' ';'
    {
        check_account_argument($3);
        free($3);
    }
    | PRINT '(' expr ')' ';'
    {
        check_printable($3);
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

type : INT    { $$ = TY_INT; }
    | MONEY   { $$ = TY_MONEY; }
    | BOOL    { $$ = TY_BOOL; }
    | STRING  { $$ = TY_STRING; }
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
        $$ = unary_type($2, '!');
    }
    ;

primary : INT_LIT
    {
        $$ = int_literal_expr($1);
    }
    | MONEY_LIT
    {
        $$ = money_literal_expr($1);
    }
    | STRING_LIT
    {
        $$ = make_expr(TY_STRING, 0, 0);
    }
    | TRUE
    {
        $$ = make_expr(TY_BOOL, 0, 0);
    }
    | FALSE
    {
        $$ = make_expr(TY_BOOL, 0, 0);
    }
    | IDENT
    {
        $$ = value_type($1);
        free($1);
    }
    | BALANCE '(' IDENT ')'
    {
        check_account_argument($3);
        $$ = make_expr(TY_MONEY, 0, 0);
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
        fflush(stdout);
        fprintf(stderr, "Syntax error at line %d: %s\n", yylineno, s);
        syntax_errors++;
    }
}
