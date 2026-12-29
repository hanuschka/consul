require "rails_helper"

# An answer looks chosen the moment it is clicked, before the server has stored it
# (app/assets/javascripts/custom/poll_feedback.js). The specs hold the requests of the
# page back, so that what stands there before the response can be read.
describe "An answer of a poll is marked at once", type: :system do
  let(:user) { create(:user) }
  let(:phase) { create(:voting_phase, active: true) }
  let(:poll) { phase.poll.tap { |poll| poll.update!(live: true) } }
  let(:votation_type) { VotationType.new(vote_type: :unique) }
  let(:question) { create(:poll_question, poll: poll, votation_type: votation_type) }
  let(:box) { "#poll_question_#{question.id}_answers" }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before { login_as(user) }

  def option(title)
    create(:poll_question_answer, question: question, title: title)
  end

  # From here on no request of the page leaves the browser until it is let go.
  def hold_requests
    page.execute_script(<<~JS)
      (function() {
        var send = XMLHttpRequest.prototype.send;
        window.heldRequests = [];
        window.holdRequests = true;

        XMLHttpRequest.prototype.send = function(body) {
          var xhr = this;
          if (!window.holdRequests) {
            return send.call(xhr, body);
          }
          window.heldRequests.push({ xhr: xhr, go: function() { send.call(xhr, body); } });
        };
      })();
    JS
  end

  def held_requests
    page.evaluate_script("window.heldRequests.length")
  end

  def release_requests
    page.execute_script(<<~JS)
      window.holdRequests = false;
      window.heldRequests.splice(0).forEach(function(held) { held.go(); });
    JS
  end

  def fail_requests
    page.execute_script(<<~JS)
      window.holdRequests = false;
      window.heldRequests.splice(0).forEach(function(held) { held.xhr.onerror(); });
    JS
  end

  def stored_answers
    Poll::Answer.where(question: question, author: user).pluck(:answer)
  end

  context "with one answer allowed" do
    before do
      option("Yes")
      option("No")
      visit poll_path(poll.id)
    end

    it "shows the answer as chosen before the server has answered" do
      hold_requests

      within(box) { click_button "Yes" }

      expect(page).to have_css("#{box} button.answered[aria-pressed=true]", exact_text: "Yes")
      expect(page).to have_css("#{box} button.secondary.hollow[aria-pressed=false]", exact_text: "No")
      expect(held_requests).to eq 1
      expect(stored_answers).to be_empty

      release_requests

      expect(page).to have_css("#{box} .js-question-answered button[aria-pressed=true]", exact_text: "Yes")
      expect(stored_answers).to eq ["Yes"]
    end

    it "takes the mark from the answer chosen before in the same moment" do
      within(box) { click_button "Yes" }
      expect(page).to have_css("#{box} .js-question-answered")

      hold_requests
      within(box) { click_button "No" }

      expect(page).to have_css("#{box} button.answered[aria-pressed=true]", exact_text: "No")
      expect(page).to have_css("#{box} button[aria-pressed=false]", exact_text: "Yes")
      expect(page).to have_css("#{box} button[aria-pressed=true]", count: 1)
      expect(stored_answers).to eq ["Yes"]

      release_requests

      expect(page).to have_css("#{box} .js-question-answered button", exact_text: "No")
      expect(stored_answers).to eq ["No"]
    end

    it "takes back at once an answer that is clicked again" do
      within(box) { click_button "Yes" }
      expect(page).to have_css("#{box} .js-question-answered")

      hold_requests
      within(box) { find("button[aria-pressed=true]").click }

      expect(page).to have_no_css("#{box} button[aria-pressed=true]")
      expect(stored_answers).to eq ["Yes"]

      release_requests

      expect(page).to have_no_css("#{box} .js-question-answered")
      expect(stored_answers).to be_empty
    end

    it "returns to what was stored and says so when storing fails" do
      within(box) { click_button "Yes" }
      expect(page).to have_css("#{box} .js-question-answered")

      hold_requests
      within(box) { click_button "No" }
      expect(page).to have_css("#{box} button[aria-pressed=true]", exact_text: "No")

      fail_requests

      expect(page).to have_css("#{box} button.answered[aria-pressed=true]", exact_text: "Yes")
      expect(page).to have_css("#{box} button.secondary.hollow[aria-pressed=false]", exact_text: "No")
      expect(page).to have_css(".js-poll-state.-error", text: I18n.t("custom.polls.questions.feedback.error"))
      expect(stored_answers).to eq ["Yes"]
    end

    it "stores the answer clicked last when a second one is clicked while the first is on its way" do
      hold_requests

      within(box) do
        click_button "Yes"
        click_button "No"
      end

      expect(page).to have_css("#{box} button[aria-pressed=true]", exact_text: "No")
      expect(page).to have_css("#{box} button[aria-pressed=true]", count: 1)
      expect(held_requests).to eq 1

      release_requests

      expect(page).to have_css("#{box} .js-question-answered button", exact_text: "No")
      expect(page).to have_css("#{box} button[aria-pressed=true]", count: 1)
      expect(stored_answers).to eq ["No"]
    end

    it "keeps an answer that is clicked twice in one go" do
      hold_requests

      within(box) { find("button", exact_text: "Yes").double_click }
      expect(page).to have_css("#{box} button[aria-pressed=true]", exact_text: "Yes")

      release_requests

      expect(page).to have_css("#{box} .js-question-answered button", exact_text: "Yes")
      expect(stored_answers).to eq ["Yes"]
    end
  end

  context "with two of three answers allowed" do
    let(:votation_type) { VotationType.new(vote_type: :multiple, max_votes: 2) }

    before do
      option("Trees")
      option("Benches")
      option("Lights")
      visit poll_path(poll.id)
    end

    it "marks both answers at once and offers no third" do
      hold_requests

      within(box) do
        click_button "Trees"
        click_button "Benches"
      end

      expect(page).to have_css("#{box} button[aria-pressed=true]", count: 2)
      expect(page).to have_css("#{box} button[aria-pressed=false][disabled]", exact_text: "Lights")
      expect(stored_answers).to be_empty

      page.execute_script("document.querySelector('#{box} button[disabled]').click()")
      expect(page).to have_css("#{box} button[aria-pressed=true]", count: 2)

      release_requests

      expect(page).to have_css("#{box} .js-question-answered", count: 2)
      expect(page).to have_css("#{box} button[aria-pressed=false][disabled]", exact_text: "Lights")
      expect(stored_answers).to match_array %w[Trees Benches]
    end

    it "offers the third answer again as soon as one is taken back" do
      within(box) { click_button "Trees" }
      expect(page).to have_css("#{box} .js-question-answered", count: 1)
      within(box) { click_button "Benches" }
      expect(page).to have_css("#{box} .js-question-answered", count: 2)

      hold_requests
      within(box) do
        click_button "Trees"
        click_button "Lights"
      end

      expect(page).to have_css("#{box} button[aria-pressed=true]", exact_text: "Lights")
      expect(page).to have_css("#{box} button[aria-pressed=false][disabled]", exact_text: "Trees")

      release_requests

      expect(page).to have_css("#{box} .js-question-answered button", exact_text: "Lights")
      expect(page).to have_css("#{box} .js-question-answered", count: 2)
      expect(stored_answers).to match_array %w[Benches Lights]
    end
  end

  context "with a rating scale" do
    let(:votation_type) { VotationType.new(vote_type: :rating_scale) }

    before do
      %w[1 2 3].each { |step| option(step) }
      visit poll_path(poll.id)
    end

    it "marks the step at once and only that one" do
      within(box) { click_button "1" }
      expect(page).to have_css("#{box} .js-question-answered")

      hold_requests
      within(box) { click_button "3" }

      expect(page).to have_css("#{box} .rating-scale-button--answered[aria-pressed=true]", exact_text: "3")
      expect(page).to have_css("#{box} .rating-scale-button--answered", count: 1)

      release_requests

      expect(page).to have_css("#{box} .js-question-answered .rating-scale-button--answered", exact_text: "3")
      expect(stored_answers).to eq ["3"]
    end
  end

  context "with points to give" do
    let(:votation_type) do
      VotationType.new(vote_type: :multiple_with_weight, max_votes: 5, max_votes_per_answer: 3)
    end

    before do
      option("Trees")
      option("Benches")
      visit poll_path(poll.id)
    end

    it "shows the points at once and takes them back when storing fails" do
      hold_requests

      within(box) { all(".dt-points").first.all(".dt-points--dot")[1].click }

      expect(page).to have_css("#{box} .dt-points.-on .dt-points--dot.-on[aria-pressed=true]", count: 2)

      fail_requests

      expect(page).to have_no_css("#{box} .dt-points--dot.-on")
      expect(page).to have_no_css("#{box} .dt-points.-on")
      expect(page).to have_css(".js-poll-state.-error")
      expect(Poll::Answer.where(question: question, author: user)).to be_empty
    end
  end
end
