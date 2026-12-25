%code requires {
#include "symbols.h"
}
%{
#include <stdio.h>
#include <stdlib.h>
#include "symbols.h"
int yylex(void);
void yyerror(const char *s);
extern int yylineno;
extern int lexical_errors;
int semantic_errors=0;
static void report(const char *msg){fprintf(stderr,"Semantic error at line %d: %s\n",yylineno,msg);semantic_errors++;}
static Type use_name(const char *s){Type t=TY_INVALID;int init=0;if(!lookup_symbol(s,&t,&init)){char buf[256];snprintf(buf,sizeof buf,"undeclared identifier '%s'",s);report(buf);}else if(t==TY_ACCOUNT){report("account cannot be used as a value");return TY_INVALID;}else if(!init){report("variable may be uninitialized");return TY_INVALID;}return t;}
static void account_check(const char *s){Type t;if(!lookup_symbol(s,&t,NULL))report("undeclared account");else if(t!=TY_ACCOUNT)report("banking operation requires an account");}
static Type arithmetic(Type a,Type b,int op){if(a==TY_INVALID||b==TY_INVALID)return TY_INVALID;if(a==TY_INT&&b==TY_INT)return TY_INT;if(a==TY_MONEY&&b==TY_MONEY&&(op=='+'||op=='-'))return TY_MONEY;if(((a==TY_MONEY&&b==TY_INT)||(a==TY_INT&&b==TY_MONEY))&&op=='*')return TY_MONEY;if(a==TY_MONEY&&b==TY_INT&&op=='/')return TY_MONEY;report("invalid arithmetic operand types");return TY_INVALID;}
static Type comparison(Type a,Type b,int equality){if(a==TY_INVALID||b==TY_INVALID)return TY_INVALID;if(a==b&&(a==TY_INT||a==TY_MONEY||(equality&&(a==TY_BOOL||a==TY_STRING))))return TY_BOOL;report("incompatible comparison operands");return TY_INVALID;}
static Type logical(Type a,Type b){if(a==TY_INVALID||b==TY_INVALID)return TY_INVALID;if(a==TY_BOOL&&b==TY_BOOL)return TY_BOOL;report("logical operands must be bool");return TY_INVALID;}
static void condition(Type t){if(t!=TY_BOOL&&t!=TY_INVALID)report("condition must be bool");}
static void amount_check(Type t){if(t!=TY_MONEY&&t!=TY_INVALID)report("transaction amount must be money");}
%}
%define parse.error verbose
%locations
%union {char *str; Type type;}
%token <str> IDENT
%token INT_LIT MONEY_LIT STRING_LIT TRUE FALSE INVALID
%token ACCOUNT INT MONEY BOOL STRING DEPOSIT WITHDRAW BALANCE PRINT IF ELSE WHILE
%token EQ NE LE GE AND OR
%type <type> type expr or_expr and_expr eq_expr rel_expr add_expr mul_expr unary primary
%destructor {free($$);} <str>
%start program
%%
program: items ;
items: /* empty */ | items statement ;
statement:
      ACCOUNT IDENT ';' {if(scope_depth()!=0)report("accounts must be declared at top level");else if(!declare_symbol($2,TY_ACCOUNT,1))report("duplicate declaration");free($2);}
    | type IDENT ';' {if(!declare_symbol($2,$1,0))report("duplicate declaration");free($2);}
    | type IDENT '=' expr ';' {if(!declare_symbol($2,$1,$4==$1))report("duplicate declaration");if($4!=TY_INVALID&&$1!=$4)report("incompatible initializer type");free($2);}
    | IDENT '=' expr ';' {Type t=TY_INVALID;if(!lookup_symbol($1,&t,NULL))report("assignment to undeclared variable");else if(t==TY_ACCOUNT)report("cannot assign to account");else if($3!=TY_INVALID&&t!=$3)report("incompatible assignment type");else if($3!=TY_INVALID)assign_symbol($1,NULL);free($1);}
    | DEPOSIT '(' IDENT ',' expr ')' ';' {account_check($3);amount_check($5);free($3);}
    | WITHDRAW '(' IDENT ',' expr ')' ';' {account_check($3);amount_check($5);free($3);}
    | BALANCE '(' IDENT ')' ';' {account_check($3);free($3);}
    | PRINT '(' expr ')' ';'
    | IF '(' expr ')' {condition($3);} block opt_else
    | WHILE '(' expr ')' {condition($3);} block
    | block
    ;
opt_else: /* empty */ | ELSE block ;
block: '{' {enter_scope();} items '}' {leave_scope();} ;
type: INT {$$=TY_INT;} | MONEY {$$=TY_MONEY;} | BOOL {$$=TY_BOOL;} | STRING {$$=TY_STRING;} ;
expr: or_expr {$$=$1;} ;
or_expr: and_expr {$$=$1;} | or_expr OR and_expr {$$=logical($1,$3);} ;
and_expr: eq_expr {$$=$1;} | and_expr AND eq_expr {$$=logical($1,$3);} ;
eq_expr: rel_expr {$$=$1;} | rel_expr EQ rel_expr {$$=comparison($1,$3,1);} | rel_expr NE rel_expr {$$=comparison($1,$3,1);} ;
rel_expr: add_expr {$$=$1;} | add_expr '<' add_expr {$$=comparison($1,$3,0);} | add_expr '>' add_expr {$$=comparison($1,$3,0);} | add_expr LE add_expr {$$=comparison($1,$3,0);} | add_expr GE add_expr {$$=comparison($1,$3,0);} ;
add_expr: mul_expr {$$=$1;} | add_expr '+' mul_expr {$$=arithmetic($1,$3,'+');} | add_expr '-' mul_expr {$$=arithmetic($1,$3,'-');} ;
mul_expr: unary {$$=$1;} | mul_expr '*' unary {$$=arithmetic($1,$3,'*');} | mul_expr '/' unary {$$=arithmetic($1,$3,'/');} | mul_expr '%' unary {$$=arithmetic($1,$3,'%');} ;
unary: primary {$$=$1;} | '!' unary {if($2!=TY_BOOL&&$2!=TY_INVALID)report("! requires bool");$$=$2==TY_BOOL?TY_BOOL:TY_INVALID;} | '-' unary {if($2!=TY_INT&&$2!=TY_MONEY&&$2!=TY_INVALID)report("unary - requires numeric type");$$=$2==TY_BOOL?TY_INVALID:$2;} ;
primary:
      INT_LIT {$$=TY_INT;}
    | MONEY_LIT {$$=TY_MONEY;}
    | STRING_LIT {$$=TY_STRING;}
    | TRUE {$$=TY_BOOL;}
    | FALSE {$$=TY_BOOL;}
    | IDENT {$$=use_name($1);free($1);}
    | BALANCE '(' IDENT ')' {account_check($3);free($3);$$=TY_MONEY;}
    | '(' expr ')' {$$=$2;}
    ;
%%
void yyerror(const char *s){fprintf(stderr,"Syntax error at line %d: %s\n",yylineno,s);}
