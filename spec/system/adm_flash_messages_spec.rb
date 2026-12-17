require "rails_helper"

describe "Flash messages in /adm", :js do
  let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
  let(:poll) { create(:poll, projekt_phase: projekt_phase, live: false) }
  let(:source) do
    create(:poll_question, poll: poll, votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
  end
  let(:dependent) { create(:poll_question, poll: poll, contextualize_by_poll_question_id: source.id) }

  before do
    create(:poll_question_answer, question: source)
    create(:poll_question_answer, question: dependent)
    dependent.regenerate_contexted_clones
    variant = dependent.contexted_clones.reload.first
    Poll::Answer.create!(question: variant, author: create(:user),
                         answer: variant.question_answers.first.title)
    login_as(create(:administrator).user)
  end

  def box_of(selector)
    page.evaluate_script("document.querySelector('#{selector}').getBoundingClientRect().toJSON()")
  end

  it "shows a hint and a success message below each other" do
    visit edit_adm_projekts_phase_poll_question_path(projekt_phase, dependent)
    find("form[action$='/poll_questions/#{dependent.id}'] button[type=submit]").click

    hint = I18n.t("adm.projekts.poll_questions.contexted_clones.test_votes_discarded")
    expect(page).to have_css(".kern-flash--danger", text: hint)
    expect(page).to have_css(".kern-flash--success")
    expect(box_of(".kern-flash--success")["top"]).to be >= box_of(".kern-flash--danger")["bottom"]
  end

  it "shows only the latest of several success messages" do
    visit adm_projekts_phase_poll_question_path(projekt_phase, source)
    page.execute_script(<<~JS)
      ["Erste", "Zweite"].forEach((text) => {
        document.getElementById("flash-messages").insertAdjacentHTML(
          "beforeend", `<div class="kern-flash kern-flash--success" role="alert"><span>${text}</span></div>`
        )
      })
    JS

    expect(page).to have_css(".kern-flash--success", text: "Zweite")
    expect(page).not_to have_css(".kern-flash--success", text: "Erste")
  end
end
