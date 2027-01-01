; The same colors as the VS Code extension: editors/vscode/syntaxes/vex.tmLanguage.json.
; When two patterns match, the last one wins.

; Names

(identifier) @variable

(type_identifier) @type

((type_identifier) @type.builtin
  (#any-of? @type.builtin
    "Boolean" "Integer" "Float" "String" "List" "Maybe" "Result" "Nothing" "Error" "Output" "Assert"
    "Test"))

(platform_declaration
  name: (identifier) @namespace)

(module_path
  (identifier) @namespace)

(field
  name: (identifier) @property)

(parameter
  name: (identifier) @variable.parameter)

(argument
  name: (identifier) @variable.parameter)

(member_expression
  name: (identifier) @property)

; Result.Ok, InvoiceStatus.Paid

(variant
  name: (type_identifier) @type @variant)

(pattern
  variant: (type_identifier) @type @variant)

(variant_declaration
  name: (type_identifier) @type @variant)

; Functions

(function_declaration
  name: (identifier) @function)

(signature
  name: (identifier) @function)

(call_expression
  function: (identifier) @function)

(call_expression
  function: (member_expression
    name: (identifier) @function))

; Values

[
  (integer)
  (float)
] @number

(string) @string

(interpolation
  "${" @punctuation.special
  "}" @punctuation.special) @embedded

; Words

[
  "platform"
  "module"
  "from"
  "import"
  "as"
  "return"
  "variable"
  "function"
  "async"
  "await"
  "spawn"
  "again"
  "try"
  "match"
  "yield"
  "union"
  "enumerable"
  "type"
  "implements"
  "contract"
] @keyword

(annotation
  [
    "json"
    "sql"
    "form"
  ] @keyword)

(doc
  "doc" @keyword)

; Signs

[
  "->"
  "="
] @operator

[
  ":"
  ","
  "."
] @punctuation.delimiter

[
  "("
  ")"
  "["
  "]"
  "{"
  "}"
  "<"
  ">"
] @punctuation.bracket

; Comments, and the @todo that vexc --todos lists

(comment) @comment

(todo) @keyword
