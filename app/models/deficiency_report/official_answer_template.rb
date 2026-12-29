class DeficiencyReport::OfficialAnswerTemplate < ApplicationRecord
  default_scope { order(:id) }

  # A to Z as a reader expects it: "ampel", "Äste", "Zaun". The id only settles equal titles.
  scope :alphabetical, -> { reorder(Arel.sql("LOWER(unaccent(title))"), :id) }
end
