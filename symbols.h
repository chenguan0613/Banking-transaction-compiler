#ifndef SYMBOLS_H
#define SYMBOLS_H
#include <stddef.h>
typedef enum { TY_INVALID = 0, TY_INT, TY_MONEY, TY_BOOL, TY_STRING, TY_ACCOUNT } Type;
typedef struct { Type type; int known; long long value; } ExprInfo;
const char * type_name(Type t);
void enter_scope(void);
void leave_scope(void);
int scope_depth(void);
int declare_symbol(const char * name, Type type, int initialized);
int lookup_symbol(const char * name, Type * type, int * initialized);
int assign_symbol(const char * name, Type * type);
void clear_symbols(void);
#endif
