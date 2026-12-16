require "rails_helper"

describe Polls::ResultMatrixComponent, type: :component do
  def row(row_id, title, counts, titles: %w[wichtig neutral egal], vote_type: "unique")
    { "id" => "row-#{row_id}", "row_id" => row_id, "title" => title, "vote_type" => vote_type,
      "answers" => titles.each_with_index.map do |answer, index|
        { "id" => 20 + index, "row_id" => row_id, "title" => answer, "count" => counts[index] }
      end }
  end

  let(:matrix) do
    { "id" => 1, "title" => "Wie wichtig ist Ihnen das?", "vote_type" => "matrix", "answers" => [],
      "nested_questions" => [row(2, "Lebensmittel", [3, 1, 0]), row(3, "Kleidung", [2, 2, 0])] }
  end

  def render_matrix(question = matrix, details: false, respondents: {})
    render_inline(Polls::ResultMatrixComponent.new(question: question, respondents: respondents, poll_id: 7,
                                                   details: details))
  end

  it "shows per cell the share the bars of the row show, in the order of the answers" do
    render_matrix

    expect(page).to have_css("table.dt-result-matrix caption", text: "Wie wichtig ist Ihnen das?")
    expect(page.all("thead th[scope=col]").map(&:text))
      .to eq ["wichtig", "neutral", "egal", I18n.t("custom.polls.detail.figures.matrix.people")]
    expect(page.all("tbody th[scope=row]").map(&:text)).to eq %w[Lebensmittel Kleidung]

    first, second = page.all("tbody tr").to_a
    expect(first.all("td.dt-result-matrix--cell strong").map(&:text)).to eq ["75%", "25%", "0%"]
    expect(second.all("td.dt-result-matrix--cell strong").map(&:text)).to eq ["50%", "50%", "0%"]
    expect(first.all("td.dt-result-matrix--people").map(&:text).map(&:strip)).to eq ["4"]
  end

  it "counts the people of a row with several answers from the respondents of that row" do
    question = matrix.merge("nested_questions" => [row(2, "Lebensmittel", [3, 1, 0], vote_type: "multiple"),
                                                   row(3, "Kleidung", [2, 2, 0], vote_type: "multiple")])

    render_matrix(question, respondents: { "row-2" => 5, "row-3" => 3 })

    people = page.all("tbody td.dt-result-matrix--people").map(&:text).map(&:strip)
    expect(people).to eq %w[5 3]
  end

  it "marks the strongest answer of every row and tints the cells by their share" do
    render_matrix

    first, second = page.all("tbody tr").to_a
    expect(first.all("td.-lead").map { |cell| cell.find("strong").text }).to eq ["75%"]
    expect(second.all("td.-lead").map { |cell| cell.find("strong").text }).to eq ["50%", "50%"]
    expect(first.first("td.dt-result-matrix--cell")[:style]).to eq "--tint: 30.0%"
  end

  it "offers details only where they are offered and the answer has votes, for the row of the cell" do
    render_matrix(details: true)

    buttons = page.all("button.js-result-details")
    expect(buttons.size).to eq 4
    expect(buttons.first["data-url"]).to eq "/polls/7/question_answers/20/details?row_id=2"
    expect(buttons.last["data-url"]).to eq "/polls/7/question_answers/21/details?row_id=3"
    expect(buttons.first["aria-label"]).to include("Lebensmittel", "wichtig", "75%")

    render_matrix(details: false)
    expect(page).not_to have_css("button.js-result-details")
  end

  it "draws nothing when the rows have different answers" do
    matrix["nested_questions"] << row(4, "Elektronik", [1, 1, 1], titles: %w[wichtig egal neutral])

    render_matrix

    expect(page).not_to have_css("table")
  end

  describe "in the results of a matrix question" do
    def render_question(table:, details: false)
      render_inline(Polls::ResultQuestionComponent.new(question: matrix, respondents: {}, poll_id: 7,
                                                       details: details, matrix: table))
    end

    it "shows the table and keeps the bars of the rows" do
      render_question(table: true)

      expect(page).to have_css("section.dt-result-card.-bundle.-matrix table.dt-result-matrix")
      expect(page).to have_css(".dt-result-matrix-bars .dt-result-sub", count: 2)
    end

    it "links the details of the bars to their row" do
      render_question(table: true, details: true)

      urls = page.all(".dt-result-matrix-bars button.js-result-details").map { |button| button["data-url"] }
      expect(urls).to include("/polls/7/question_answers/20/details?row_id=2",
                              "/polls/7/question_answers/21/details?row_id=3")
    end

    it "shows no table where the results page does not ask for one" do
      render_question(table: false)

      expect(page).not_to have_css("table")
      expect(page).not_to have_css(".-matrix")
      expect(page).to have_css("section.dt-result-card.-bundle > .dt-result-sub", count: 2)
    end
  end

  describe "the results page" do
    let(:poll) { create(:poll) }
    let(:question) do
      create(:poll_question, :matrix, poll: poll,
                                      votation_type: VotationType.new(vote_type: :matrix, max_votes: 2))
    end
    let(:bundle) { create(:poll_question, :bundle, poll: poll) }

    before do
      Polls::MatrixBuilder.new(question, rows: "Lebensmittel\nKleidung", answers: "ja\nnein",
                                         vote_type: "multiple", max_votes: 2).call
    end

    def component
      rows = question.rows.map { |record| { "id" => "row-#{record.id}", "row_id" => record.id } }
      questions = [{ "id" => question.id, "vote_type" => "matrix", "nested_questions" => rows },
                   { "id" => bundle.id, "nested_questions" => [] }]
      stats = { "polls" => [{ "id" => poll.id, "questions" => questions }] }

      Polls::ResultsComponent.new(poll: poll, phase: { "stats" => stats })
    end

    def vote(author, row, title)
      option = question.question_answers.find { |answer| answer.title == title }
      question.answers.create!(author: author, row: row, question_answer: option, answer: title)
    end

    it "draws the matrix questions as a table" do
      expect(component.matrix_ids).to eq Set[question.id]
    end

    it "counts the people of the question and of each of its rows" do
      first_row, second_row = question.rows.to_a
      someone = create(:user)
      vote(someone, first_row, "ja")
      vote(someone, first_row, "nein")
      vote(someone, second_row, "ja")
      vote(create(:user), first_row, "nein")

      expect(component.respondents).to eq(question.id => 2,
                                          "row-#{first_row.id}" => 2,
                                          "row-#{second_row.id}" => 1)
    end
  end
end
