# Builds the ballot of the demo's voting phase from the "poll" list of
# db/demo_instance/content.yml, which shows every question type and every switch of a
# question and of an answer option, and lets the demo citizens answer it. A "matrix" item
# lists its rows and the answers they share and becomes one matrix question.
#
# Idempotent like DemoInstance::Seeder: questions and options are found by their title and
# updated, a citizen who has answered a question is not asked again. The citizens walk the
# ballot the way the page does: an option that names the next question skips what lies
# between, an option that ends the ballot ends it, and a question asked once per chosen
# option is answered once per chosen option.
class DemoInstance::PollSeeder
  VOTE_TYPES = %w[unique multiple multiple_with_weight rating_scale map_points matrix].freeze

  attr_reader :poll, :items, :staff, :citizens, :image, :map_centre

  def self.call(...)
    new(...).call
  end

  # image: called with an option and a file name of db/demo_instance/images.
  def initialize(poll:, items:, staff:, citizens:, image:, map_centre:)
    @poll = poll
    @items = items
    @staff = staff
    @citizens = citizens
    @image = image
    @map_centre = map_centre
  end

  def call
    @questions = {}
    steps = items.each_with_index.map do |item, index|
      [seed_question(item, index + 1), item]
    end
    link_options(steps)
    clone_per_context(steps)
    answer(steps)
    steps.map(&:first)
  end

  private

    # ---- questions ------------------------------------------------------------------

    def seed_question(item, order, parent: nil)
      question = find_question(item["title"], parent) ||
                 Poll::Question.new(poll: poll, author: staff, parent_question: parent)
      question.assign_attributes(question_attributes(item, order))
      question.votation_type ||= VotationType.new
      question.votation_type.assign_attributes(votation_attributes(item))
      question.save!
      question.votation_type.save!
      @questions[item["key"]] = question if item["key"]

      return build_matrix(question, item) if item["matrix"].present?

      seed_options(question, item)
      Array(item["questions"]).each_with_index do |nested, index|
        seed_question(nested, index + 1, parent: question)
      end
      question
    end

    def build_matrix(question, item)
      matrix = item["matrix"]
      builder = Polls::MatrixBuilder.new(question, rows: matrix["rows"].map { |row| row["title"] },
                                                   answers: matrix["answers"],
                                                   vote_type: matrix["type"].presence || "unique",
                                                   max_votes: matrix["max_votes"],
                                                   mandatory: item["mandatory"] == true)
      raise DemoInstance::Error, "Matrix #{item["title"]}: #{builder.errors.join(", ")}" unless builder.call

      question
    end

    # The copies made for a question asked once per chosen option carry its title too.
    def find_question(title, parent)
      scope = if parent
                parent.nested_questions
              else
                poll.questions.root_questions.where(contexted_clone_of_poll_question_id: nil)
              end

      scope.unscope(:order).joins(:translations)
           .find_by(poll_question_translations: { title: title, locale: I18n.locale })
    end

    def question_attributes(item, order)
      {
        title: item["title"], intro: item["intro"], description: item["description"],
        given_order: order, bundle_question: item["questions"].present?,
        answer_mandatory: item["mandatory"] == true, show_images: item["images"] == true,
        answers_in_columns: item["columns"] == true, randomize_answers: item["shuffle_answers"] == true,
        randomize_position: item["shuffle_position"] == true,
        contextualize_by_poll_question_id: item["context_of"] && @questions.fetch(item["context_of"]).id
      }
    end

    def votation_attributes(item)
      {
        vote_type: vote_type(item),
        max_votes: item["matrix"] ? matrix_max_votes(item["matrix"]) : item["max_votes"],
        max_votes_per_answer: item["max_per_answer"], show_hint_callout: item["hint"] == true,
        min_rating_scale_label: item["min_label"], max_rating_scale_label: item["max_label"]
      }
    end

    def matrix_max_votes(matrix)
      matrix["type"] == "multiple" ? matrix["max_votes"].to_i : 1
    end

    def vote_type(item)
      return "matrix" if item["matrix"].present?

      type = item["type"].presence || "unique"
      raise DemoInstance::Error, "Unknown question type #{type}" unless VOTE_TYPES.include?(type)

      type
    end

    # ---- options --------------------------------------------------------------------

    # A rating scale offers the numbers 1 to n; every other option is a title, alone or with
    # what belongs to it.
    def options(item)
      return (1..item["scale"]).map { |number| { "title" => number.to_s } } if item["scale"]

      Array(item["options"]).map { |option| option.is_a?(Hash) ? option : { "title" => option } }
    end

    def seed_options(question, item)
      options(item).each_with_index do |option, index|
        answer = find_option(question, option["title"]) || question.question_answers.new
        answer.update!(
          title: option["title"], description: option["description"].to_s, given_order: index + 1,
          open_answer: option["open"] == true, terminates_poll: option["ends"] == true,
          more_info_link: option["link"], more_info_iframe: iframe_url(option["iframe"])
        )
        dress_option(answer, option)
      end
      question.question_answers.reset
    end

    def find_option(question, title)
      Poll::Question::Answer.unscoped.where(question_id: question.id).joins(:translations)
                            .find_by(poll_question_answer_translations: { title: title, locale: I18n.locale })
    end

    # Picture, document and video of an option, each attached once.
    def dress_option(answer, option)
      image.call(answer, option["image"]) if option["image"] && answer.images.none?
      attach_document(answer, option["document"])

      video = option["video"]
      return if video.blank? || answer.videos.exists?(url: video["url"])

      answer.videos.create!(title: video["title"], url: video["url"])
    end

    def attach_document(answer, data)
      return if data.blank? || answer.documents.any?

      path = DemoInstance::CONTENT_DIR.join("documents", data["file"])
      return unless path.exist?

      file = Tempfile.new(["demo_document", ".pdf"], binmode: true)
      file.write(path.binread)
      file.rewind
      upload = ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: data["file"],
                                                      type: "application/pdf")
      answer.documents.create!(title: data["title"], user: staff, attachment: upload)
    ensure
      file&.close!
    end

    # The address of an embedded map, cut around the centre of the demo's map.
    def iframe_url(url)
      return if url.blank?

      lat, lng = map_centre
      format(url, west: (lng - 0.006).round(4), south: (lat - 0.004).round(4),
                  east: (lng + 0.006).round(4), north: (lat + 0.004).round(4))
    end

    # An option can name the question that follows it, which exists only once all are built.
    def link_options(steps)
      steps.each do |question, item|
        options(item).each do |option|
          next if option["next"].blank?

          target = @questions.fetch(option["next"])
          answer = find_option(question, option["title"])
          answer.update!(next_question_id: target.id) unless answer.next_question_id == target.id
        end
      end
    end

    # A question asked once per chosen option of another is a template: the page asks its
    # copies, one per option. They are made again only when the options they belong to
    # changed, because making them again removes the answers given to them.
    def clone_per_context(steps)
      steps.each do |question, item|
        next if item["context_of"].blank?

        wanted = @questions.fetch(item["context_of"]).question_answers.map(&:id).sort
        next if question.contexted_clones.reload.map(&:context_id).sort == wanted

        question.regenerate_contexted_clones
      end
    end

    # ---- answers of the demo citizens -----------------------------------------------

    def answer(steps)
      walks = citizens.index_with { { skip_to: nil, done: false } }

      steps.each do |question, item|
        citizens.each_with_index do |voter, index|
          walk = walks[voter]
          next if walk[:done] || skipped?(walk, question)

          answer_step(question, item, voter, index)
          chosen = chosen_options(question, voter)
          walk[:done] = chosen.any?(&:terminates_poll?)
          walk[:skip_to] = chosen.filter_map(&:next_question_id).first
        end
      end
    end

    def skipped?(walk, question)
      return false if walk[:skip_to].blank?
      return true unless walk[:skip_to] == question.id

      walk[:skip_to] = nil
      false
    end

    def chosen_options(question, voter)
      ids = Poll::Answer.where(question_id: question.id, author_id: voter.id).pluck(:question_answer_id)
      question.question_answers.select { |option| ids.include?(option.id) }
    end

    # One question, the sub-questions of a bundle, or the copies of a template that belong
    # to the options this citizen chose.
    def answer_step(question, item, voter, index)
      if item["matrix"].present?
        answer_matrix(question, item, voter, index)
      elsif item["context_of"].present?
        chosen = chosen_options(@questions.fetch(item["context_of"]), voter).map(&:id)
        question.contexted_clones.reload.select { |clone| chosen.include?(clone.context_id) }
                .sort_by(&:context_id)
                .each_with_index { |clone, turn| answer_question(clone, item, voter, index + turn) }
      elsif item["questions"].present?
        question.nested_questions.reload.zip(item["questions"]).each do |nested, nested_item|
          answer_question(nested, nested_item, voter, index)
        end
      else
        answer_question(question, item, voter, index)
      end
    end

    def answer_question(question, item, voter, index)
      return if Poll::Answer.exists?(question_id: question.id, author_id: voter.id)

      case question.votation_type.vote_type
      when "map_points" then place_points(question, item, voter, index)
      when "multiple" then choose_several(question, item, voter, index)
      when "multiple_with_weight" then give_points(question, item, voter, index)
      else choose_one(question, item, voter, index)
      end
      write_text(question, item, voter, index)
    end

    def answer_matrix(question, item, voter, index)
      return if Poll::Answer.exists?(question_id: question.id, author_id: voter.id)

      options = question.question_answers.sort_by(&:given_order)
      question.rows.zip(item["matrix"]["rows"]).each do |row, row_item|
        picks = weighted(row_item)
        next if picks.empty?

        record(question, voter, options[picks[(index * 7) % picks.size]], row: row)
      end
    end

    def closed_options(question)
      question.question_answers.reject(&:open_answer).sort_by(&:given_order)
    end

    # Option indexes, each as often as its weight: picking from this list by position
    # spreads the citizens over the options in about the proportion of the weights.
    def weighted(item)
      Array(item["votes"]).each_with_index.flat_map { |weight, index| Array.new(weight, index) }
    end

    def choose_one(question, item, voter, index)
      picks = weighted(item)
      return if picks.empty?

      record(question, voter, closed_options(question)[picks[(index * 7) % picks.size]])
    end

    # Every option is chosen by as many citizens as its weight says, up to the maximum of
    # the question for each of them.
    def choose_several(question, item, voter, index)
      votes = Array(item["votes"])
      options = closed_options(question)
      picks = options.each_index.select do |position|
        (index * 5 + position * 3) % citizens.size < votes[position].to_i
      end
      picks = [votes.index(votes.max)] if picks.empty? && votes.any?

      picks.first(question.max_votes).each { |position| record(question, voter, options[position]) }
    end

    def give_points(question, item, voter, index)
      picks = weighted(item)
      return if picks.empty?

      options = closed_options(question)
      limit = question.votation_type.max_votes_per_answer || question.max_votes
      given = Hash.new(0)

      question.max_votes.times do |point|
        position = picks[(index * 7 + point * 5) % picks.size]
        position = (position + 1) % options.size while given[position] >= limit
        given[position] += 1
      end
      given.each { |position, weight| record(question, voter, options[position], weight: weight) }
    end

    # Pins around the map centre, moved a little for each citizen so that none hides another.
    def place_points(question, item, voter, index)
      offsets = Array(item["points"])
      return if offsets.empty?

      lat, lng = map_centre
      answer = Poll::Answer.create!(question_id: question.id, author: voter)
      (1 + index % question.max_map_points).times do |turn|
        offset = offsets[(index * 3 + turn) % offsets.size]
        answer.map_points.create!(latitude: lat + offset[0] + index * 0.00004,
                                  longitude: lng + offset[1] - index * 0.00006)
      end
      record_voter(voter)
    end

    # The free-text option: every third citizen writes into it where there are options to
    # choose from as well, every citizen where it is the only one. Each takes the next text,
    # as long as the question still takes an answer from them.
    def write_text(question, item, voter, index)
      open = question.question_answers.find(&:open_answer)
      texts = options(item).find { |option| option["open"] }&.fetch("texts", [])
      return if open.blank? || texts.blank?
      return if closed_options(question).any? && index % 3 != 1

      given = Poll::Answer.where(question_id: question.id, author_id: voter.id)
      return if question.allows_multiple_answers? ? given.count >= question.max_votes : given.exists?

      written = Poll::Answer.where(question_id: question.id, question_answer_id: open.id).count
      record(question, voter, open, text: texts[written % texts.size])
    end

    def record(question, voter, option, weight: 1, text: nil, row: nil)
      Poll::Answer.create!(question_id: question.id, author: voter, question_answer: option, row: row,
                           answer: option.title, answer_weight: weight, open_answer_text: text)
      record_voter(voter)
    end

    def record_voter(voter)
      Poll::Voter.find_or_create_by!(user: voter, poll: poll, origin: "web")
    end
end
