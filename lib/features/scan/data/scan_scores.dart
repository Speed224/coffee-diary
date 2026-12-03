/// Score constants of the label parser (ADR-0024); tests pin them.
abstract final class ScanScores {
  /// Base score of an exact catalog match.
  static const exact = 0.6;

  /// Base score of a match with one edit.
  static const oneEdit = 0.45;

  /// Base score of a match with two edits.
  static const twoEdits = 0.35;

  /// Bonus when the line context is the same field (or the alias holds a
  /// field keyword, "medium roast").
  static const context = 0.3;

  /// Penalty when the line context is another field.
  static const otherContext = -0.3;

  /// Penalty for kinds that need context ("medium") found without any.
  static const noContext = -0.2;

  /// Penalty when the alias belongs to two kinds and there is no context.
  static const ambiguous = -0.15;

  /// Penalty for an origin on a "roasted in …" line.
  static const negative = -0.4;

  /// Penalty for a line with low OCR confidence.
  static const lowOcr = -0.1;

  /// OCR confidence below which a line is doubtful: penalized, never a name.
  static const lowConfidence = 0.5;

  /// Bonus per extra line or page with the same value.
  static const repeat = 0.05;

  /// Cap of the repeat bonus.
  static const repeatMax = 0.1;

  /// Matches below this are dropped.
  static const keep = 0.3;

  /// Suggestions from this score up may be preselected.
  static const select = 0.6;

  /// A single-valued field with a rival this close preselects nothing.
  static const rivalGap = 0.1;

  /// Score of a "new value" suggestion.
  static const newValue = 0.5;

  /// Score of a "Region: x" / "Farm: x" line.
  static const keyValue = 0.7;

  /// Score of a roaster or coffee name already in the user's coffees
  /// (ADR-0046); less per edit, as a catalog value.
  static const known = 0.9;

  /// Score of a known coffee name that is only part of a longer line ("House
  /// of coffee") or follows another field's heading ("Region: Cali"):
  /// offered, never preselected (ADR-0046).
  static const knownPart = 0.5;

  /// Score of "Roasted by: x".
  static const roasterBy = 0.75;

  /// Score of a line with a roaster word ("… Coffee Roasters").
  static const roasterLine = 0.65;

  /// Score of a roaster guessed from a web address.
  static const roasterWeb = 0.45;

  /// Score of the largest line of the front, as roaster.
  static const roasterLargest = 0.5;

  /// Base of a name candidate.
  static const nameBase = 0.35;

  /// Part of a name candidate's score that grows with the text size.
  static const nameSize = 0.35;
}
