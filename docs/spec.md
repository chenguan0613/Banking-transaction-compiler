# BTL: Banking Transaction Language

## Syntax and Semantics Specification (Simplified v1.0)

**Project:** Banking Transaction Compiler (Deposits, Withdrawals, Balance)
**Implementation:** Flex, Bison, C
**File extension:** `.btl`
**Status:** Front-end specification; runtime execution is not part of this version.

## 1. Purpose and Scope

BTL is a small, statically typed language for declaring bank accounts and
writing deposit, withdrawal, transfer, and balance-query operations. It also
supports simple variables, arithmetic, strings, `if`/`else`, `while`, and
`print`, to demonstrate lexical, syntax, and static semantic analysis.

This revision specifies the compiler front end only. The required implementation
performs lexical, syntax, and static semantic analysis. It does not include an
interpreter or runtime: account balances are not maintained or changed, and
`deposit`, `withdraw`, `transfer`, `balance`, and `print` statements are checked
but not executed. Native code generation is not part of this version.

### Supported constructs

- Account declarations: `account alice;`
- Banking statements: `deposit(alice, 100.00);`, `withdraw(alice, 25.00);`, `transfer(alice, bob, 50.00);`, `balance(alice);`
- Balance expressions: `money available = balance(alice);`
- Print statements: `print(expression);`
- Types: `int`, `money`, `bool`, `string`, plus the special declaration type `account`
- Variable declarations, assignments, arithmetic, comparisons, logical expressions, and string equality
- Braced `if`/`else` and `while` statements, including nesting and standalone blocks

### Excluded from this version

- Login/logout, users, passwords, User ID, Account ID, status/frozen state
- Preloaded account data, open-account or registration statements
- `check_balance` and `statement`
- Fees, transaction records, transaction numbers, and transaction execution
- Runtime balance changes, balance display, and print output
- User-defined functions, `double`, `enum`, `error`, `null`, custom user fields, arrays, `for`, `break`, `continue`, `return`
- Persistent storage and native code generation

## 2. Lexical Rules

BTL is case-sensitive. ASCII spaces, tabs, and newlines separate tokens but do
not terminate statements. Every simple statement ends with `;`. Blocks use `{`
and `}`. Comments are ignored.

| Token category | Examples / rule |
|---|---|
| Keywords | `account`, `int`, `money`, `bool`, `string`, `deposit`, `withdraw`, `transfer`, `balance`, `if`, `else`, `while`, `true`, `false`, `print` |
| Identifier | `[A-Za-z_][A-Za-z0-9_]*`; cannot be a keyword |
| Integer literal | `0` or `[1-9][0-9]*` |
| Money literal | `(0\|[1-9][0-9]*)\.[0-9]{1,2}` (e.g. `10.0`, `10.50`, `100.00`) |
| String literal | Double-quoted sequence of zero or more characters other than `"` and newline; escape sequences are not supported; empty string is allowed |
| Boolean literal | `true`, `false` |
| Arithmetic | `+`, `-`, `*`, `/`, `%` |
| Comparison | `==`, `!=`, `<`, `<=`, `>`, `>=` |
| Logical | `&&`, `\|\|`, `!` |
| Assignment | `=` |
| Delimiters | `(`, `)`, `{`, `}`, `,`, `;` |
| Comments | `//` to end of line; `/* ... */` (not nested) |

A negative number is unary `-` followed by a positive literal, not a separate
negative token. The minimum signed `int` and `money` values may be written as
`-2147483648` and `-92233720368547758.08`; the boundary magnitude is accepted
only when it is used as the operand of unary minus. Money literals must include
a decimal point: `100` is `int`; `100.00` is `money`. More than two digits after
the decimal point is an invalid money literal. Literal range checks are
specified in Section 8.

At the source level, `money` literals denote RM amounts. The implementation does
not use `double`; any future runtime representation is expected to use signed
64-bit integer cents, as described in Section 3.

## 3. Data Types and Internal Representation

| Type | Meaning | Requirements |
|---|---|---|
| `int` | Signed integer | 32-bit target range for literal checking; arithmetic result types are checked statically |
| `money` | RM amount | Internally represented as a signed 64-bit integer number of cents; no `double` |
| `bool` | `true` or `false` | Used for conditions and logical operations |
| `string` | Character sequence | Only `==` and `!=` are allowed |
| `account` | Named account | Special declaration type; not an ordinary value |

`account` is not a variable type. Accounts are brought into scope only by account
declarations, and account names are passed directly to banking operations.

### Money representation

The source language writes RM amounts with a decimal point, for example:

```btl
money amount = 1500.00;
```

For any future evaluation, the required internal representation is an integer
number of cents:

```text
1500.00 RM -> 150000 cents
100.50 RM  -> 10050 cents
0.01 RM    -> 1 cent
0.00 RM    -> 0 cents
```

The program cannot write `150000` as a `money` value; `150000` is an `int`.
There are no implicit conversions between `int` and `money`.

### Arithmetic typing

| Operands / operation | Result | Valid? |
|---|---|---|
| `int + - * / % int` | `int` | Yes |
| `money + money`, `money - money` | `money` | Yes |
| `money * int`, `int * money` | `money` | Yes |
| `money / int` | `money` | Yes |
| `money / money` | `int` | Yes |
| `money % money` | `money` | Yes |
| `money * money`, `money + int`, `money - int`, `int / money`, `int % money` | — | No |
| Any arithmetic involving `bool` or `string` | — | No |
| `%` involving `bool` or `string` | — | No |

Unary `-` accepts `int` or `money`; unary `!` accepts `bool`.

The front end checks these result types but does not evaluate expressions.
Runtime arithmetic, including division rounding, overflow behavior for computed
values, and short-circuit evaluation, is not part of this version. Statically
checked literal cases are specified in Section 8.

### Comparison and logic

- `<`, `<=`, `>`, `>=`: both operands must be `int` or both must be `money`; result is `bool`.
- `==`, `!=`: both operands must have the same type from `int`, `money`, `bool`, or `string`; result is `bool`.
- `&&`, `||`: both operands must be `bool`; result is `bool`.
- `!`: operand must be `bool`.
- Account names are not ordinary values and cannot be compared, assigned, or printed.
- `string` values support only `==` and `!=`.
- Chained comparisons such as `a < b < c` and `a == b == c` are not accepted.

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

Assignment is a statement, not an expression.

## 4. Declarations, Assignment, and Scope

```btl
account alice;
int count = 0;
money amount = 100.00;
bool active = true;
string label = "ready";

amount = amount + 25.50;
```

- An identifier must be declared before use.
- Duplicate declarations in the same scope are semantic errors, including collisions between accounts and variables.
- An assignment requires an ordinary variable on the left and a same-typed expression on the right.
- A variable may be declared without an initializer, but must be definitely initialized before it is read.
- `{ ... }` introduces a lexical scope. Inner blocks can access outer declarations; shadowing an outer name is allowed. A name declared in an inner block is not visible outside it.
- Account declarations are allowed only at top level.
- Account identifiers are passed directly to banking constructs, not through account-valued variables.
- `balance` is a reserved keyword for the balance-query function. It cannot be used as a variable name. It is not a read-only variable in this version.
- Account declarations and variables share the same symbol-table namespace within a scope.

For the definite-assignment check, variables initialized in their declaration or
assigned unconditionally in the same block are safe to read. For an `if`
statement with an `else` branch, a variable is definitely initialized after the
`if` if it was initialized before the statement or initialized at the end of both
branches. For an `if` statement without an `else` branch and for `while` loops,
assignments made inside the construct are not assumed to have happened after it.

Account declarations have no runtime balance state in this version. The
compiler records them for static checking of banking operations.

## 5. Banking and Print Operations

All operations below are **compile-time checked only** in this version.

### 5.1 Account declaration

```btl
account alice;
```

The compiler records `alice` as an account name. Duplicate declared names in the
same scope are semantic errors. Account declarations are allowed only at top
level.

### 5.2 Deposit

```btl
deposit(alice, 100.00);
```

- First argument must name a declared `account`.
- Second argument must be an expression of type `money`.
- Exactly two arguments are required.
- This is a statement, not an expression.
- If the amount argument is a numeric literal (a money literal, optionally preceded by unary minus), it must be greater than zero. This is checked at compile time.
- No compile-time multiple-of-10 check is required for the amount.
- The operation is not executed in this version.

### 5.3 Withdraw

```btl
withdraw(alice, 25.00);
```

- The same static argument rules as `deposit` apply.
- Exactly two arguments are required.
- No compile-time multiple-of-10 or balance check is required for the amount.
- The operation is not executed in this version.

### 5.4 Balance query

```btl
balance(alice);                    // Statement form
money available = balance(alice);  // Expression form
```

- The argument must name a declared account.
- As an expression, the result type is `money`.
- As a statement, it has no value.
- `balance` is a function-like query, not a standalone read-only variable.
- No balance is displayed in this version.

### 5.5 Transfer

```btl
transfer(alice, bob, 50.00);
```

- First and second arguments must name declared accounts.
- The two accounts must be different; transferring to the same account is a compile-time semantic error.
- Third argument must be an expression of type `money`.
- If the amount argument is a numeric literal (a money literal, optionally preceded by unary minus), it must be greater than zero. This is checked at compile time.
- Exactly three arguments are required.
- This is a statement, not an expression.
- No fee is charged or specified by this version.
- No runtime balance check, fee check, or account update is part of this version.

### 5.6 Print

```btl
print(expression);
```

- Exactly one expression argument is required.
- The expression must have type `int`, `money`, `bool`, or `string`.
- `account` is not a value and cannot be printed.
- `print` is a statement and has no return value.
- The compiler checks the expression type but does not execute the statement or produce output.

### 5.7 Compile-time versus runtime

The required implementation stops at compile-time checking. It does not execute
bank transactions, maintain balances, display balances, print values, charge
fees, or write transaction records. Those behaviors are outside this version.

## 6. Control Flow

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

Conditions must have type `bool`; braces are mandatory. `if`/`else` and `while`
may be nested. `else` attaches to the immediately preceding `if`. A standalone
block `{ ... }` is also a statement and introduces its own scope. No loop
iteration limit is part of this version because loops are not executed.

## 7. Grammar (EBNF)

The grammar below is a readable language definition. Curly braces in quoted
terminals are source characters; EBNF repetition is written with `*` below.

```ebnf
program          = statement* EOF ;
statement        = account_decl | variable_decl | assignment
                 | deposit_stmt | withdraw_stmt | transfer_stmt
                 | balance_stmt | print_stmt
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

**Context restriction:** `account_decl` is syntactically a statement for
simplicity, but is valid only at top level. The semantic analyzer rejects nested
account declarations. `balance` cannot be used as a variable name.

## 8. Static Semantic Checks

The symbol table records at least `name`, `kind`, `type`, `scope`, and
initialization status.

Required checks include:

1. Undeclared variable or account.
2. Duplicate declaration in the same scope, including account/variable collisions.
3. Use of an uninitialized variable.
4. Assignment to an account name or incompatible variable type.
5. Invalid operand types, including `money * money`, `money + int`, `int / money`, string arithmetic, and bool arithmetic.
6. Non-Boolean `if`/`while` condition.
7. `deposit`/`withdraw` first argument not an account; `transfer` account arguments not declared accounts.
8. `deposit`/`withdraw`/`transfer` amount not of type `money`.
9. `transfer` with the same account as both source and destination.
10. `balance` using an undeclared or non-account name.
11. Access to an out-of-scope variable.
12. Account declarations outside the top level.
13. Account names used as ordinary values.
14. `print` with an invalid expression type or an account argument.
15. String operands using an operation other than `==` or `!=`.
16. `int` literal outside the 32-bit range, or `money` literal outside the 64-bit “cent” range.
17. Literal zero as a divisor: `0` for integer division/modulo or `money / int`; `0.00` for `money / money` or `money % money`.
18. A `deposit`, `withdraw`, or `transfer` whose amount is a literal not greater than zero.
19. No compile-time multiple-of-10 check is required for `deposit`/`withdraw` amounts; this version intentionally omits that check.

A syntactically valid program may still fail semantic analysis. The compiler
must not report success if any lexical, syntax, or semantic error remains.

The type-checking rules from Section 3 apply to all expressions. In particular,
there are no implicit conversions, relational comparison requires the same
numeric type, and `bool` and `string` support only equality comparison.

## 9. Error Handling and Output

The Flex scanner detects invalid characters, malformed money literals,
unterminated string literals, and unterminated block comments. The Bison parser
detects invalid statement structure, missing operands, and missing delimiters.
Semantic checks detect the errors listed in Section 8.

- Reporting stops at the first lexical, syntax, or semantic error. The compiler
  does not continue to report additional errors in the same compilation.
- Diagnostics include the source line number; a column may be included.
- If any error is found, the program is not accepted.
- Successful compilation prints a success result such as:

```text
Lexical analysis: PASSED
Syntax analysis: PASSED
Semantic analysis: PASSED
Compilation successful.
```

- This version does not execute the compiled program and therefore has no
  runtime-error or runtime-cancel categories. It does not print balances or
  `print` output.

## 10. Example Program

```btl
account alice;
account bob;
money amount = 100.00;
string label = "ready";
bool active = true;
bool same = label == "ready";

deposit(alice, amount);
transfer(alice, bob, 20.00);

if (balance(alice) >= 50.00) {
    withdraw(alice, 10.00);
}

while (active) {
    print(label);
    active = false;
}

balance(alice);
print(balance(alice));
print(same);
```

**Static-analysis expectation:** Accepted. No execution is performed.

## 11. Suggested Test Matrix

The project report must document expected results, actual observed results, and
error handling for at least 15 tests. The following matrix is a starting point.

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
| T21 | Valid string declaration and equality | Accept |
| T22 | String arithmetic | Semantic error |
| T23 | Valid `money / money` and `money % money` | Accept |
| T24 | Valid transfer between two accounts | Accept |
| T25 | Transfer to same account | Semantic error |
| T26 | Deposit, withdraw, or transfer with a literal amount ≤ 0 | Semantic error |
| T27 | Valid `print` expression | Accept |
| T28 | `print(account)` | Semantic error |
| T29 | `int` or `money` literal out of range | Semantic error |
| T30 | Literal zero as divisor | Semantic error |

These are compile-time tests for this version; no runtime tests apply.

## 12. Limitations and Future Enhancements

**Limitations:**

- Front end only: no interpreter or runtime execution.
- No account balances, account state changes, transaction history, transaction numbers, fees, or `check_balance`/`statement`.
- No login/logout, users, passwords, status, or preloaded account data.
- No user-defined functions, arrays, `double`, `enum`, `error`, `null`, custom user fields, `for`, `break`, `continue`, or `return`.
- No persistent storage and no native code generation.
- No error recovery after the first lexical, syntax, or semantic error.
- No runtime evaluation or runtime validation of expressions, balances, or transactions.
- `int` literal checking is limited to the 32-bit target; `money` literal checking is limited to the 64-bit cent target.
- Single-file programs only.

**Future enhancements:**

1. **Runtime interpreter:** execute accepted programs, maintain account balances in integer cents, and implement money arithmetic and transaction execution.
2. **User and session model:** preloaded users and accounts, `login()`/`logout()`, passwords, status, and lockout rules.
3. **Transaction features:** fees, transaction records, transaction numbers, `check_balance()`, and `statement()`.
4. **C code generation:** translate validated BTL programs to C and compile with GCC.
5. **Persistent account storage:** retain balances and transaction logs across runs.
6. **Additional types and operations:** further string operations, `rate`, and decimal-safe interest calculations.
7. **Functions and parameters:** reuse transaction logic without duplicating code.
8. **Improved error recovery:** report multiple independent errors per compilation.
9. **Arrays and account collections:** process many accounts in a single program.
10. **Data-flow analysis:** improve definite-assignment checks across branches and loops.
