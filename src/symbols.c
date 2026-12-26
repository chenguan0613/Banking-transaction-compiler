#include "symbols.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct
{
    char *name;
    Type type;
    int initialized;
    int depth;
    size_t record_index;
} Symbol;

typedef struct
{
    char *name;
    Type type;
    int initialized;
    int depth;
    int active;
} SymbolRecord;

typedef struct
{
    size_t count;
    unsigned char *initialized;
} InitSnapshot;

static Symbol *symbols = NULL;
static size_t symbol_count = 0;
static size_t symbol_capacity = 0;
static int current_depth = 0;

static SymbolRecord *symbol_history = NULL;
static size_t history_count = 0;
static size_t history_capacity = 0;

static InitSnapshot *snapshots = NULL;
static size_t snapshot_count = 0;
static size_t snapshot_capacity = 0;

const char *type_name(Type t)
{
    switch (t) {
    case TY_INT:
        return "int";
    case TY_MONEY:
        return "money";
    case TY_BOOL:
        return "bool";
    case TY_STRING:
        return "string";
    case TY_ACCOUNT:
        return "account";
    default:
        return "invalid";
    }
}

static char *duplicate_name(const char *s)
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

void enter_scope(void)
{
    current_depth++;
}

void leave_scope(void)
{
    while (symbol_count > 0 && symbols[symbol_count - 1].depth == current_depth) {
        symbol_history[symbols[symbol_count - 1].record_index].active = 0;
        free(symbols[symbol_count - 1].name);
        symbol_count--;
    }
    if (current_depth > 0) {
        current_depth--;
    }
}

int scope_depth(void)
{
    return current_depth;
}

int declare_symbol(const char *name, Type type, int initialized)
{
    size_t i;

    for (i = symbol_count; i > 0; i--) {
        if (symbols[i - 1].depth != current_depth) {
            break;
        }
        if (strcmp(symbols[i - 1].name, name) == 0) {
            return 0;
        }
    }

    if (symbol_count == symbol_capacity) {
        size_t new_capacity = (symbol_capacity == 0) ? 32 : symbol_capacity * 2;
        Symbol *grown = (Symbol *)realloc(symbols, new_capacity * sizeof(Symbol));
        if (grown == NULL) {
            fprintf(stderr, "out of memory\n");
            exit(2);
        }
        symbols = grown;
        symbol_capacity = new_capacity;
    }

    if (history_count == history_capacity) {
        size_t new_capacity = (history_capacity == 0) ? 32 : history_capacity * 2;
        SymbolRecord *grown = (SymbolRecord *)realloc(
            symbol_history, new_capacity * sizeof(SymbolRecord));
        if (grown == NULL) {
            fprintf(stderr, "out of memory\n");
            exit(2);
        }
        symbol_history = grown;
        history_capacity = new_capacity;
    }

    symbols[symbol_count].name = duplicate_name(name);
    symbols[symbol_count].type = type;
    symbols[symbol_count].initialized = initialized;
    symbols[symbol_count].depth = current_depth;
    symbols[symbol_count].record_index = history_count;

    symbol_history[history_count].name = duplicate_name(name);
    symbol_history[history_count].type = type;
    symbol_history[history_count].initialized = initialized;
    symbol_history[history_count].depth = current_depth;
    symbol_history[history_count].active = 1;
    history_count++;

    symbol_count++;
    return 1;
}

int lookup_symbol(const char *name, Type *type, int *initialized)
{
    size_t i;

    for (i = symbol_count; i > 0; i--) {
        if (strcmp(symbols[i - 1].name, name) == 0) {
            if (type != NULL) {
                *type = symbols[i - 1].type;
            }
            if (initialized != NULL) {
                *initialized = symbols[i - 1].initialized;
            }
            return 1;
        }
    }
    return 0;
}

int set_initialized(const char *name)
{
    size_t i;

    for (i = symbol_count; i > 0; i--) {
        if (strcmp(symbols[i - 1].name, name) == 0) {
            symbols[i - 1].initialized = 1;
            symbol_history[symbols[i - 1].record_index].initialized = 1;
            return 1;
        }
    }
    return 0;
}

void push_init_snapshot(void)
{
    size_t i;

    if (snapshot_count == snapshot_capacity) {
        size_t new_capacity = (snapshot_capacity == 0) ? 16 : snapshot_capacity * 2;
        InitSnapshot *grown = (InitSnapshot *)realloc(
            snapshots, new_capacity * sizeof(InitSnapshot));
        if (grown == NULL) {
            fprintf(stderr, "out of memory\n");
            exit(2);
        }
        snapshots = grown;
        snapshot_capacity = new_capacity;
    }

    snapshots[snapshot_count].count = symbol_count;
    snapshots[snapshot_count].initialized = NULL;
    if (symbol_count > 0) {
        snapshots[snapshot_count].initialized =
            (unsigned char *)malloc(symbol_count * sizeof(unsigned char));
        if (snapshots[snapshot_count].initialized == NULL) {
            fprintf(stderr, "out of memory\n");
            exit(2);
        }
        for (i = 0; i < symbol_count; i++) {
            snapshots[snapshot_count].initialized[i] =
                (unsigned char)symbols[i].initialized;
        }
    }
    snapshot_count++;
}

void pop_init_snapshot(void)
{
    InitSnapshot frame;
    size_t i;
    size_t n;

    if (snapshot_count == 0) {
        return;
    }

    snapshot_count--;
    frame = snapshots[snapshot_count];
    n = frame.count;
    if (n > symbol_count) {
        n = symbol_count;
    }
    for (i = 0; i < n; i++) {
        symbols[i].initialized = frame.initialized[i];
        symbol_history[symbols[i].record_index].initialized = frame.initialized[i];
    }
    free(frame.initialized);
    snapshots[snapshot_count].initialized = NULL;
}

void start_else(void)
{
    InitSnapshot *snapshot;
    size_t i;

    if (snapshot_count == 0) {
        return;
    }

    snapshot = &snapshots[snapshot_count - 1];
    for (i = 0; i < snapshot->count; i++) {
        unsigned char then_flag = (unsigned char)symbols[i].initialized;

        symbols[i].initialized = snapshot->initialized[i];
        symbol_history[symbols[i].record_index].initialized =
            snapshot->initialized[i];
        snapshot->initialized[i] = then_flag;
    }
}

void finish_else(void)
{
    InitSnapshot *snapshot;
    size_t i;

    if (snapshot_count == 0) {
        return;
    }

    snapshot = &snapshots[snapshot_count - 1];
    for (i = 0; i < snapshot->count; i++) {
        snapshot->initialized[i] =
            (unsigned char)(snapshot->initialized[i] && symbols[i].initialized);
    }
}

void print_symbol_table(void)
{
    size_t i;

    if (history_count == 0) {
        printf("(no symbols declared)\n");
        return;
    }

    printf("%-16s %-10s %-8s %-6s %-12s %s\n",
           "Name", "Kind", "Type", "Scope", "Initialized", "Status");
    for (i = 0; i < history_count; i++) {
        printf("%-16s %-10s %-8s %-6d %-12s %s\n",
               symbol_history[i].name,
               symbol_history[i].type == TY_ACCOUNT ? "account" : "variable",
               type_name(symbol_history[i].type),
               symbol_history[i].depth,
               symbol_history[i].initialized ? "yes" : "no",
               symbol_history[i].active ? "active" : "out-of-scope");
    }
}

void clear_symbols(void)
{
    size_t i;

    for (i = 0; i < symbol_count; i++) {
        free(symbols[i].name);
    }
    free(symbols);
    symbols = NULL;
    symbol_count = 0;
    symbol_capacity = 0;
    current_depth = 0;

    for (i = 0; i < history_count; i++) {
        free(symbol_history[i].name);
    }
    free(symbol_history);
    symbol_history = NULL;
    history_count = 0;
    history_capacity = 0;

    for (i = 0; i < snapshot_count; i++) {
        free(snapshots[i].initialized);
    }
    free(snapshots);
    snapshots = NULL;
    snapshot_count = 0;
    snapshot_capacity = 0;
}
