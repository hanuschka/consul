# Random order ("Zufällige Reihenfolge", platform spec 2026-11-04, 2.4),
# dealt exactly as the platform's own public page deals it. This is a port of
# web/src/lib/visitOrder.ts in the mitmachbox repository (inVisitOrder,
# dealPositions and its mulberry32 generator); spec/services/mitmachbox/
# visit_order_spec.rb pins it to output of that very code.
#
# Questions marked random_position trade places among their own positions;
# then, in the original question order, the options of each question marked
# random_options trade places among theirs, the open-answer option keeping its
# place. Both rewrite "position", which the form and Mitmachbox::SurveyPath
# sort by, so the rendered order and the server-side path agree. Jumps,
# conditions and the answers sent refer to ids and are unaffected.
#
# One seed per survey version and session (the platform keeps one per visit
# in sessionStorage): a reload keeps the order, the submit walks the same one.
# The box deals its own order per run (firmware lib/shuffle_order).
class Mitmachbox::VisitOrder
  SESSION_KEY = :mitmachbox_order_seeds
  KEPT_SEEDS = 5
  MASK = 0xffffffff

  def self.apply(survey, session)
    return survey if survey.blank? || !random?(survey["questions"])

    survey.merge("questions" => call(survey["questions"], seed_for(session, survey["version_id"])))
  end

  def self.call(questions, seed)
    questions ||= []
    return questions unless random?(questions)

    next_number = generator(seed)
    dealt = deal(questions, next_number) { |question| question["random_position"] == true }
    dealt = dealt.map do |question|
      next question unless question["random_options"]

      options = deal(question["options"] || [], next_number) { |option| !option["open_answer"] }
      question.merge("options" => sorted(options))
    end

    sorted(dealt)
  end

  def self.random?(questions)
    Array(questions).any? { |question| question["random_position"] == true || question["random_options"] }
  end

  def self.seed_for(session, survey_version_id)
    seeds = (session[SESSION_KEY] || {}).to_h
    key = survey_version_id.to_s
    return seeds[key] if seeds.key?(key)

    seed = new_seed
    session[SESSION_KEY] = seeds.to_a.last(KEPT_SEEDS - 1).to_h.merge(key => seed)
    seed
  end

  def self.new_seed
    SecureRandom.random_number(2**32)
  end

  # mulberry32 as in visitOrder.ts `seeded`: numbers in [0, 1). The JS works
  # on 32-bit integers (Math.imul, >>>); keeping every intermediate as an
  # unsigned 32-bit value gives the same bits.
  def self.generator(seed)
    state = seed.to_i & MASK

    lambda do
      state = (state + 0x6d2b79f5) & MASK
      x = state
      x = imul(x ^ (x >> 15), x | 1)
      x ^= (x + imul(x ^ (x >> 7), x | 61)) & MASK
      ((x ^ (x >> 14)) & MASK) / 4294967296.0
    end
  end

  def self.imul(left, right)
    (left * right) & MASK
  end

  # dealPositions: Fisher-Yates over the positions of the marked items only.
  def self.deal(items, next_number, &marked)
    chosen = items.select(&marked)
    return items if chosen.size < 2

    places = chosen.map { |item| item["position"] }
    (places.size - 1).downto(1) do |i|
      j = (next_number.call * (i + 1)).floor
      places[i], places[j] = places[j], places[i]
    end

    place_of = {}.compare_by_identity
    chosen.each_with_index { |item, index| place_of[item] = places[index] }
    items.map { |item| place_of.key?(item) ? item.merge("position" => place_of[item]) : item }
  end

  def self.sorted(items)
    items.each_with_index.sort_by { |item, index| [item["position"].to_i, index] }.map(&:first)
  end

  private_class_method :imul, :deal, :sorted
end
