require "rails_helper"

describe Polls::ResultMatrixComponent, type: :component do
  def row(id, title, counts, titles: %w[wichtig neutral egal])
    { "id" => id, "title" => title, "vote_type" => "unique",
      "answers" => titles.each_with_index.map do |answer, index|
        { "id" => (id * 10) + index, "title" => answer, "count" => counts[index] }
      end }
  end

  let(:bundle) do
    { "id" => 1, "title" => "Wie wichtig ist Ihnen das?",
      "nested_questions" => [row(2, "Lebensmittel", [3, 1, 0]), row(3, "Kleidung", [2, 2, 0])] }
  end

  def render_matrix(question = bundle, details: false)
    render_inline(Polls::ResultMatrixComponent.new(question: question, respondents: {}, poll_id: 7,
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

  it "marks the strongest answer of every row and tints the cells by their share" do
    render_matrix

    first, second = page.all("tbody tr").to_a
    expect(first.all("td.-lead").map { |cell| cell.find("strong").text }).to eq ["75%"]
    expect(second.all("td.-lead").map { |cell| cell.find("strong").text }).to eq ["50%", "50%"]
    expect(first.first("td.dt-result-matrix--cell")[:style]).to eq "--tint: 30.0%"
  end

  it "offers details only where they are offered and the answer has votes" do
    render_matrix(details: true)

    buttons = page.all("button.js-result-details")
    expect(buttons.size).to eq 4
    expect(buttons.first["data-url"]).to eq "/polls/7/question_answers/20/details"
    expect(buttons.first["aria-label"]).to include("Lebensmittel", "wichtig", "75%")

    render_matrix(details: false)
    expect(page).not_to have_css("button.js-result-details")
  end

  it "draws nothing when the rows have different answers" do
    bundle["nested_questions"] << row(4, "Elektronik", [1, 1, 1], titles: %w[wichtig egal neutral])

    render_matrix

    expect(page).not_to have_css("table")
  end

  describe "in the results of a bundle" do
    def render_bundle(matrix:)
      render_inline(Polls::ResultQuestionComponent.new(question: bundle, respondents: {}, poll_id: 7,
                                                       matrix: matrix))
    end

    it "shows the table and keeps the bars of the rows" do
      render_bundle(matrix: true)

      expect(page).to have_css("section.dt-result-card.-bundle.-matrix table.dt-result-matrix")
      expect(page).to have_css(".dt-result-matrix-bars .dt-result-sub", count: 2)
    end

    it "shows no table without the switch" do
      render_bundle(matrix: false)

      expect(page).not_to have_css("table")
      expect(page).not_to have_css(".-matrix")
      expect(page).to have_css("section.dt-result-card.-bundle > .dt-result-sub", count: 2)
    end
  end

  describe "the bundles the results page draws as a table" do
    it "are those switched on whose rows fit" do
      poll = create(:poll)
      table = create(:poll_question, :bundle, poll: poll, matrix: true)
      Polls::MatrixBuilder.new(table, rows: "Lebensmittel\nKleidung", answers: "ja\nnein",
                                      vote_type: "unique").call
      plain = create(:poll_question, :bundle, poll: poll)
      Polls::MatrixBuilder.new(plain, rows: "Fahrrad fahren", answers: "ja\nnein", vote_type: "unique").call
      questions = [table, plain].map do |question|
        rows = question.nested_questions.map { |nested| { "id" => nested.id } }
        { "id" => question.id, "nested_questions" => rows }
      end
      stats = { "polls" => [{ "id" => poll.id, "questions" => questions }] }

      component = Polls::ResultsComponent.new(poll: poll, phase: { "stats" => stats })

      expect(component.matrix_ids).to eq Set[table.id]
    end
  end
end
