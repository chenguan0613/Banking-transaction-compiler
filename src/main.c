#include <stdio.h>
#include <stdlib.h>
#include <setjmp.h>

#include "symbols.h"

extern FILE *yyin;
extern int yyparse(void);

extern int lexical_errors;
extern int syntax_errors;
extern int semantic_errors;
extern jmp_buf compile_abort_jmp;

int main(int argc, char **argv)
{
    FILE *source;
    int parse_result;

    if (argc != 2)
    {
        fprintf(stderr, "Usage: %s <source.btl>\n", argv[0]);
        return 2;
    }

    source = fopen(argv[1], "r");
    if (source == NULL)
    {
        fprintf(stderr, "Cannot open source file: %s\n", argv[1]);
        return 2;
    }

    yyin = source;
    if (setjmp(compile_abort_jmp) == 0) {
        parse_result = yyparse();
    } else {
        parse_result = 1;
    }

    fclose(source);
    clear_symbols();

    if (lexical_errors != 0 || syntax_errors != 0 || semantic_errors != 0 || parse_result != 0)
    {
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
