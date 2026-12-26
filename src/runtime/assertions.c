/* Assert: what a test gives when a value is not the one expected.
   Needs: concat.c, number_texts.c, decimal_sums.c, decimal_division.c (the text of a Decimal),
   bytes.c. */
#include "join.c"


/* Assertions: Result.Ok, or an AssertionError whose payload is the message. */
static Result_Nothing_Error vex_assertion(int passed, const char *message) {
  if (passed) return (Result_Nothing_Error){ 1, 0, { 0, 0, 0 } };
  return (Result_Nothing_Error){ 0, 0, (VexError){ VEX_KIND_AssertionError, 0, (void *)message } };
}
static const char *vex_boolean_text(int b) { return b ? VEX_TEXT("Boolean.True") : VEX_TEXT("Boolean.False"); }
static const char *vex_quoted(const char *s) { return vex_concat(3, "\"", s, "\""); }
static Result_Nothing_Error vex_assert_true(int value) {
  return vex_assertion(value, VEX_TEXT("Expected Boolean.True, but got Boolean.False."));
}
static Result_Nothing_Error vex_assert_fail(const char *message) { return vex_assertion(0, message); }
static Result_Nothing_Error vex_assert_false(int value) {
  return vex_assertion(!value, VEX_TEXT("Expected Boolean.False, but got Boolean.True."));
}
#define VEX_ASSERT_EQUAL(function, CType, Same, Text) \
  static Result_Nothing_Error function(CType actual, CType expected) { \
    if (Same) return vex_assertion(1, 0); \
    const char *e = Text(expected), *a = Text(actual); \
    const char *message = vex_concat(5, "Expected ", e, ", but got ", a, "."); \
    vex_release_text(e); \
    vex_release_text(a); \
    return vex_assertion(0, message); \
  }
VEX_ASSERT_EQUAL(vex_assert_equal_Integer, int64_t, actual == expected, vex_integer_to_text)
VEX_ASSERT_EQUAL(vex_assert_equal_Float, double, actual == expected, vex_float_to_text)
VEX_ASSERT_EQUAL(vex_assert_equal_String, const char *, strcmp(actual, expected) == 0, vex_quoted)
VEX_ASSERT_EQUAL(vex_assert_equal_Boolean, int, (!actual) == (!expected), vex_boolean_text)
VEX_ASSERT_EQUAL(vex_assert_equal_Decimal, vex_Decimal, vex_decimal_compare(actual, expected) == 0, vex_Decimal_to_string)
static const char *vex_symbol_text(const char *r) { return vex_concat(3, "Symbol(value = \"", r, "\")"); }
VEX_ASSERT_EQUAL(vex_assert_equal_Symbol, const char *, strcmp(actual, expected) == 0, vex_symbol_text)
VEX_ASSERT_EQUAL(vex_assert_equal_Bytes, vex_Bytes, vex_Bytes_equals(actual, expected), vex_bytes_text)
