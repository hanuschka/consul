require "rails_helper"

describe Polls::ResultQuestionComponent, type: :component do
  def row(row_id, title, counts)
    { "id" => "row-#{row_id}", "row_id" => row_id, "title" => title, "vote_type" => "unique",
      "answers" => %w[gut schlecht].each_with_index.map do |answer, index|
        { "id" => 20 + index, "row_id" => row_id, "title" => answer, "count" => counts[index] }
      end }
  end

  let(:matrix) do
    { "id" => 5, "title" => "Wie zufrieden sind Sie?", "vote_type" => "matrix", "answers" => [],
      "nested_questions" => [row(2, "Kita", [3, 1]), row(3, "Schule", [1, 3])] }
  end

  let(:age) do
    { "id" => 6, "title" => "Alter", "vote_type" => "unique",
      "answers" => [{ "id" => 30, "title" => "unter 6", "count" => 2 }] }
  end

  let(:bundle) do
    { "id" => 4, "title" => "Ihr erstes Kind", "vote_type" => "unique", "answers" => [],
      "nested_questions" => [age, matrix] }
  end

  it "shows a matrix inside a bundle as a table, beside the other sub-questions" do
    render_inline(Polls::ResultQuestionComponent.new(question: bundle, respondents: {}, poll_id: 7))

    expect(page).to have_css("table.dt-result-matrix", count: 1)
    expect(page).to have_css("table.dt-result-matrix caption", text: "Wie zufrieden sind Sie?")
    expect(page.all("table.dt-result-matrix tbody th[scope=row]").map(&:text)).to eq %w[Kita Schule]
    expect(page).to have_text "Alter"
  end
end
