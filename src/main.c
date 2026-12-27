#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <setjmp.h>

#include "symbols.h"

extern FILE *yyin;
extern int yyparse(void);
extern void release_lexer(void);

extern int lexical_errors;
extern int syntax_errors;
extern int semantic_errors;
extern jmp_buf compile_abort_jmp;
extern int token_count;

int verbose_mode = 0;

static void print_usage(FILE *stream, const char *program)
{
    fprintf(stream, "Usage: %s [-v|--verbose] <source.btl>\n", program);
}

int main(int argc, char **argv)
{
    FILE *source;
    int parse_result;
    const char *source_path = NULL;
    int i;

    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-v") == 0 || strcmp(argv[i], "--verbose") == 0) {
            verbose_mode = 1;
        } else if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
            print_usage(stdout, argv[0]);
            return 0;
        } else if (argv[i][0] == '-') {
            print_usage(stderr, argv[0]);
            return 2;
        } else if (source_path == NULL) {
            source_path = argv[i];
        } else {
            print_usage(stderr, argv[0]);
            return 2;
        }
    }

    if (source_path == NULL) {
        print_usage(stderr, argv[0]);
        return 2;
    }

    source = fopen(source_path, "r");
    if (source == NULL) {
        fprintf(stderr, "Cannot open source file: %s\n", source_path);
        return 2;
    }

    if (verbose_mode) {
        printf("=== Lexical outputs ===\n");
        printf("%-6s %-12s %s\n", "Line", "Token", "Lexeme");
    }

    yyin = source;
    if (setjmp(compile_abort_jmp) == 0) {
        parse_result = yyparse();
    } else {
        parse_result = 1;
    }
    release_lexer();

    if (verbose_mode) {
        printf("\n=== Symbol table ===\n");
        print_symbol_table();
    }

    fclose(source);
    clear_symbols();

    if (verbose_mode) {
        printf("\n=== Summary ===\n");
        printf("Tokens scanned: %d\n", token_count);
    }

    if (lexical_errors != 0 || syntax_errors != 0 || semantic_errors != 0 || parse_result != 0) {
        fprintf(stderr, "Compilation failed. "
                        "(lexical: %d, syntax: %d, semantic: %d)\n",
                lexical_errors, syntax_errors, semantic_errors);
        return 1;
    }

    printf("Lexical analysis: PASSED\n");
    printf("Syntax analysis: PASSED\n");
    printf("Semantic analysis: PASSED\n");
    printf("Compilation successful.\n");
    return 0;
}
