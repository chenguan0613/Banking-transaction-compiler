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
    unsigned long long magnitude; /* Non-negative literal magnitude. */
} LiteralInfo;

typedef struct
{
    int type;
    int is_literal;
    long long value;
    int requires_negation; /* Boundary magnitude accepted only under unary minus. */
    int line;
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
 * Definite-assignment support.
 *
 * Before parsing the body of an if/while, save the current initialized
 * flags. For an if statement with an else branch, start_else swaps the
 * saved state with the then-branch exit state so the else branch starts
 * from the state before the if; finish_else stores the intersection of the
 * two branch exit states. The outer pop_init_snapshot restores the final
 * result. For an if without else and for while, pop_init_snapshot restores
 * the state at entry.
 */
void push_init_snapshot(void);
void pop_init_snapshot(void);
void start_else(void);
void finish_else(void);

/*
 * Print every declaration recorded during parsing, in declaration order.
 * Symbols are shown with their scope and final initialization state.
 */
void print_symbol_table(void);

void clear_symbols(void);

#endif
