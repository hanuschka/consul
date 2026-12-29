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
                            votation_type_attributes: { vote_type: "matrix" } },
           matrix_setup: { rows: rows.join("\n"), answers: answers.join("\n"), vote_type: vote_type,
                           max_votes: max_votes, mandatory: mandatory }
         }
  end

  def matrix
    poll.questions.joins(:votation_type).where(votation_types: { vote_type: :matrix }).order(:id).last
  end

  def update_matrix(question, rows:, answers:, title: question.title)
    patch adm_projekts_phase_poll_question_path(projekt_phase, question),
          params: {
            poll_question: { title: title },
            matrix_setup: { rows: rows.join("\n"), answers: answers.join("\n"), vote_type: "multiple",
                            max_votes: 2, mandatory: "1" }
          }
  end

  def vote_type_select
    html.at_css("select[name='poll_question[votation_type_attributes][vote_type]']")
  end

  def vote_type_options
    vote_type_select.css("option").map { |option| option["value"] }
  end

  def counts
    [Poll::Question.count, Poll::Question::Row.count, Poll::Question::Answer.count]
  end

  def answer_titles(question)
    question.question_answers.sort_by(&:given_order).map(&:title)
  end

  it "has no button of its own on the list of questions" do
    get poll_questions_adm_projekts_phase_path(projekt_phase)

    expect(html.css("a").map { |a| a["href"].to_s }.grep(/matrix=/)).to be_empty
  end

  it "offers the matrix in the choice of type of a new question, with its rows and answers" do
    get new_adm_projekts_phase_poll_question_path(projekt_phase)

    expect(response.body).to include(I18n.t("adm.projekts.poll_questions.new.title"))
    expect(vote_type_options).to include("unique", "matrix")
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_present
    expect(html.at_css("textarea[name='matrix_setup[answers]']")).to be_present
    expect(html.css("input[type=hidden]").map { |input| input["name"] })
      .not_to include("poll_question[votation_type_attributes][vote_type]")
  end

  it "does not offer the matrix to a new bundle" do
    get new_adm_projekts_phase_poll_question_path(projekt_phase, bundle_question: true)

    expect(vote_type_select).to be_nil
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_nil
  end

  it "offers the matrix to a new sub-question of a bundle" do
    bundle = create(:poll_question, :bundle, poll: poll)
    get new_adm_projekts_phase_poll_question_path(projekt_phase, parent_question_id: bundle.id)

    expect(vote_type_options).to include("unique", "matrix")
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_present
    expect(html.at_css("input[name='poll_question[parent_question_id]']")["value"]).to eq bundle.id.to_s
  end

  describe "inside a bundle" do
    let!(:bundle) { create(:poll_question, :bundle, poll: poll) }

    def create_nested_matrix
      post adm_projekts_phase_poll_questions_path(projekt_phase),
           params: {
             poll_question: { poll_id: poll.id, title: "Wie zufrieden sind Sie?",
                              parent_question_id: bundle.id,
                              votation_type_attributes: { vote_type: "matrix" } },
             matrix_setup: { rows: "Kita\nSchule\nFreizeit", answers: "gut\nmittel\nschlecht\nweiß nicht",
                             vote_type: "unique", max_votes: 1, mandatory: "1" }
           }
    end

    it "creates the matrix as a sub-question with its rows and answers and returns to the bundle" do
      expect { create_nested_matrix }.to change { Poll::Question.count }.by(1)

      expect(matrix.parent_question).to eq bundle
      expect(matrix.rows.map(&:title)).to eq %w[Kita Schule Freizeit]
      expect(answer_titles(matrix)).to eq ["gut", "mittel", "schlecht", "weiß nicht"]
      expect(matrix).to be_answer_mandatory
      expect(bundle.reload.nested_questions).to eq [matrix]
      expect(response).to redirect_to(adm_projekts_phase_poll_question_path(projekt_phase, bundle))
    end

    it "edits the rows of the matrix inside the bundle and returns to the bundle" do
      create_nested_matrix

      get edit_adm_projekts_phase_poll_question_path(projekt_phase, matrix)
      expect(html.at_css("textarea[name='matrix_setup[rows]']").text).to include("Schule")

      update_matrix(matrix, rows: %w[Kita Schule Sport], answers: ["gut", "schlecht"])

      expect(matrix.reload.rows.map(&:title)).to eq %w[Kita Schule Sport]
      expect(answer_titles(matrix)).to eq ["gut", "schlecht"]
      expect(response).to redirect_to(adm_projekts_phase_poll_question_path(projekt_phase, bundle))
    end
  end

  it "does not offer the matrix when an ordinary question is edited" do
    question = create(:poll_question, poll: poll)

    get edit_adm_projekts_phase_poll_question_path(projekt_phase, question)

    expect(vote_type_options).to include("unique")
    expect(vote_type_options).not_to include("matrix")
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_nil
  end

  it "creates one question with its rows and answers" do
    expect { create_matrix }.to change { Poll::Question.count }.by(1)

    expect(matrix.rows.map(&:title)).to eq rows
    expect(answer_titles(matrix)).to eq answers
    expect(matrix.votation_type.max_votes).to eq 2
    expect(matrix).to be_answer_mandatory
    expect(matrix).not_to be_bundle_question
    expect(response).to redirect_to(adm_projekts_phase_poll_question_path(projekt_phase, matrix))
  end

  it "saves nothing and names the problem when an answer appears twice" do
    expect { create_matrix(answers: ["wichtig", "wichtig", "egal"]) }.not_to change { counts }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(I18n.t("adm.projekts.poll_questions.matrix.errors.answers_duplicate"))
    expect(html.at_css("textarea[name='matrix_setup[answers]']").text).to include("wichtig")
    expect(vote_type_select.at_css("option[selected]")["value"]).to eq "matrix"
  end

  it "fills the form of a matrix question with its rows and answers" do
    create_matrix

    get edit_adm_projekts_phase_poll_question_path(projekt_phase, matrix)

    expect(response.body).to include(I18n.t("adm.projekts.poll_questions.edit.matrix_title"))
    lines_in = lambda do |field|
      Polls::MatrixBuilder.lines(html.at_css("textarea[name='matrix_setup[#{field}]']").text)
    end

    expect(lines_in.call("rows")).to eq rows
    expect(lines_in.call("answers")).to eq answers
  end

  it "adds a row and renames an answer, keeping the records it can" do
    create_matrix
    question = matrix
    kept_ids = question.rows.map(&:id)
    renamed = ["sehr wichtig", "eher wichtig", "neutral", "unwichtig", "egal"]

    update_matrix(question, rows: rows + ["Fahrraeder"], answers: renamed)

    question.reload
    expect(question.rows.map(&:title)).to eq rows + ["Fahrraeder"]
    expect(question.rows.map(&:id).first(8)).to eq kept_ids
    expect(answer_titles(question)).to eq renamed
  end

  it "keeps the rows and answers when the question itself cannot be saved" do
    create_matrix
    question = matrix

    expect do
      update_matrix(question, rows: rows + ["Fahrraeder"], answers: answers + ["weiss nicht"], title: "")
    end.not_to change { counts }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(question.reload.rows.map(&:title)).to eq rows
    expect(answer_titles(question)).to eq answers
  end

  it "shows the rows and answers on the page of the question" do
    create_matrix

    get adm_projekts_phase_poll_question_path(projekt_phase, matrix)

    expect(response).to have_http_status(:ok)
    table = html.at_css(".kern-table-responsive table.kern-table")
    expect(table.css("thead th[scope=col]").map { |th| th.text.strip }.drop(1)).to eq answers
    expect(table.css("tbody th[scope=row]").map { |th| th.text.strip }).to eq rows
    markers = table.css("tbody td span[aria-hidden='true']").map { |span| span.text.strip }
    expect(markers.uniq).to eq ["check_box_outline_blank"]
    expect(markers.size).to eq rows.size * answers.size
    expect(table.css("input, form")).to be_empty
    expect(response.body).to include(I18n.t("custom.polls.questions.hint.matrix_multiple", count: 2))
    expect(response.body).to include(I18n.t("custom.polls.questions.hint.mandatory"))
  end

  it "no longer offers a bundle the switch to a table" do
    question = create(:poll_question, :bundle, poll: poll)

    get edit_adm_projekts_phase_poll_question_path(projekt_phase, question)

    expect(html.at_css("input[name='poll_question[matrix]']")).to be_nil
    expect(html.at_css("textarea[name='matrix_setup[rows]']")).to be_nil
  end

  it "lets a project manager of the project open and save the form" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: projekt_phase.projekt, projekt_manager: manager,
                                        permissions: ["manage"])
    login_as(manager.user)

    get new_adm_projekts_phase_poll_question_path(projekt_phase)
    expect(response).to have_http_status(:ok)

    create_matrix
    expect(matrix.rows.map(&:title)).to eq rows
  end
end
