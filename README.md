# Banking Transaction Compiler

## Execution Method on Windows (PowerShell)

Using Flex 2.5.4, Bison 2.4.1, and MinGW GCC.

### Compile

Run in the project directory:

```powershell
bison -dy -o src/y.tab.c src/parser.y
flex -o src/lex.yy.c src/lexer.l
gcc -Wall -Wextra -O2 -o btl src/lex.yy.c src/y.tab.c src/main.c src/symbols.c
```

### Run

#### 1. Only check if it passes

```powershell
.\btl.exe tests\valid.btl
```

Output upon passing:

```text
Lexical analysis: PASSED
Syntax analysis: PASSED
Semantic analysis: PASSED
Compilation successful.
```

When an error occurs, report only the first lexical, syntactic, or semantic error.

#### 2. Examine the lexical output and symbol table

```powershell
.\btl.exe -v tests\valid.btl
```

`-v` can also be written as `--verbose`. It provides additional output in three sections:

- `Lexical outputs`: line number, token type, and the original source code text
- `Symbol table`: name, category, type, scope, initialization status, and current state
- `Summary`: total number of tokens and the results from each stage

Sample excerpt:

```text
=== Lexical outputs ===
Line   Token        Lexeme
1      ACCOUNT      account
1      IDENT        alice
1      ;            ;

=== Symbol table ===
Name             Kind       Type     Scope  Initialized  Status
alice            account    account  0      yes          active

=== Summary ===
Tokens scanned: 15
Lexical analysis: PASSED
```

#### 3. Batch Testing

```powershell
.\run-tests.ps1
```

Expected results are provided in `tests/manifest.csv`; the script does not hardcode the list of test files. It verifies whether each test passes and, in the event of a failure, checks that it occurred during the correct error phase.

Current results：

```text
Total: 38, mismatches: 0
```

If PowerShell does not allow scripts to run:

```powershell
powershell -ExecutionPolicy Bypass -File .\run-tests.ps1
```

### Exit code

- `0`: Passed
- `1`: Compilation error(s) present
- `2`: Invalid arguments or unable to open file

For the complete language specification, see [docs/spec.md](docs/spec.md).
