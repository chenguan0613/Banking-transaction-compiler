#ifndef SYMBOLS_H
#define SYMBOLS_H

#include <stddef.h>

typedef enum
{
    TY_INVALID = 0,
    TY_INT,
    TY_MONEY,
    TY_BOOL,
    TY_STRING,
    TY_ACCOUNT
} Type;

typedef struct
{
    int overflow;
    long long value;
} LiteralInfo;

typedef struct
{
    int type;
    int is_literal;
    long long value;
} ExprInfo;

const char *type_name(Type t);

/* Lexical scopes. Depth 0 is the top-level scope. */
void enter_scope(void);
void leave_scope(void);
int scope_depth(void);

/*
 * Declare a symbol in the current scope.
 * Returns 1 on success, 0 if the name already exists in the same scope.
 * Shadowing a symbol from an outer scope is allowed.
 */
int declare_symbol(const char *name, Type type, int initialized);

/* Find the innermost visible symbol. Return 1 if found, 0 otherwise. */
int lookup_symbol(const char *name, Type *type, int *initialized);

/* Mark the innermost visible symbol as definitely initialized. */
int set_initialized(const char *name);

/*
 * Conservative definite-assignment support.
 * Before parsing the body of an if/while, save the current initialized
 * flags. After the construct, restore them: assignments made only inside
 * a conditional branch or loop are not assumed to have happened afterwards.
 */
void push_init_snapshot(void);
void pop_init_snapshot(void);

/*
 * Print every declaration recorded during parsing, in declaration order.
 * Symbols are shown with their scope and final initialization state.
 */
void print_symbol_table(void);

void clear_symbols(void);

#endif
