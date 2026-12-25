# Banking Transaction Compiler

## Execution Method on Windows (PowerShell)

Using Flex 2.5.4, Bison 2.4.1, and MinGW GCC.

Enter the project directory and compile:

```powershell
bison -dy parser.y
flex lexer.l
gcc -Wall -Wextra -O2 -o btl lex.yy.c y.tab.c main.c symbols.c
```

Run the tests (replace `YOUR_TEST.btl` with the actual filename from the `tests` directory):

```powershell
.\btl.exe tests\YOUR_TEST.btl
echo "exit=$LASTEXITCODE"
```

`exit=0` indicates that the check passed, while `exit=1` indicates the presence of lexical, syntactic, or semantic errors.
