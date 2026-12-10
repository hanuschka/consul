require "rails_helper"

describe "Matrix questions in /adm", type: :request do
  let(:poll) { create(:poll) }
  let(:projekt_phase) { poll.projekt_phase }
  let(:admin) { create(:administrator).user }
  let(:rows) { %w[Lebensmittel Kleidung Elektronik Moebel Buecher Spielzeug Werkzeug Pflanzen] }
  let(:answers) { ["sehr wichtig", "wichtig", "neutral", "unwichtig", "egal"] }

  before { login_as(admin) }

  def html
    Nokogiri::HTML(response.body)
  end

  def create_matrix(rows: self.rows, answers: self.answers, vote_type: "multiple", max_votes: 2,
                    mandatory: "1")
    post adm_projekts_phase_poll_questions_path(projekt_phase),
         params: {
           poll_question: { poll_id: poll.id, title: "Wie wichtig ist Ihnen das?",
                            bundle_question: true, matrix: true },
           matrix_setup: { rows: rows.join("\n"), answers: answers.join("\n"), vote_type: vote_type,
                           max_votes: max_votes, mandatory: mandatory }
         }
  end

  def bundle
    poll.questions.where(bundle_question: true).order(:id).last
  end

  def update_matrix(question, rows:, answers:, matrix: "1", vote_type: "multiple", title: question.title)
    patch adm_projekts_phase_poll_question_path(projekt_phase, question),
          params: {
            poll_question: { title: title, matrix: matrix },
            matrix_setup: { rows: rows.join("\n"), answers: answers.join("\n"), vote_type: vote_type,
                            max_votes: 2, mandatory: "1" }
          }
  end

  def counts
    [Poll::Question.count, Poll::Question::Answer.count, Poll::Answer.count]
  end

  it "offers a third button on the list of questions" do
    get poll_questions_adm_projekts_phase_path(projekt_phase)

    label = I18n.t("adm.projekts.phases.poll_questions.create_matrix_question")
    link = html.css("a").find { |a| a.text.include?(label) }

    expect(link).to be_present
    expect(link["href"]).to include("bundle_question=true")
    expect(link["href"]).to include("matrix=true")
  end

  it "opens the form with rows and answers" do
    get new_adm_projekts_phase_poll_question_path(projekt_phase, bundle_question: true, matrix: true)

    expect(response.body).to include(I18n.t("adm.projekts.poll_questions.new.matrix_title"))
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_present
    expect(html.at_css("textarea[name='matrix_setup[answers]']")).to be_present
    expect(html.at_css("input[type=hidden][name='poll_question[matrix]'][value='true']")).to be_present
  end

  it "creates the bundle with one row per line, all with the same answers" do
    create_matrix

    expect(bundle.matrix).to be true
    expect(bundle.nested_questions.map(&:title)).to eq rows
    answers_per_row = bundle.nested_questions.map do |row|
      row.question_answers.sort_by(&:given_order).map(&:title)
    end
    expect(answers_per_row.uniq).to eq [answers]
    expect(bundle.nested_questions.map(&:max_votes).uniq).to eq [2]
    expect(bundle.nested_questions.map(&:answer_mandatory).uniq).to eq [true]
    expect(bundle).to be_show_as_matrix
    expect(response).to redirect_to(adm_projekts_phase_poll_question_path(projekt_phase, bundle))
  end

  it "saves nothing and names the problem when an answer appears twice" do
    expect { create_matrix(answers: ["wichtig", "wichtig", "egal"]) }.not_to change { counts }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(I18n.t("adm.projekts.poll_questions.matrix.errors.answers_duplicate"))
    expect(html.at_css("textarea[name='matrix_setup[answers]']").text).to include("wichtig")
  end

  it "fills the form of a table bundle with its rows and answers" do
    create_matrix

    get edit_adm_projekts_phase_poll_question_path(projekt_phase, bundle)

    expect(response.body).to include(I18n.t("adm.projekts.poll_questions.edit.matrix_title"))
    lines_in = lambda do |field|
      Polls::MatrixBuilder.lines(html.at_css("textarea[name='matrix_setup[#{field}]']").text)
    end

    expect(lines_in.call("rows")).to eq rows
    expect(lines_in.call("answers")).to eq answers
    expect(html.at_css("input[type=checkbox][name='poll_question[matrix]']")["checked"]).to be_present
  end

  it "adds a row and renames an answer, keeping the records it can" do
    create_matrix
    question = bundle
    kept_ids = question.nested_questions.map(&:id)

    update_matrix(question, rows: rows + ["Fahrraeder"],
                            answers: ["sehr wichtig", "eher wichtig", "neutral", "unwichtig", "egal"])

    question.reload
    expect(question.nested_questions.map(&:title)).to eq rows + ["Fahrraeder"]
    expect(question.nested_questions.map(&:id).first(8)).to eq kept_ids
    expect(question.matrix_columns).to eq ["sehr wichtig", "eher wichtig", "neutral", "unwichtig", "egal"]
    expect(question).to be_show_as_matrix
  end

  it "keeps the rows and answers when the bundle itself cannot be saved" do
    create_matrix
    question = bundle

    expect do
      update_matrix(question, rows: rows + ["Fahrraeder"], answers: answers + ["weiss nicht"], title: "")
    end.not_to change { counts }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(question.reload.nested_questions.map(&:title)).to eq rows
    expect(question.matrix_columns).to eq answers
  end

  it "rebuilds the clones of a question contextualized by a row when its answers change" do
    create_matrix
    dependent = create(:poll_question, poll: poll, contextualize_by_question: bundle.nested_questions.first)
    dependent.regenerate_contexted_clones
    new_answers = ["sehr wichtig", "wichtig", "egal", "ganz neu"]

    update_matrix(bundle, rows: rows, answers: new_answers)

    expect(response).to redirect_to(poll_questions_adm_projekts_phase_path(projekt_phase))
    expect(dependent.reload.contexted_clones.map { |clone| clone.context.title }).to match_array new_answers
  end

  it "switches a fitting bundle on and off without touching its rows and answers" do
    question = create(:poll_question, :bundle, poll: poll)
    Polls::MatrixBuilder.new(question, rows: "Lebensmittel\nKleidung", answers: "ja\nnein",
                                       vote_type: "unique").call
    row = question.nested_questions.first
    Poll::Answer.create!(question: row, answer: row.question_answers.first.title, author: create(:user))
    ids = -> { [Poll::Question.ids.sort, Poll::Question::Answer.ids.sort, Poll::Answer.ids.sort] }
    before = ids.call

    switch_on = { poll_question: { title: question.title, matrix: "1" }}
    patch adm_projekts_phase_poll_question_path(projekt_phase, question), params: switch_on
    expect(question.reload).to be_show_as_matrix

    switch_off = { poll_question: { title: question.title, matrix: "0" }}
    patch adm_projekts_phase_poll_question_path(projekt_phase, question), params: switch_off
    expect(question.reload.matrix).to be false
    expect(ids.call).to eq before
  end

  it "refuses the switch with the reason when the rows have different answers" do
    question = create(:poll_question, :bundle, poll: poll)
    first = create(:poll_question, poll: poll, parent_question: question, title: "Lebensmittel")
    second = create(:poll_question, poll: poll, parent_question: question, title: "Kleidung")
    create(:poll_question_answer, question: first, title: "ja", given_order: 1)
    create(:poll_question_answer, question: first, title: "nein", given_order: 2)
    create(:poll_question_answer, question: second, title: "ja", given_order: 1)
    create(:poll_question_answer, question: second, title: "vielleicht", given_order: 2)

    switch_on = { poll_question: { title: question.title, matrix: "1" }}
    patch adm_projekts_phase_poll_question_path(projekt_phase, question), params: switch_on

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(
      CGI.escapeHTML(I18n.t("activerecord.errors.models.poll/question.attributes.matrix.answers"))
    )
    expect(question.reload.matrix).to be false
  end

  it "shows the switch disabled with the reason for a bundle that cannot be a table" do
    question = create(:poll_question, :bundle, poll: poll)

    get edit_adm_projekts_phase_poll_question_path(projekt_phase, question)

    expect(html.at_css("input[type=checkbox][name='poll_question[matrix]']")["disabled"]).to be_present
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_nil
  end

  it "notes the table on the page of the bundle" do
    create_matrix

    get adm_projekts_phase_poll_question_path(projekt_phase, bundle)

    note = I18n.t("adm.projekts.poll_questions.matrix.shown_as_table").strip

    expect(response.body).to include(CGI.escapeHTML(note))
  end

  it "lets a project manager of the project open and save the form" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: projekt_phase.projekt, projekt_manager: manager,
                                        permissions: ["manage"])
    login_as(manager.user)

    get new_adm_projekts_phase_poll_question_path(projekt_phase, bundle_question: true, matrix: true)
    expect(response).to have_http_status(:ok)

    create_matrix
    expect(bundle).to be_show_as_matrix
  end
end
