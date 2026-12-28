require "rails_helper"

# Going on with a mandatory question left open takes the citizen to the first one, with the
# keyboard as well: the focus stands on its first answer, and the message belongs to it
# (App.PollFeedback in app/assets/javascripts/custom/poll_feedback.js).
describe "Going on without a mandatory answer", type: :system do
  let(:phase) { create(:voting_phase, active: true) }
  let(:poll) { phase.poll.tap { |poll| poll.update!(live: true) } }
  let(:missing_text) { I18n.t("custom.polls.questions.feedback.missing") }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    poll.projekt_phase.settings
        .find_or_create_by!(key: "feature.resource.wizard_mode")
        .update!(value: "active")
    login_as(create(:user))
  end

  after { Capybara.current_window.resize_to(1200, 800) }

  def matrix(**attributes)
    question = create(:poll_question, :matrix, poll: poll, title: "Matrix", given_order: 1, **attributes)
    builder = Polls::MatrixBuilder.new(question, rows: %w[Forest River], answers: %w[Good Fair Poor],
                                                 vote_type: "unique", mandatory: true)
    builder.call || raise(builder.errors.inspect)
    question.reload
  end

  def last_step
    question = create(:poll_question, poll: poll, title: "Last question", given_order: 9)
    create(:poll_question_answer, question: question, title: "Yes")
  end

  def visit_poll(width)
    Capybara.current_window.resize_to(width, 800)
    visit poll_path(poll.id)
    expect(page).to have_css(".js-question-wizard-item.-visible")
  end

  def go_on_by_keyboard
    find(".js-question-wizard-next", match: :first).send_keys(:enter)
  end

  def box_of(record)
    "#{ActionView::RecordIdentifier.dom_id(record)}_answers"
  end

  def expect_focus_on(box, title)
    expect(page).to have_css("##{box} button:focus", text: title)

    group = find("##{box}")
    expect(find("##{group["aria-describedby"]}")).to have_text(missing_text)
  end

  { "a desktop" => 1200, "a phone" => 360 }.each do |device, width|
    context "on #{device}" do
      it "puts the focus on the first answer of the first open row of a matrix" do
        question = matrix
        last_step
        visit_poll(width)

        go_on_by_keyboard

        expect_focus_on(box_of(question.rows.first), "Good")
      end

      it "skips a row that is answered" do
        question = matrix
        last_step
        visit_poll(width)
        first_box = "##{box_of(question.rows.first)}"
        within(first_box) { click_button "Fair" }
        expect(page).to have_css("#{first_box} .js-question-answered", visible: :all, wait: 15)

        go_on_by_keyboard

        expect_focus_on(box_of(question.rows.second), "Good")
      end
    end
  end

  it "does the same for a matrix inside a bundle" do
    bundle = create(:poll_question, poll: poll, bundle_question: true, title: "Bundle", given_order: 1)
    question = matrix(parent_question_id: bundle.id)
    last_step
    visit_poll(1200)

    go_on_by_keyboard

    expect_focus_on(box_of(question.rows.first), "Good")
  end

  it "does the same for a question with one choice, and takes the message back with the answer" do
    question = create(:poll_question, poll: poll, title: "Single", given_order: 1, answer_mandatory: true)
    create(:poll_question_answer, question: question, title: "First")
    create(:poll_question_answer, question: question, title: "Second")
    last_step
    visit_poll(1200)

    go_on_by_keyboard
    expect_focus_on(box_of(question), "First")

    within("##{box_of(question)}") { click_button "Second" }
    expect(page).to have_no_text(missing_text, wait: 15)
    expect(find("##{box_of(question)}")["aria-describedby"]).to be_blank
  end
end
