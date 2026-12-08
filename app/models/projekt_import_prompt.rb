class ProjektImportPrompt < ApplicationRecord
  NAME_MAX_LENGTH = 120
  BODY_MAX_LENGTH = 10_000

  belongs_to :user, optional: true

  normalizes :name, with: ->(name) { name.strip }
  # Browsers submit line breaks as CRLF but count them as one character
  # against maxlength; stored as LF, the limit means the same on both ends.
  normalizes :body, with: ->(body) { body.gsub("\r\n", "\n") }

  validates(
    :name,
    presence: true,
    length: { maximum: NAME_MAX_LENGTH },
    uniqueness: { case_sensitive: false }
  )
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }

  scope :ordered, -> { order(Arel.sql("lower(name)")) }
end
