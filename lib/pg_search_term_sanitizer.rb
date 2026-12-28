module PgSearchTermSanitizer
  # pg_search strips its disallowed characters before unaccent(), which turns
  # each of these back into one of them and breaks the tsquery.
  UNACCENT_LOOKALIKES = /[ʹʽˈ‛′＇ŉ¿⁇⁈ː︓︖﹕﹖∖﹨：？＼⩴]/
  UNSAFE_CHARACTERS = Regexp.union(
    PgSearch::Features::TSearch::DISALLOWED_TSQUERY_CHARACTERS,
    UNACCENT_LOOKALIKES
  )

  def self.call(term)
    term.to_s.gsub(UNSAFE_CHARACTERS, " ")
  end
end
