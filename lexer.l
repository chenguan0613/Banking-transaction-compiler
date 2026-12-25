%option noyywrap yylineno nodefault
%x COMMENT
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "parser.tab.h"
int lexical_errors=0;
static char *copy_text(const char *s){size_t n=strlen(s)+1;char *p=malloc(n);if(!p)exit(2);memcpy(p,s,n);return p;}
static int bad(const char *s){fprintf(stderr,"Lexical error at line %d: invalid token '%s'\n",yylineno,s);lexical_errors++;return INVALID;}
%}
DIGIT [0-9]
ID [A-Za-z_][A-Za-z0-9_]*
%%
[ \t\r\n]+      ;
"//"[^\n]*       ;
"/*"             BEGIN(COMMENT);
<COMMENT>"*/"    BEGIN(INITIAL);
<COMMENT>\n      ;
<COMMENT>.       ;
<COMMENT><<EOF>> {fprintf(stderr,"Lexical error: unterminated comment\n");lexical_errors++;return INVALID;}
"account"        return ACCOUNT;
"int"            return INT;
"money"          return MONEY;
"bool"           return BOOL;
"deposit"        return DEPOSIT;
"withdraw"       return WITHDRAW;
"balance"        return BALANCE;
"if"             return IF;
"else"           return ELSE;
"while"          return WHILE;
"true"           return TRUE;
"false"          return FALSE;
"=="             return EQ;
"!="             return NE;
"<="             return LE;
">="             return GE;
"&&"             return AND;
"||"             return OR;
{DIGIT}+"."{DIGIT}{3,}   return bad(yytext);
{DIGIT}+"."{DIGIT}{1,2}  return MONEY_LIT;
{DIGIT}+"."              return bad(yytext);
{DIGIT}+         return INT_LIT;
{ID}             {yylval.str=copy_text(yytext);return IDENT;}
[+*/%(){};,=<>!-] return yytext[0];
.                return bad(yytext);
%%
