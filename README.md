# Banking Transaction Compiler

A Flex/Bison compiler front end. It performs lexical, syntax, and semantic analysis only.

First, go to the project root. In the commands below, replace `YOUR_TEST.btl` with an actual test file name from `tests`.

## A. Windows (PowerShell + GnuWin32)

### Build

Run the following commands in the same PowerShell window:

```powershell
$env:BISON_PKGDATADIR = "C:\PROGRA~2\GnuWin32\share\bison"
bison -dy -o src/y.tab.c src/parser.y
cd src
flex lexer.l
cd ..
gcc -Wall -Wextra -O2 -o btl.exe src/lex.yy.c src/y.tab.c src/main.c src/symbols.c
Test-Path .\btl.exe
```

- `Test-Path` returns `True` only when `btl.exe` has been generated; `False` means `gcc` failed.
- If your Bison installation is in a different location, replace the first line with the short path to your Bison data directory. Set it again in every new PowerShell window.

### Only check if it passes

```powershell
.\btl.exe tests\YOUR_TEST.btl
```

### Show tokens and the symbol table

```powershell
.\btl.exe -v tests\YOUR_TEST.btl
```

### Run all tests

```powershell
.\scripts\run-tests.ps1
```

## B. Linux + Nix (Makefile)

### Build

After entering the project root:

```bash
nix develop
make
```

If direnv is configured, you can replace `nix develop` with `direnv allow`. `make` produces the `btl` binary without `.exe`.

### Only check if it passes

```bash
./btl tests/YOUR_TEST.btl
```

### Show tokens and the symbol table

```bash
./btl -v tests/YOUR_TEST.btl
```

### Run all tests

```bash
./scripts/run-tests.sh
```

You can also pass a custom manifest path: `./scripts/run-tests.sh path/to/manifest.csv`.

The manifest is maintained by hand; it is not generated automatically. Its columns are:

```text
File,Expected,ErrorPhase,ExpectedLine,ExpectedText
```

`ExpectedLine` and `ExpectedText` may be left empty. When present, the test runner checks the reported error line and a substring of the diagnostic output.

The test runner also requires accepted programs to print `Compilation successful.` with no error diagnostic. Rejected programs must print `Compilation failed.`, exactly one diagnostic, and a summary count of one for the expected error phase. A manifest with no test rows is reported as a configuration error and exits with code 2.

## Exit codes

- `0`: accepted
- `1`: compilation error
- `2`: invalid arguments or unable to open the file

For the complete specification, see [docs/spec.md](docs/spec.md).
