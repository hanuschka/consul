require "rails_helper"

describe "Answers in columns on a poll question in /adm", type: :request do
  let(:poll) { create(:poll) }
  let(:projekt_phase) { poll.projekt_phase }
  let(:admin) { create(:administrator).user }

  before { login_as(admin) }

  it "is off by default for a new question" do
    post adm_projekts_phase_poll_questions_path(projekt_phase),
         params: {
           poll_question: {
             poll_id: poll.id,
             title: "Which department?",
             votation_type_attributes: { vote_type: "unique" }
           }
         }

    expect(poll.questions.order(:id).last.answers_in_columns).to be false
  end

  it "stores the option and shows it ticked when the form is opened again" do
    question = create(:poll_question, poll: poll)

    patch adm_projekts_phase_poll_question_path(projekt_phase, question),
          params: {
            poll_question: {
              title: question.title,
              answers_in_columns: "1",
              votation_type_attributes: { id: question.votation_type.id, vote_type: "unique" }
            }
          }

    expect(question.reload.answers_in_columns).to be true

    get edit_adm_projekts_phase_poll_question_path(projekt_phase, question)

    checkbox = Nokogiri::HTML(response.body)
                       .at_css("input[type=checkbox][name='poll_question[answers_in_columns]']")

    expect(response.body).to include(I18n.t("activerecord.attributes.poll/question.answers_in_columns"))
    expect(checkbox["checked"]).to be_present
  end
end
