(type_declaration
  "type" @context
  name: (_) @name) @item

(field
  name: (_) @name) @item

(enumerable_declaration
  "enumerable" @context
  name: (_) @name) @item

(variant_declaration
  name: (_) @name) @item

(union_declaration
  "union" @context
  name: (_) @name) @item

(contract_declaration
  "contract" @context
  name: (_) @name) @item

(signature
  "async"? @context
  name: (_) @name) @item

; function (book: Book) title
(function_declaration
  "async"? @context
  "function" @context
  receiver: (_) @context
  name: (_) @name) @item

; function Longitude.new
(function_declaration
  "async"? @context
  "function" @context
  owner: (_) @context
  owner_parameters: (_)? @context
  "." @context
  name: (_) @name) @item
