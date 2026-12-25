%code requires {
#include "symbols.h"
}
%{
#include <stdio.h>
#include <stdlib.h>
#include <limits.h>
#include "symbols.h"
int yylex(void);
void yyerror(const char *s);
extern int yylineno;
extern int lexical_errors;
int semantic_errors=0;
static void report(const char *msg){fprintf(stderr,"Semantic error at line %d: %s\n",yylineno,msg);semantic_errors++;}
static Type use_name(const char *s){Type t=TY_INVALID;int init=0;if(!lookup_symbol(s,&t,&init)){char buf[256];snprintf(buf,sizeof buf,"undeclared identifier '%s'",s);report(buf);}else if(t==TY_ACCOUNT){report("account cannot be used as a value");return TY_INVALID;}else if(!init){report("variable may be uninitialized");return TY_INVALID;}return t;}
static void account_check(const char *s){Type t;if(!lookup_symbol(s,&t,NULL))report("undeclared account");else if(t!=TY_ACCOUNT)report("banking operation requires an account");}
static ExprInfo ev(Type t){ExprInfo e={t,0,0};return e;}
static ExprInfo ec(Type t,long long v){ExprInfo e={t,1,v};return e;}
static ExprInfo arithmetic(ExprInfo a,ExprInfo b,int op){
    if(a.type==TY_INVALID||b.type==TY_INVALID)return ev(TY_INVALID);
    Type r=TY_INVALID;
    if(a.type==TY_INT&&b.type==TY_INT)r=TY_INT;
    else if(a.type==TY_MONEY&&b.type==TY_MONEY&&(op=='+'||op=='-'))r=TY_MONEY;
    else if(((a.type==TY_MONEY&&b.type==TY_INT)||(a.type==TY_INT&&b.type==TY_MONEY))&&op=='*')r=TY_MONEY;
    else if(a.type==TY_MONEY&&b.type==TY_INT&&op=='/')r=TY_MONEY;
    if(r==TY_INVALID){report("invalid arithmetic operand types");return ev(TY_INVALID);}
    if((op=='/'||op=='%')&&b.known&&b.value==0){report("division by zero");return ev(r);}
    if(r==TY_INT&&a.known&&b.known){
        __int128 v=0;
        if(op=='+')v=(__int128)a.value+b.value;
        else if(op=='-')v=(__int128)a.value-b.value;
        else if(op=='*')v=(__int128)a.value*b.value;
        else if(op=='/')v=(__int128)a.value/b.value;
        else if(op=='%')v=(__int128)a.value%b.value;
        if(v>=LLONG_MIN&&v<=LLONG_MAX)return ec(TY_INT,(long long)v);
    }
    return ev(r);
}
static ExprInfo negate(ExprInfo a){
    if(a.type==TY_INVALID)return a;
    if(a.type!=TY_INT&&a.type!=TY_MONEY){report("unary - requires numeric type");return ev(TY_INVALID);}
    if(a.type==TY_INT&&a.known&&a.value!=LLONG_MIN)return ec(TY_INT,-a.value);
    return ev(a.type);
}
static Type comparison(Type a,Type b,int equality){if(a==TY_INVALID||b==TY_INVALID)return TY_INVALID;if(a==b&&(a==TY_INT||a==TY_MONEY||(equality&&(a==TY_BOOL||a==TY_STRING))))return TY_BOOL;report("incompatible comparison operands");return TY_INVALID;}
static Type logical(Type a,Type b){if(a==TY_INVALID||b==TY_INVALID)return TY_INVALID;if(a==TY_BOOL&&b==TY_BOOL)return TY_BOOL;report("logical operands must be bool");return TY_INVALID;}
static void condition(Type t){if(t!=TY_BOOL&&t!=TY_INVALID)report("condition must be bool");}
static void amount_check(Type t){if(t!=TY_MONEY&&t!=TY_INVALID)report("transaction amount must be money");}
%}
%define parse.error verbose
%locations
%union {char *str; Type type; ExprInfo expr; long long ival;}
%token <str> IDENT
%token <ival> INT_LIT
%token MONEY_LIT STRING_LIT TRUE FALSE INVALID
%token ACCOUNT INT MONEY BOOL STRING DEPOSIT WITHDRAW TRANSFER BALANCE PRINT IF ELSE WHILE
%token EQ NE LE GE AND OR
%type <type> type
%type <expr> expr or_expr and_expr eq_expr rel_expr add_expr mul_expr unary primary
%destructor {free($$);} <str>
%start program
%%
program: items ;
items: /* empty */ | items statement ;
statement:
      ACCOUNT IDENT ';' {if(scope_depth()!=0)report("accounts must be declared at top level");else if(!declare_symbol($2,TY_ACCOUNT,1))report("duplicate declaration");free($2);}
    | type IDENT ';' {if(!declare_symbol($2,$1,0))report("duplicate declaration");free($2);}
    | type IDENT '=' expr ';' {if(!declare_symbol($2,$1,$4.type==$1))report("duplicate declaration");if($4.type!=TY_INVALID&&$1!=$4.type)report("incompatible initializer type");free($2);}
    | IDENT '=' expr ';' {Type t=TY_INVALID;if(!lookup_symbol($1,&t,NULL))report("assignment to undeclared variable");else if(t==TY_ACCOUNT)report("cannot assign to account");else if($3.type!=TY_INVALID&&t!=$3.type)report("incompatible assignment type");else if($3.type!=TY_INVALID)assign_symbol($1,NULL);free($1);}
    | DEPOSIT '(' IDENT ',' expr ')' ';' {account_check($3);amount_check($5.type);free($3);}
    | WITHDRAW '(' IDENT ',' expr ')' ';' {account_check($3);amount_check($5.type);free($3);}
    | TRANSFER '(' IDENT ',' IDENT ',' expr ')' ';' {account_check($3);account_check($5);amount_check($7.type);free($3);free($5);}
    | BALANCE '(' IDENT ')' ';' {account_check($3);free($3);}
    | PRINT '(' expr ')' ';'
    | IF '(' expr ')' {condition($3.type);} block opt_else
    | WHILE '(' expr ')' {condition($3.type);} block
    | block
    ;
opt_else: /* empty */ | ELSE block ;
block: '{' {enter_scope();} items '}' {leave_scope();} ;
type: INT {$$=TY_INT;} | MONEY {$$=TY_MONEY;} | BOOL {$$=TY_BOOL;} | STRING {$$=TY_STRING;} ;
expr: or_expr {$$=$1;} ;
or_expr: and_expr {$$=$1;} | or_expr OR and_expr {$$=ev(logical($1.type,$3.type));} ;
and_expr: eq_expr {$$=$1;} | and_expr AND eq_expr {$$=ev(logical($1.type,$3.type));} ;
eq_expr: rel_expr {$$=$1;} | rel_expr EQ rel_expr {$$=ev(comparison($1.type,$3.type,1));} | rel_expr NE rel_expr {$$=ev(comparison($1.type,$3.type,1));} ;
rel_expr: add_expr {$$=$1;} | add_expr '<' add_expr {$$=ev(comparison($1.type,$3.type,0));} | add_expr '>' add_expr {$$=ev(comparison($1.type,$3.type,0));} | add_expr LE add_expr {$$=ev(comparison($1.type,$3.type,0));} | add_expr GE add_expr {$$=ev(comparison($1.type,$3.type,0));} ;
add_expr: mul_expr {$$=$1;} | add_expr '+' mul_expr {$$=arithmetic($1,$3,'+');} | add_expr '-' mul_expr {$$=arithmetic($1,$3,'-');} ;
mul_expr: unary {$$=$1;} | mul_expr '*' unary {$$=arithmetic($1,$3,'*');} | mul_expr '/' unary {$$=arithmetic($1,$3,'/');} | mul_expr '%' unary {$$=arithmetic($1,$3,'%');} ;
unary: primary {$$=$1;} | '!' unary {if($2.type!=TY_BOOL&&$2.type!=TY_INVALID)report("! requires bool");$$=ev($2.type==TY_BOOL?TY_BOOL:TY_INVALID);} | '-' unary {$$=negate($2);} ;
primary:
      INT_LIT {$$=ec(TY_INT,$1);}
    | MONEY_LIT {$$=ev(TY_MONEY);}
    | STRING_LIT {$$=ev(TY_STRING);}
    | TRUE {$$=ev(TY_BOOL);}
    | FALSE {$$=ev(TY_BOOL);}
    | IDENT {$$=ev(use_name($1));free($1);}
    | BALANCE '(' IDENT ')' {account_check($3);free($3);$$=ev(TY_MONEY);}
    | '(' expr ')' {$$=$2;}
    ;
%%
void yyerror(const char *s){fprintf(stderr,"Syntax error at line %d: %s\n",yylineno,s);}
