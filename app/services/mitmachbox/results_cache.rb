# Short-lived cache for the figures of a survey's results tab (summary,
# timeline, question figures, duplicates), so several editors and the minute
# refresh do not each hit the platform.
#
# NEVER use this for free texts (open answers): they are citizen input that
# may contain personal data and must not reach Rails.cache.
#
# The TTL is 50 seconds, not 60: the tab refreshes every 60 seconds, and a
# 60-second cache could show figures up to two minutes old.
#
# Every survey has a generation value, kept in the cache itself and part of
# every key. expire writes a new one, so all figures of the survey are
# orphaned at once (the cache cannot delete by prefix). The generation has no
# expiry of its own: it must outlive the entries it guards, and if the store
# evicts it, the next fetch just starts a new generation, which is a miss.
module Mitmachbox::ResultsCache
  TTL = 50.seconds

  # Caches the block's value for this survey, kind and query. A block that
  # raises caches nothing.
  def self.fetch(survey_id, kind, query = {}, &block)
    Rails.cache.fetch(entry_key(survey_id, kind, query), expires_in: TTL, &block)
  end

  # Drops every cached figure of the survey. Call after each write from the
  # results tab (hide, delete, remove duplicates).
  def self.expire(survey_id)
    Rails.cache.write(generation_key(survey_id), new_generation)
  end

  def self.entry_key(survey_id, kind, query)
    ["mitmachbox", "results", survey_id.to_s, generation(survey_id), kind.to_s, digest(query)].join(":")
  end
  private_class_method :entry_key

  def self.generation(survey_id)
    Rails.cache.fetch(generation_key(survey_id)) { new_generation }
  end
  private_class_method :generation

  def self.generation_key(survey_id)
    "mitmachbox:results:#{survey_id}:generation"
  end
  private_class_method :generation_key

  def self.new_generation
    SecureRandom.hex(8)
  end
  private_class_method :new_generation

  # Same pairs in any order give the same digest; "" and a missing key differ.
  def self.digest(query)
    pairs = query.to_h.map { |key, value| [key.to_s, value] }.sort_by(&:first)

    Digest::SHA256.hexdigest(pairs.to_json)
  end
  private_class_method :digest
end
