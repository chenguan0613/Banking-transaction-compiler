#include "symbols.h"
#include <stdio.h>
extern FILE * yyin;
extern int yyparse(void);
extern int lexical_errors, semantic_errors;
int main(int argc, char ** argv) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s source.btl\n", argv[0]);
        return 2;
    }
    yyin = fopen(argv[1], "r");
    if (!yyin) {
        perror(argv[1]);
        return 2;
    }
    int syntax_failed = yyparse();
    fclose(yyin);
    clear_symbols();
    if (syntax_failed || lexical_errors || semantic_errors) {
        fprintf(stderr,
                "Compilation failed (lexical=%d, semantic=%d, syntax=%s).\n",
                lexical_errors, semantic_errors,
                syntax_failed ? "failed" : "passed");
        return 1;
    }
    puts("Lexical analysis: PASSED\nSyntax analysis: PASSED\nSemantic "
         "analysis: PASSED\nCompilation successful.");
    return 0;
}
