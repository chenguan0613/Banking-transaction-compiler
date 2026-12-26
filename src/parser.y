%error-verbose
%locations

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
int unclosed_brace_line(void);

extern int yylineno;
extern int lexical_errors;

int semantic_errors = 0;
int syntax_errors = 0;
jmp_buf compile_abort_jmp;

static ExprInfo make_expr(int type, int is_literal, long long value, int line)
{
    ExprInfo result;

    result.type = type;
    result.is_literal = is_literal;
    result.value = value;
    result.requires_negation = 0;
    result.line = line;
    return result;
}

static ExprInfo make_min_candidate(int type, int line)
{
    ExprInfo result = make_expr(type, 1, 0, line);

    result.requires_negation = 1;
    return result;
}

static _Noreturn void semantic_error_at(int line, const char *fmt, ...)
{
    char message[512];
    va_list args;

    va_start(args, fmt);
    vsnprintf(message, sizeof(message), fmt, args);
    va_end(args);

    if (line <= 0) {
        line = yylineno;
    }

    fflush(stdout);
    fprintf(stderr, "Semantic error at line %d: %s\n", line, message);
    semantic_errors++;
    longjmp(compile_abort_jmp, 1);
}

static void check_literal_resolved(ExprInfo expression)
{
    if (!expression.requires_negation) {
        return;
    }
    if (expression.type == TY_INT) {
        semantic_error_at(expression.line, "integer literal out of 32-bit range");
    }
    semantic_error_at(expression.line, "money literal out of 64-bit cent range");
}

static ExprInfo value_type(const char *name, int line)
{
    Type t;
    int initialized;

    if (!lookup_symbol(name, &t, &initialized)) {
        semantic_error_at(line, "undeclared identifier '%s'", name);
    }
    if (t == TY_ACCOUNT) {
        semantic_error_at(line, "account '%s' cannot be used as a value", name);
    }
    if (!initialized) {
        semantic_error_at(line, "variable '%s' must be initialized before use", name);
    }
    return make_expr((int)t, 0, 0, line);
}

static void check_account_argument(const char *name, int line)
{
    Type t;

    if (!lookup_symbol(name, &t, NULL)) {
        semantic_error_at(line, "undeclared account '%s'", name);
    }
    if (t != TY_ACCOUNT) {
        semantic_error_at(line, "'%s' is not an account", name);
    }
}

static void check_money_expression(ExprInfo amount)
{
    check_literal_resolved(amount);
    if (amount.type != TY_MONEY) {
        semantic_error_at(amount.line, "transaction amount must be money, got %s",
                          type_name((Type)amount.type));
    }
}

static void check_condition(ExprInfo condition)
{
    check_literal_resolved(condition);
    if (condition.type != TY_BOOL) {
        semantic_error_at(condition.line, "condition must be bool, got %s",
                          type_name((Type)condition.type));
    }
}

static void check_printable(ExprInfo expression)
{
    check_literal_resolved(expression);
    if (expression.type != TY_INT && expression.type != TY_MONEY
        && expression.type != TY_BOOL && expression.type != TY_STRING) {
        semantic_error_at(expression.line,
                          "print argument must be int, money, bool, or string");
    }
}

static void check_transaction_amount(ExprInfo amount)
{
    check_money_expression(amount);
    if (amount.is_literal && amount.value <= 0) {
        semantic_error_at(amount.line,
                          "transaction amount literal must be greater than zero");
    }
}

static ExprInfo int_literal_expr(LiteralInfo literal, int line)
{
    if (literal.overflow || literal.magnitude > 2147483648ULL) {
        semantic_error_at(line, "integer literal out of 32-bit range");
    }
    if (literal.magnitude == 2147483648ULL) {
        return make_min_candidate(TY_INT, line);
    }
    return make_expr(TY_INT, 1, (long long)literal.magnitude, line);
}

static ExprInfo money_literal_expr(LiteralInfo literal, int line)
{
    if (literal.overflow || literal.magnitude > 9223372036854775808ULL) {
        semantic_error_at(line, "money literal out of 64-bit cent range");
    }
    if (literal.magnitude == 9223372036854775808ULL) {
        return make_min_candidate(TY_MONEY, line);
    }
    return make_expr(TY_MONEY, 1, (long long)literal.magnitude, line);
}

static ExprInfo arithmetic_type(ExprInfo left, ExprInfo right, int operator)
{
    Type a = (Type)left.type;
    Type b = (Type)right.type;
    Type result = TY_INVALID;

    check_literal_resolved(left);
    check_literal_resolved(right);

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
        semantic_error_at(left.line, "invalid arithmetic operation: %s %c %s",
                          type_name(a), operator, type_name(b));
    }

    if ((operator == '/' || operator == '%') && right.is_literal
        && right.value == 0) {
        semantic_error_at(right.line, "division by zero");
    }

    return make_expr((int)result, 0, 0, left.line);
}

static ExprInfo comparison_type(ExprInfo left, ExprInfo right, int equality)
{
    Type a = (Type)left.type;
    Type b = (Type)right.type;

    check_literal_resolved(left);
    check_literal_resolved(right);

    if (a != b) {
        semantic_error_at(left.line, "incompatible comparison operands: %s and %s",
                          type_name(a), type_name(b));
    }

    if (a == TY_INT || a == TY_MONEY) {
        return make_expr(TY_BOOL, 0, 0, left.line);
    }

    if (equality && (a == TY_BOOL || a == TY_STRING)) {
        return make_expr(TY_BOOL, 0, 0, left.line);
    }

    semantic_error_at(left.line, "incompatible comparison operands: %s and %s",
                      type_name(a), type_name(b));
}

static ExprInfo logical_type(ExprInfo left, ExprInfo right)
{
    check_literal_resolved(left);
    check_literal_resolved(right);

    if (left.type != TY_BOOL || right.type != TY_BOOL) {
        semantic_error_at(left.line, "logical operands must be bool, got %s and %s",
                          type_name((Type)left.type), type_name((Type)right.type));
    }
    return make_expr(TY_BOOL, 0, 0, left.line);
}

static ExprInfo unary_type(ExprInfo operand, int operator)
{
    if (operator == '-') {
        if (operand.requires_negation && operand.type == TY_INT) {
            return make_expr(TY_INT, 1, -2147483648LL, operand.line);
        }
        if (operand.requires_negation && operand.type == TY_MONEY) {
            return make_expr(TY_MONEY, 1, LLONG_MIN, operand.line);
        }
        if (operand.type != TY_INT && operand.type != TY_MONEY) {
            semantic_error_at(operand.line,
                              "unary '-' requires int or money, got %s",
                              type_name((Type)operand.type));
        }
        if (operand.is_literal) {
            if (operand.type == TY_INT && operand.value == -2147483648LL) {
                semantic_error_at(operand.line,
                                  "integer literal out of 32-bit range");
            }
            if (operand.type == TY_MONEY && operand.value == LLONG_MIN) {
                semantic_error_at(operand.line,
                                  "money literal out of 64-bit cent range");
            }
            return make_expr(operand.type, 1, -operand.value, operand.line);
        }
        return make_expr(operand.type, 0, 0, operand.line);
    }

    if (operator == '!') {
        check_literal_resolved(operand);
        if (operand.type != TY_BOOL) {
            semantic_error_at(operand.line, "unary '!' requires bool, got %s",
                              type_name((Type)operand.type));
        }
        return make_expr(TY_BOOL, 0, 0, operand.line);
    }

    semantic_error_at(operand.line, "unsupported unary operator");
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
            semantic_error_at(@2.first_line,
                              "account '%s' must be declared at top level", $2);
        } else if (!declare_symbol($2, TY_ACCOUNT, 1)) {
            semantic_error_at(@2.first_line, "duplicate declaration of '%s'", $2);
        }
        free($2);
    }
    | type IDENT ';'
    {
        if (!declare_symbol($2, (Type)$1, 0)) {
            semantic_error_at(@2.first_line, "duplicate declaration of '%s'", $2);
        }
        free($2);
    }
    | type IDENT '=' expr ';'
    {
        Type declared = (Type)$1;

        check_literal_resolved($4);
        if ((Type)$4.type != declared) {
            semantic_error_at(@2.first_line,
                              "initializer for '%s' must have type %s, got %s",
                              $2, type_name(declared), type_name((Type)$4.type));
        }
        if (!declare_symbol($2, declared, 1)) {
            semantic_error_at(@2.first_line, "duplicate declaration of '%s'", $2);
        }
        free($2);
    }
    | IDENT '=' expr ';'
    {
        Type target_type;
        int initialized;

        check_literal_resolved($3);
        if (!lookup_symbol($1, &target_type, &initialized)) {
            semantic_error_at(@1.first_line, "undeclared identifier '%s'", $1);
        } else if (target_type == TY_ACCOUNT) {
            semantic_error_at(@1.first_line, "account '%s' cannot be assigned", $1);
        } else if ((Type)$3.type != target_type) {
            semantic_error_at(@1.first_line,
                              "cannot assign %s to %s variable '%s'",
                              type_name((Type)$3.type), type_name(target_type), $1);
        } else {
            set_initialized($1);
        }
        free($1);
    }
    | DEPOSIT '(' IDENT ',' expr ')' ';'
    {
        check_account_argument($3, @3.first_line);
        check_transaction_amount($5);
        free($3);
    }
    | WITHDRAW '(' IDENT ',' expr ')' ';'
    {
        check_account_argument($3, @3.first_line);
        check_transaction_amount($5);
        free($3);
    }
    | TRANSFER '(' IDENT ',' IDENT ',' expr ')' ';'
    {
        check_account_argument($3, @3.first_line);
        check_account_argument($5, @5.first_line);
        if (strcmp($3, $5) == 0) {
            semantic_error_at(@3.first_line,
                              "cannot transfer to the same account");
        }
        check_transaction_amount($7);
        free($3);
        free($5);
    }
    | BALANCE '(' IDENT ')' ';'
    {
        check_account_argument($3, @3.first_line);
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
    | ELSE
    {
        start_else();
    }
    block
    {
        finish_else();
    }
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
        $$ = int_literal_expr($1, @1.first_line);
    }
    | MONEY_LIT
    {
        $$ = money_literal_expr($1, @1.first_line);
    }
    | STRING_LIT
    {
        $$ = make_expr(TY_STRING, 0, 0, @1.first_line);
    }
    | TRUE
    {
        $$ = make_expr(TY_BOOL, 0, 0, @1.first_line);
    }
    | FALSE
    {
        $$ = make_expr(TY_BOOL, 0, 0, @1.first_line);
    }
    | IDENT
    {
        $$ = value_type($1, @1.first_line);
        free($1);
    }
    | BALANCE '(' IDENT ')'
    {
        check_account_argument($3, @3.first_line);
        $$ = make_expr(TY_MONEY, 0, 0, @1.first_line);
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
    int brace_line;
    int at_end;

    if (lexical_errors == 0) {
        brace_line = unclosed_brace_line();
        at_end = strstr(s, "unexpected $end") != NULL
                 || strstr(s, "unexpected end of file") != NULL
                 || strstr(s, "unexpected end of input") != NULL;

        fflush(stdout);
        if (brace_line > 0 && at_end) {
            fprintf(stderr, "Syntax error at line %d: missing closing '}'\n",
                    brace_line);
        } else {
            fprintf(stderr, "Syntax error at line %d: %s\n", yylineno, s);
        }
        syntax_errors++;
    }
}
