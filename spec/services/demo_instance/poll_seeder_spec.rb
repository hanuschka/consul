require "rails_helper"

describe DemoInstance::PollSeeder do
  let(:items) { DemoInstance.content["projekts"].find { |data| data["key"] == "voting" }["poll"] }
  let(:poll) { create(:poll) }
  let(:staff) { create(:administrator).user }
  let(:citizens) { create_list(:user, 12) }
  let(:image) do
    lambda do |option, _filename|
      Image.create!(imageable: option, user: staff, attachment: fixture_file_upload("clippy.jpg"))
    end
  end

  def seed(list = items)
    DemoInstance::PollSeeder.call(poll: poll, items: list, staff: staff, citizens: citizens, image: image,
                                  map_centre: [49.79, 9.93])
  end

  # The question built from the item that the block picks.
  def question_for(questions, &)
    questions.fetch(items.index(&))
  end

  def answers_to(question)
    Poll::Answer.where(question_id: question.id)
  end

  def authors_of(question, option_title = nil)
    scope = answers_to(question)
    scope = scope.where(answer: option_title) if option_title
    scope.distinct.pluck(:author_id)
  end

  def record_counts
    [Poll::Question, Poll::Question::Answer, VotationType, Poll::Answer, Poll::Answer::MapPoint, Poll::Voter,
     Image, Document, Poll::Question::Answer::Video].index_with { |model| model.unscoped.count }
  end

  it "shows every question type and every switch of a question" do
    questions = seed
    with_nested = questions + questions.flat_map(&:nested_questions)

    expect(questions.map(&:given_order)).to eq (1..items.size).to_a
    expect(with_nested.map { |question| question.votation_type.vote_type }.uniq)
      .to match_array VotationType.vote_types.keys

    %i[answer_mandatory show_images answers_in_columns randomize_answers randomize_position
       bundle_question].each do |switch|
      expect(questions.map(&switch)).to include(true), "no question with #{switch}"
    end
    expect(questions.map { |question| question.votation_type.show_hint_callout }).to include true
    expect(questions.map(&:intro).compact_blank).not_to be_empty
    expect(questions.map(&:description).compact_blank).not_to be_empty

    points = question_for(questions) { |item| item["type"] == "multiple_with_weight" }
    expect(points.votation_type).to have_attributes(max_votes: 10, max_votes_per_answer: 5)

    scale = question_for(questions) { |item| item["type"] == "rating_scale" }
    expect(scale.question_answers.map(&:title)).to eq %w[1 2 3 4 5]
    expect(scale.votation_type).to have_attributes(min_rating_scale_label: "unwichtig",
                                                   max_rating_scale_label: "sehr wichtig")

    bundle = question_for(questions) { |item| item["questions"].present? }
    expect(bundle.nested_questions.map(&:title)).to eq ["Zu Fuß", "Mit dem Fahrrad",
                                                        "Mit Kinderwagen oder Rollstuhl"]
    expect(bundle.nested_questions.map { |nested| nested.question_answers.size }).to all(eq 5)
    expect(bundle).not_to be_matrix_question
  end

  it "shows a matrix question, one table of rows that share their answers" do
    questions = seed
    matrix = question_for(questions) { |item| item["matrix"].present? }

    expect(matrix).to be_matrix_question
    expect(matrix.votation_type.max_votes).to eq 1
    expect(matrix.question_answers.sort_by(&:given_order).map(&:title))
      .to eq ["Sehr gut", "Gut", "Weniger gut", "Schlecht"]
    expect(matrix.rows.map(&:title)).to eq ["Breite für Fuß- und Radverkehr", "Geländer und Sicherheit",
                                            "Zugänge ohne Stufen", "Gestaltung und Material"]
    expect(matrix.nested_questions).to be_empty

    matrix.rows.each do |row|
      votes = Poll::Answer.where(question_id: matrix.id, row_id: row.id)
      expect(votes.group(:author_id).count).to eq citizens.to_h { |citizen| [citizen.id, 1] }
      expect(votes.distinct.pluck(:answer).size).to be > 1
    end
  end

  it "stops at a matrix with a kind of choice a matrix cannot have" do
    matrix = { "type" => "multiple_with_weight", "max_votes" => 3, "answers" => ["Ja", "Nein"],
               "rows" => [{ "title" => "Erste Zeile" }, { "title" => "Zweite Zeile" }] }
    broken = { "title" => "Matrix mit Punkten", "matrix" => matrix }

    expect { seed([broken]) }.to raise_error(DemoInstance::Error)
  end

  it "shows every switch of an answer option" do
    questions = seed
    options = questions.flat_map(&:question_answers)

    %i[open_answer terminates_poll].each do |switch|
      expect(options.map(&switch)).to include(true), "no option with #{switch}"
    end
    %i[description more_info_link more_info_iframe].each do |text|
      expect(options.map(&text).compact_blank).not_to be_empty, "no option with #{text}"
    end
    expect(options.filter_map(&:more_info_iframe).sole).to include("bbox=9.924%2C49.786%2C9.936%2C49.794")

    target = question_for(questions) { |item| item["key"] == "ausstattung" }
    expect(options.filter_map(&:next_question_id)).to eq [target.id]

    expect(options.sum { |option| option.images.count }).to eq 4
    expect(options.flat_map(&:documents).sole.title).to eq "Die vier Vorschläge im Überblick (PDF)"
    expect(options.flat_map(&:videos).sole.url).to start_with "https://www.youtube.com/watch"
  end

  it "asks a question once for every option of the question it depends on" do
    questions = seed
    source = question_for(questions) { |item| item["key"] == "nutzung" }
    template = question_for(questions) { |item| item["context_of"] == "nutzung" }

    expect(template.contextualize_by_poll_question_id).to eq source.id
    expect(template.contexted_clones.map(&:context_id)).to match_array source.question_answers.map(&:id)
    expect(answers_to(template)).to be_empty

    template.contexted_clones.each do |clone|
      expect(clone.question_answers.map(&:title)).to eq ["Täglich", "Mehrmals pro Woche", "Seltener"]
      expect(authors_of(clone)).to match_array authors_of(source, clone.context.title)
    end
  end

  it "lets the citizens walk the ballot the way the page leads them" do
    questions = seed

    lighting = question_for(questions) { |item| item["key"] == "beleuchtung" }
    skipped = questions[questions.index(lighting) + 1]
    against = authors_of(lighting, "Nein")
    expect(against).not_to be_empty
    expect(authors_of(skipped)).to match_array citizens.map(&:id) - against

    last_call = question_for(questions) do |item|
      Array(item["options"]).any? { |option| option.is_a?(Hash) && option["ends"] }
    end
    finished = authors_of(last_call, "Nein, ich bin fertig")
    expect(finished).not_to be_empty
    questions.drop(questions.index(last_call) + 1).each do |later|
      expect(authors_of(later)).to match_array citizens.map(&:id) - finished
    end

    expect(Poll::Voter.where(poll: poll).pluck(:user_id)).to match_array citizens.map(&:id)
  end

  it "keeps every answer within what its question allows" do
    questions = seed

    questions.select { |question| question.votation_type.multiple? }.each do |question|
      per_citizen = answers_to(question).group(:author_id).count.values
      expect(per_citizen.max).to be <= question.max_votes
    end

    points = question_for(questions) { |item| item["type"] == "multiple_with_weight" }
    expect(answers_to(points).group(:author_id).sum(:answer_weight).values).to all(eq 10)
    expect(answers_to(points).maximum(:answer_weight)).to be <= 5

    map = question_for(questions) { |item| item["type"] == "map_points" }
    pins = answers_to(map).map { |answer| answer.map_points.count }
    expect(pins.size).to eq citizens.size
    expect(pins).to all(be_between(1, 3))

    open = questions.flat_map(&:question_answers).select(&:open_answer)
    expect(Poll::Answer.where(question_answer: open).pluck(:open_answer_text)).to all(be_present)
    wish = questions.last.question_answers.sole
    wishes = Poll::Answer.where(question_answer: wish).pluck(:open_answer_text)
    expect(wishes.uniq.size).to eq wishes.size
  end

  it "creates nothing twice and keeps the answers when it runs again" do
    questions = seed
    counts = record_counts
    copies = questions.flat_map(&:contexted_clones).map(&:id)

    again = seed

    expect(again.map(&:id)).to eq questions.map(&:id)
    expect(again.flat_map { |question| question.contexted_clones.reload.map(&:id) }).to match_array copies
    expect(record_counts).to eq counts
  end

  it "takes over a question that is there already, with the answers given to it" do
    existing = create(:poll_question, poll: poll, title: items.first["title"])
    option = create(:poll_question_answer, question: existing, title: items.first["options"].first["title"])
    Poll::Answer.create!(question: existing, author: citizens.first, answer: option.title,
                         question_answer: option)

    questions = seed

    expect(questions.first).to eq existing
    expect(existing.reload.question_answers.map(&:title)).to eq items.first["options"].pluck("title")
    expect(option.reload.description).to be_present
    expect(answers_to(existing).where(author: citizens.first).sole.question_answer).to eq option
  end

  it "stops at a question type it does not know" do
    expect { seed([{ "title" => "Frage", "type" => "ranking", "options" => ["A"] }]) }
      .to raise_error(DemoInstance::Error, /ranking/)
  end
end
