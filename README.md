# Banking Transaction Compiler

## Execution Method on Windows (PowerShell)

Using Flex 2.5.4, Bison 2.4.1, and MinGW GCC.

Enter the project directory and compile:

```powershell
bison -dy -o src/y.tab.c src/parser.y
flex -o src/lex.yy.c src/lexer.l
gcc -Wall -Wextra -O2 -o btl src/lex.yy.c src/y.tab.c src/main.c src/symbols.c
```

Run the tests (on Linux, `make test` runs all cases under `tests/valid`, `tests/lexical`, `tests/syntax`, and `tests/semantic`):

```powershell
.\btl.exe tests\valid\valid.btl
echo "exit=$LASTEXITCODE"
```

`exit=0` indicates that the check passed, while `exit=1` indicates the presence of lexical, syntactic, or semantic errors.
