#include "symbols.h"
#include <stdlib.h>
#include <string.h>
typedef struct {
    char * name;
    Type type;
    int depth;
    int initialized;
} Symbol;
static Symbol * items = NULL;
static size_t count = 0, capacity = 0;
static int depth = 0;
const char * type_name(Type t) {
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
static char * copy(const char * s) {
    size_t n = strlen(s) + 1;
    char * p = malloc(n);
    if (!p)
        exit(2);
    memcpy(p, s, n);
    return p;
}
void enter_scope(void) { depth++; }
void leave_scope(void) {
    while (count && items[count - 1].depth == depth)
        free(items[--count].name);
    if (depth > 0)
        depth--;
}
int scope_depth(void) { return depth; }
int declare_symbol(const char * name, Type type, int init) {
    for (size_t i = count; i > 0; i--) {
        if (items[i - 1].depth < depth)
            break;
        if (strcmp(items[i - 1].name, name) == 0)
            return 0;
    }
    if (count == capacity) {
        capacity = capacity ? capacity * 2 : 32;
        items = realloc(items, capacity * sizeof(*items));
        if (!items)
            exit(2);
    }
    items[count++] = (Symbol){copy(name), type, depth, init};
    return 1;
}
int lookup_symbol(const char * name, Type * type, int * init) {
    for (size_t i = count; i > 0; i--)
        if (strcmp(items[i - 1].name, name) == 0) {
            if (type)
                *type = items[i - 1].type;
            if (init)
                *init = items[i - 1].initialized;
            return 1;
        }
    return 0;
}
int assign_symbol(const char * name, Type * type) {
    for (size_t i = count; i > 0; i--)
        if (strcmp(items[i - 1].name, name) == 0) {
            if (type)
                *type = items[i - 1].type;
            items[i - 1].initialized = 1;
            return 1;
        }
    return 0;
}
void clear_symbols(void) {
    while (count)
        free(items[--count].name);
    free(items);
    items = NULL;
    capacity = 0;
    depth = 0;
}
