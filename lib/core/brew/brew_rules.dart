/// A recipe may only be used by brews of its own method (used by the brews
/// repository and the import checks). Throws [ArgumentError] otherwise.
void checkRecipeMethod({
  required String recipeId,
  required String recipeMethodId,
  required String brewMethodId,
}) {
  if (recipeMethodId != brewMethodId) {
    throw ArgumentError.value(
      recipeId,
      'recipeId',
      'belongs to another method',
    );
  }
}
