# BTL: Banking Transaction Language
## Syntax and Semantics Specification (Simplified v1.0)

**Project:** Banking Transaction Compiler (Deposits, Withdrawals, Balance)  
**Implementation:** Flex, Bison, C  
**File extension:** `.btl`  
**Status:** Proposed specification; implemented features must be verified against the final compiler.

## 1. Purpose and Scope

BTL is a small, statically typed language for declaring bank accounts, depositing and withdrawing money, and querying balances. It also supports simple variables, arithmetic, `if`/`else`, and `while` to demonstrate lexical, syntax, and semantic analysis. The required compiler front end checks programs; an optional interpreter can execute accepted transactions. Native code generation is **not** part of this version.

### Supported constructs
- Account declarations: `account alice;`
- Banking statements: `deposit(alice, 100.00);`, `withdraw(alice, 25.00);`, `transfer(alice, bob, 25.00);`, `balance(alice);`
- Balance expressions: `money available = balance(alice);`
- Types: `int`, `money`, `bool`, `string`, plus the special declaration type `account`
- Variable declarations, assignments, arithmetic, comparisons, logical expressions
- Braced `if`/`else` and `while` statements, including nesting
- String literals and `print(expr);` built-in statement

### Excluded from v1.0
User-defined functions, `double`, `rate`, `enum`, custom user fields, arrays, `for`, `break`, `return`, and persistent storage.

## 2. Lexical Rules

BTL is case-sensitive. ASCII spaces, tabs and newlines separate tokens but do not terminate statements. Every simple statement ends with `;`. Blocks use `{` and `}`. Comments are ignored.

| Token category | Examples / rule |
|---|---|
| Keywords | `account`, `int`, `money`, `bool`, `string`, `deposit`, `withdraw`, `transfer`, `balance`, `print`, `if`, `else`, `while`, `true`, `false` |
| Identifier | `[A-Za-z_][A-Za-z0-9_]*`; cannot be a keyword |
| Integer literal | `0` or `[1-9][0-9]*` |
| Money literal | `(0|[1-9][0-9]*)\.[0-9]{1,2}` (e.g. `10.0`, `10.50`) |
| String literal | `"..."` on one line; `\"` and `\\` escape quote and backslash; unterminated strings are lexical errors |
| Boolean literal | `true`, `false` |
| Arithmetic | `+`, `-`, `*`, `/`, `%` |
| Comparison | `==`, `!=`, `<`, `<=`, `>`, `>=` |
| Logical | `&&`, `||`, `!` |
| Assignment | `=` |
| Delimiters | `(`, `)`, `{`, `}`, `,`, `;` |
| Comments | `//` to end of line; `/* ... */` (not nested) |

A negative number is unary `-` followed by a positive literal, not a separate negative token. Money literals **must** include a decimal point: `100` is `int`; `100.00` is `money`. More than two digits after the decimal point is an invalid money literal. Literal values must fit their target representation; out-of-range literals are reported as lexical or semantic diagnostics, consistently with the implementation.

## 3. Data Types and Storage

| Type | Meaning | Suggested C representation |
|---|---|---|
| `int` | Signed integer | `int64_t` |
| `money` | Amount in cents | `int64_t` |
| `bool` | `true` or `false` | `bool` |
| `string` | Sequence of characters | `char *` |
| `account` | Named account with balance | Symbol-table entry; optional runtime record |

`money` is a **distinct type** even though its underlying representation is also an integer. `100.50` is stored as 10050 cents; `0.01` is stored as 1 cent. Money literals allow exactly one or two fractional digits. The language assumes one currency with 100 cents per major unit. Balances initially equal `0.00` and cannot be assigned directly.

There are **no implicit conversions** between `int`, `money`, `bool`, and `string`.

### Arithmetic typing

| Operands / operation | Result | Valid? |
|---|---|---|
| `int + - * / % int` | `int` | Yes |
| `money + money`, `money - money` | `money` | Yes |
| `money * int`, `int * money` | `money` | Yes |
| `money / int` | `money` | Yes |
| `money + int`, `money * money`, `money / money` | — | No |
| Any arithmetic involving `bool` | — | No |
| `%` involving `money` | — | No |

Integer division truncates toward zero. `money / int` rounds to the nearest cent, with exact ties rounded to even. Arithmetic overflow is a runtime error. Division or modulo by a constant expression that evaluates to zero (e.g. `10 / 0` or `x % (3 - 3)`) is rejected at compile time as a semantic error. Unary `-` accepts `int` or `money`; unary `!` accepts `bool`.

### Comparison and logic
- `<`, `<=`, `>`, `>=`: operands must both be `int` or both be `money`; result is `bool`.
- `==`, `!=`: operands must have the same type (`int`, `money`, `bool`, or `string`); result is `bool`. Relational operators are not defined for `string`.
- `&&`, `||`: both operands must be `bool`, with short-circuit evaluation.
- `!`: operand must be `bool`.
- Account names are not ordinary values and cannot be compared or assigned.

### Operator precedence (highest to lowest)

| Level | Operators | Associativity |
|---|---|---|
| 1 | Parentheses | Grouping |
| 2 | Unary `!`, unary `-` | Right |
| 3 | `*`, `/`, `%` | Left |
| 4 | `+`, `-` | Left |
| 5 | `<`, `<=`, `>`, `>=` | Non-associative |
| 6 | `==`, `!=` | Non-associative |
| 7 | `&&` | Left |
| 8 | `||` | Left |

Chained comparisons (`a < b < c`) and chained equality (`a == b == c`) are disallowed. Assignment is a statement, not an expression.

## 4. Declarations, Assignment, and Scope

```btl
account alice;
int count = 0;
money amount = 100.00;
bool active = true;

amount = amount + 25.50;
```

- An identifier must be declared before use.
- Duplicate declarations in the same scope are semantic errors, including collisions between accounts and variables.
- An assignment requires an ordinary variable on the left and a same-typed expression on the right.
- A variable may be declared without an initializer, but must be definitely initialized before reading it.
- `{ ... }` introduces a lexical scope. Inner blocks can access outer declarations; shadowing an outer name is allowed. A name declared in an inner block is not visible outside it.
- Account declarations are allowed **only at top level** to keep the banking runtime simple.
- Account identifiers are passed directly to banking constructs, not through account-valued variables.

For a minimal definite-assignment implementation, variables initialized in their declaration or assigned unconditionally in the same block are safe to read. Assignments made only in a conditional branch or loop are not assumed to have happened after that construct unless a stronger control-flow analysis is implemented.

## 5. Banking Constructs and Semantics

Banking statements are checked statically by the front end; runtime effects such as balance changes are part of an optional interpreter.

### 5.1 Account declaration

```btl
account alice;
```

Creates a named account with an initial balance of `0.00`. Duplicate account names are semantic errors.

### 5.2 Deposit

```btl
deposit(alice, 100.00);
```

- First argument must name a declared `account`.
- Second argument must be a `money` expression.
- At runtime, amount must be **greater than zero**.
- Successful deposit increases the account balance.
- Overflow rejects the transaction; balance remains unchanged.

### 5.3 Withdraw

```btl
withdraw(alice, 25.00);
```

- Same static argument rules as `deposit`.
- At runtime, amount must be greater than zero and no greater than the available balance.
- Successful withdrawal decreases the balance.
- An invalid amount or insufficient funds rejects the transaction without changing the balance.

### 5.4 Balance query

```btl
balance(alice);                    // Statement: display balance
money available = balance(alice); // Expression: return money
```

`balance` requires one declared account identifier. As an expression it has type `money`. As a statement it displays the current balance if runtime execution is implemented.

### 5.5 Transfer

```btl
transfer(alice, bob, 25.00);
```

- `transfer(sender, receiver, amount);` takes two declared account identifiers and a `money` expression.
- The first account is the sender and the second is the receiver.
- At runtime, amount must be greater than zero and no greater than the sender's available balance; the sender is debited and the receiver credited atomically.
- Invalid arguments or insufficient funds reject the transaction without changing either balance.

### 5.6 Print

```btl
print("hello");
print(amount);
print(balance(alice));
```

`print` requires one parenthesized expression of any value type (`int`, `money`, `bool`, `string`). Account names are not values and cannot be printed. The required front end only checks the argument; an optional interpreter displays it.

### Compile-time versus runtime

The **required static analyzer** validates declarations, account names, operand types, and syntax. It does not need to execute transactions or determine dynamic account balances. A **separate optional interpreter** performs actual deposits, withdrawals, and balance queries. In that interpreter, a rejected transaction produces a runtime diagnostic and terminates execution with a nonzero status; prior successful transactions are not rolled back. No `error` type is exposed in BTL v1.0.

## 6. Control Flow

Conditions must have type `bool`; braces are mandatory.

```btl
account alice;
deposit(alice, 100.00);

if (balance(alice) >= 50.00) {
    withdraw(alice, 50.00);
} else {
    balance(alice);
}

int i = 0;
while (i < 3) {
    deposit(alice, 10.00);
    i = i + 1;
}
```

`if`/`else` and `while` may be nested. `else` attaches to the immediately preceding `if` in the grammar. A loop repeats while its condition is true. Infinite loops are possible and are the programmer's responsibility.

## 7. Grammar (EBNF)

The grammar below is a readable language definition. Convert it into Bison productions and resolve optional/repeated forms explicitly. Curly braces in **quoted terminals** are source characters; EBNF repetition is written with `*` below.

```ebnf
program          = statement* EOF ;
statement        = account_decl | variable_decl | assignment
                 | deposit_stmt | withdraw_stmt | transfer_stmt | balance_stmt | print_stmt
                 | if_stmt | while_stmt | block ;
account_decl     = "account" IDENTIFIER ";" ;
variable_decl    = type IDENTIFIER ("=" expression)? ";" ;
type             = "int" | "money" | "bool" | "string" ;
assignment       = IDENTIFIER "=" expression ";" ;
deposit_stmt     = "deposit" "(" IDENTIFIER "," expression ")" ";" ;
withdraw_stmt    = "withdraw" "(" IDENTIFIER "," expression ")" ";" ;
transfer_stmt    = "transfer" "(" IDENTIFIER "," IDENTIFIER "," expression ")" ";" ;
balance_stmt     = balance_expr ";" ;
balance_expr     = "balance" "(" IDENTIFIER ")" ;
print_stmt       = "print" "(" expression ")" ";" ;
if_stmt          = "if" "(" expression ")" block ("else" block)? ;
while_stmt       = "while" "(" expression ")" block ;
block            = "{" statement* "}" ;
expression       = logical_or ;
logical_or       = logical_and ("||" logical_and)* ;
logical_and      = equality ("&&" equality)* ;
equality         = relational (("==" | "!=") relational)? ;
relational       = additive (("<" | "<=" | ">" | ">=") additive)? ;
additive         = multiplicative (("+" | "-") multiplicative)* ;
multiplicative   = unary (("*" | "/" | "%") unary)* ;
unary            = ("!" | "-") unary | primary ;
primary          = INT_LITERAL | MONEY_LITERAL | STRING_LITERAL | BOOL_LITERAL
                 | IDENTIFIER | balance_expr | "(" expression ")" ;
```

**Context restriction:** `account_decl` is syntactically shown as a statement for simplicity, but is valid only at top level. The parser can enforce this with a separate `top_level_statement` production, or the semantic analyzer can reject nested account declarations. No empty `deposit`/`withdraw` arguments are permitted.

## 8. Static Semantic Checks

The symbol table records at least `name`, `kind`, `type`, `scope`, and initialization status. Required diagnostics include:

1. Undeclared variable or account.
2. Duplicate declaration in the same scope.
3. Use of an uninitialized variable.
4. Assignment to an account name or incompatible variable type.
5. Invalid operand types (e.g. `money + int`).
6. Non-Boolean `if`/`while` condition.
7. Banking operation using a non-account first argument.
8. Banking operation using a non-money amount.
9. `balance()` using an undeclared or non-account name.
10. `transfer()` with an undeclared or non-account sender/receiver.
11. Access to an out-of-scope variable.

A syntactically valid program may still fail semantic analysis. The compiler must not report success if any lexical, syntax, or semantic error remains.

## 9. Error Handling and Output

The Flex scanner detects invalid characters and malformed literals. The Bison parser detects invalid statement order, missing operands, and missing delimiters. Semantic actions or a later AST pass detect type and declaration errors. Include source line numbers in diagnostics (columns if available).

Illustrative outputs (not claimed as actual implementation output):

```text
Compilation successful.
```

```text
Semantic error at line 3: deposit amount must be money, got int.
Compilation failed.
```

The required front end may print only success/error diagnostics. If the optional interpreter is implemented, `balance(alice);` prints a monetary value with two decimal places, e.g. `Balance alice: 75.00`.

## 10. Example Program

```btl
// Simple banking transactions
account alice;
account bob;
money amount = 100.00;
int count = 0;

deposit(alice, amount);
if (balance(alice) >= 30.00) {
    withdraw(alice, 30.00);
}

while (count < 3) {
    deposit(bob, 20.00);
    count = count + 1;
}

balance(alice);
balance(bob);
```

**Static-analysis expectation:** Accepted.  
**Optional execution expectation:** `alice = 70.00`, `bob = 60.00`.

## 11. Suggested Test Matrix

The project report must document **expected results, actual observed results, and error handling** for at least 15 tests. This is a proposed matrix; actual results must come from running the compiler.

| ID | Scenario | Expected |
|---|---|---|
| T01 | Valid account declarations | Accept |
| T02 | Valid deposit and balance | Accept |
| T03 | Valid withdrawal | Accept |
| T04 | Arithmetic precedence `2 + 3 * 4` | Accept |
| T05 | Money multiplication by int | Accept |
| T06 | Nested `if` statements | Accept |
| T07 | `while` loop | Accept |
| T08 | Nested loops | Accept |
| T09 | Invalid character `$` | Lexical error |
| T10 | Malformed money `10.123` | Lexical error |
| T11 | Missing semicolon | Syntax error |
| T12 | Missing closing brace | Syntax error |
| T13 | Missing closing parenthesis | Syntax error |
| T14 | Undeclared account | Semantic error |
| T15 | Duplicate declaration | Semantic error |
| T16 | `money` assigned an `int` | Semantic error |
| T17 | `money + int` | Semantic error |
| T18 | Non-Boolean `if` condition | Semantic error |
| T19 | Deposit with `int` amount | Semantic error |
| T20 | Variable used outside its block | Semantic error |

For optional runtime testing, add insufficient funds, zero deposit, division by zero, and integer overflow. These are not substitutes for the required compiler-phase tests.

## 12. Limitations and Future Enhancements

**Limitations:** single-file programs; no user-defined functions; no user-defined records; no currency conversion; no persistent accounts; no authentication; limited 64-bit money range; no machine-code backend in the required implementation.

**Future enhancements (at least five for the report):**
1. **C code generation:** translate validated BTL programs to C and compile with GCC.
2. **Persistent account storage:** retain balances and transaction logs across runs.
3. **Additional types:** add `rate` and decimal-safe interest calculations.
4. **Functions and parameters:** reuse transaction logic without duplicating code.
5. **Improved syntax error recovery:** report multiple independent errors per compilation.
6. **Arrays and account collections:** process many accounts in a single program.
7. **Data-flow analysis:** improve definite-assignment checks across branches and loops.

---

**Implementation note:** Prioritize correct Flex tokens, Bison grammar, symbol-table checks, and 15+ recorded tests before adding optional transaction execution or C code generation.
