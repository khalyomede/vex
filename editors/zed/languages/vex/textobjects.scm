(function_declaration
  body: (_
    "{"
    (_)* @function.inside
    "}")) @function.around

(signature) @function.around

(type_declaration
  body: (_
    "{"
    (_)* @class.inside
    "}")) @class.around

(enumerable_declaration
  body: (_
    "{"
    (_)* @class.inside
    "}")) @class.around

(union_declaration
  body: (_
    "{"
    (_)* @class.inside
    "}")) @class.around

(contract_declaration
  body: (_
    "{"
    (_)* @class.inside
    "}")) @class.around

(comment)+ @comment.around
