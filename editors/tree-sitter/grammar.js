/// <reference types="tree-sitter-cli/dsl" />
// The shape of Vex, for the editors that color code with Tree-sitter: Zed, Neovim and Helix.
// It follows the parser of src/vexc.ml, but accepts more than it: saying what is wrong is the work
// of vexc --lsp. After a change, "docker compose run --rm zed" writes src/parser.c again.

// The names that no declaration can have: "keywords" in src/vexc.ml.
const KEYWORDS = [
  "platform", "module", "from", "import", "return", "variable", "function", "async", "await", "spawn",
  "again", "try", "match", "yield", "union", "enumerable", "type", "implements", "contract",
];

// The words that say more about a field. They are names everywhere else, even for the next field.
const ANNOTATIONS = ["json", "sql", "form"];

const separated = (rule) => seq(rule, repeat(seq(",", rule)));
const list = (open, rule, close) => seq(open, optional(seq(separated(rule), optional(","))), close);

module.exports = grammar({
  name: "vex",

  extras: ($) => [/\s/, $.comment],

  word: ($) => $.identifier,

  // What a name can be: a function can have the name of a keyword, as in tags.union(value = others).
  reserved: {
    global: () => KEYWORDS,
    members: () => [],
  },

  conflicts: ($) => [
    // After a field, json, sql, form and doc say more about it, or are the name of the next one.
    [$.field],
    // The same for doc, after a function of a contract.
    [$.signature],
  ],

  supertypes: ($) => [$._expression, $._statement, $._type],

  rules: {
    source_file: ($) =>
      repeat(
        choice(
          $.platform_declaration,
          $.module_declaration,
          $.import,
          $.type_declaration,
          $.enumerable_declaration,
          $.union_declaration,
          $.contract_declaration,
          $.function_declaration,
          $._statement,
        ),
      ),

    // ---------- The first lines of a file ----------

    platform_declaration: ($) => seq("platform", field("name", $.identifier)),

    module_declaration: ($) => seq("module", field("name", $.module_path)),

    import: ($) =>
      seq(
        "from",
        field("module", $.module_path),
        "import",
        field("name", $.type_identifier),
        optional(seq("as", field("alias", $.type_identifier))),
      ),

    module_path: ($) => prec.right(seq($.identifier, repeat(seq(".", $.identifier)))),

    // ---------- Declarations ----------

    type_declaration: ($) =>
      seq(
        "type",
        field("name", $.type_identifier),
        optional(field("type_parameters", $.type_parameters)),
        optional($.implements),
        optional($.doc),
        field("body", $.field_list),
      ),

    field_list: ($) => seq("{", repeat($.field), "}"),

    // pages: Integer = 1 sql "page_count" doc "How many pages it has."
    field: ($) =>
      seq(
        field("name", choice($.identifier, alias(choice(...ANNOTATIONS, "doc"), $.identifier))),
        ":",
        field("type", $._type),
        optional(seq("=", field("default", $._expression))),
        repeat($.annotation),
        optional($.doc),
      ),

    annotation: ($) => seq(choice(...ANNOTATIONS), $.string),

    doc: ($) => seq("doc", $.string),

    enumerable_declaration: ($) =>
      seq(
        "enumerable",
        field("name", $.type_identifier),
        optional($.implements),
        optional($.doc),
        field("body", $.variant_list),
      ),

    variant_list: ($) => seq("{", repeat($.variant_declaration), "}"),

    variant_declaration: ($) => seq(field("name", $.type_identifier), optional($.doc)),

    union_declaration: ($) =>
      seq(
        "union",
        field("name", $.type_identifier),
        optional(field("type_parameters", $.type_parameters)),
        optional($.implements),
        optional($.doc),
        field("body", $.member_list),
      ),

    member_list: ($) => seq("{", repeat($.union_member), "}"),

    union_member: ($) => seq(field("type", $._type), optional($.doc)),

    contract_declaration: ($) =>
      seq("contract", field("name", $.type_identifier), optional($.doc), field("body", $.signature_list)),

    signature_list: ($) => seq("{", repeat($.signature), "}"),

    // async log(message: String): Result<Nothing, OutputError>
    signature: ($) =>
      seq(
        optional("async"),
        field("name", choice($.identifier, alias("doc", $.identifier))),
        field("parameters", $.parameters),
        ":",
        field("return_type", $._type),
        optional($.doc),
      ),

    implements: ($) => seq("implements", separated($.type_identifier)),

    // function (book: Book) title(): String, function Book.new(...): Book, or function Page<T>.empty(): Page<T>
    function_declaration: ($) =>
      seq(
        optional("async"),
        "function",
        optional(
          choice(
            field("receiver", $.parameters),
            seq(
              field("owner", $.type_identifier),
              optional(field("owner_parameters", $.type_parameters)),
              ".",
            ),
          ),
        ),
        field("name", $.identifier),
        optional(field("type_parameters", $.type_parameters)),
        field("parameters", $.parameters),
        ":",
        field("return_type", $._type),
        optional($.doc),
        field("body", $.block),
      ),

    type_parameters: ($) => seq("<", separated($.type_identifier), ">"),

    parameters: ($) => list("(", $.parameter, ")"),

    parameter: ($) =>
      seq(
        field("name", $.identifier),
        ":",
        field("type", $._type),
        optional(seq("=", field("default", $._expression))),
        optional($.doc),
      ),

    // ---------- Types ----------

    _type: ($) => choice($.type_identifier, $.generic_type, $.function_type),

    generic_type: ($) => seq(field("name", $.type_identifier), field("type_arguments", $.type_arguments)),

    type_arguments: ($) => seq("<", separated($._type), ">"),

    function_type: ($) =>
      seq(
        optional("async"),
        "function",
        field("parameters", $.parameters),
        ":",
        field("return_type", $._type),
      ),

    // ---------- Statements ----------

    block: ($) => seq("{", repeat($._statement), "}"),

    _statement: ($) =>
      choice($.variable_declaration, $.return_statement, $.yield_statement, $.expression_statement),

    variable_declaration: ($) =>
      seq(
        "variable",
        field("name", $.identifier),
        ":",
        field("type", $._type),
        "=",
        field("value", $._expression),
      ),

    return_statement: ($) => seq("return", optional("again"), $._expression),

    yield_statement: ($) => seq("yield", $._expression),

    expression_statement: ($) => $._expression,

    // ---------- Values ----------

    _expression: ($) =>
      choice(
        $.await_expression,
        $.spawn_expression,
        $.try_expression,
        $.match_expression,
        $.anonymous_function,
        $.type_identifier,
        $._value,
      ),

    await_expression: ($) => seq("await", $._expression),

    spawn_expression: ($) => seq("spawn", $._expression),

    try_expression: ($) => seq("try", $._expression),

    // What fields and functions can follow: a function with no name and a match cannot be followed by any.
    _value: ($) =>
      choice(
        $.identifier,
        $.integer,
        $.float,
        $.string,
        $.list,
        $.map,
        $.construction,
        $.variant,
        $.member_expression,
        $.call_expression,
      ),

    list: ($) => list("[", $._expression, "]"),

    map: ($) => choice(seq("[", ":", "]"), seq("[", separated($.map_entry), optional(","), "]")),

    map_entry: ($) => seq(field("key", $._expression), ":", field("value", $._expression)),

    // Longitude { degrees = 2.35 }. In match value { ... }, the value never starts with an uppercase letter.
    construction: ($) =>
      prec(1, seq(field("type", $.type_identifier), field("fields", alias($._named_values, $.arguments)))),

    _named_values: ($) => list("{", $.argument, "}"),

    // Result.Ok, or Result.Ok(value = total)
    variant: ($) =>
      prec.right(
        seq(
          field("type", $.type_identifier),
          ".",
          field("name", $.type_identifier),
          optional(field("arguments", $.arguments)),
        ),
      ),

    member_expression: ($) =>
      seq(
        field("object", choice($._value, $.type_identifier, $.generic_type)),
        ".",
        field("name", reserved("members", $.identifier)),
      ),

    // total(...), Longitude(...), List<Book>(), age.plus(...), Page<Book>.empty() or text.parse_json<Book>()
    call_expression: ($) =>
      seq(
        choice(
          field("function", choice($.identifier, $.type_identifier, $.generic_type)),
          seq(field("function", $.member_expression), optional(field("type_arguments", $.type_arguments))),
        ),
        field("arguments", $.arguments),
      ),

    arguments: ($) => list("(", $.argument, ")"),

    argument: ($) => seq(field("name", $.identifier), "=", field("value", $._expression)),

    // function (count: Integer): Integer { ... }
    anonymous_function: ($) =>
      seq(
        optional("async"),
        "function",
        field("parameters", $.parameters),
        ":",
        field("return_type", $._type),
        field("body", $.block),
      ),

    match_expression: ($) => seq("match", field("value", $._expression), field("body", $.arm_list)),

    arm_list: ($) => seq("{", repeat($.arm), "}"),

    // Patterns on lines of their own share the arm that follows them.
    arm: ($) => seq(repeat1($.pattern), "->", field("value", choice($.block, $._expression))),

    // Result.Ok(total: Integer), InvoiceStatus.Paid, or the name of a type: OverflowError
    pattern: ($) =>
      seq(
        field("type", $.type_identifier),
        optional(seq(".", field("variant", $.type_identifier))),
        optional($.binding),
      ),

    binding: ($) => seq("(", field("name", $.identifier), optional(seq(":", field("type", $._type))), ")"),

    // ---------- Texts ----------

    // What a text holds has a higher precedence than a comment: a // inside it is part of the text.

    string: ($) => choice($._line_string, $._multiline_string),

    _line_string: ($) =>
      seq(
        '"',
        repeat(choice($.interpolation, alias($._line_text, $.string_content))),
        token.immediate('"'),
      ),

    // A text has no escape: a \ is a \, and a $ that no { follows is a $.
    _line_text: () => token.immediate(prec(2, /[^"$\n]+|\$/)),

    // It ends at the first line that starts with """, after spaces. A """ inside a line is part of the text.
    _multiline_string: ($) =>
      seq(
        '"""',
        repeat(choice($.interpolation, alias($._lines_text, $.string_content))),
        alias(token.immediate(prec(4, /\n *"""/)), '"""'),
      ),

    // A line goes with the line break before it: alone, the line break and a // after it would be a comment.
    _lines_text: () => token.immediate(prec(2, /[^$\n]+|\$|\n *([^ "$\n][^$\n]*)?/)),

    // ${name} or ${error.value}
    interpolation: ($) =>
      seq(
        alias(token.immediate(prec(3, "${")), "${"),
        field("value", choice($.identifier, alias($._interpolated_member, $.member_expression))),
        "}",
      ),

    _interpolated_member: ($) =>
      seq(
        field("object", choice($.identifier, alias($._interpolated_member, $.member_expression))),
        ".",
        field("name", reserved("members", $.identifier)),
      ),

    // ---------- Words ----------

    integer: () => /-?\d+(_\d+)*/,

    float: () => /-?\d+(_\d+)*\.\d+(_\d+)*/,

    identifier: () => /[a-z_][A-Za-z0-9_]*/,

    // Types, variants and type parameters.
    type_identifier: () => /[A-Z][A-Za-z0-9_]*/,

    // What vexc --todos lists is a todo: "// @todo Handle refunds".
    comment: ($) =>
      choice(
        token(prec(-1, /\/\/[^\n]*/)),
        seq(alias(token(prec(1, /\/\/[ \t]*@todo /)), $.todo), token.immediate(/[^\n]+/)),
      ),
  },
});
