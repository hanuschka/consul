require "rails_helper"

# The card above the questions once a poll has ended: first what applies, then the way on.
describe "The card of an ended poll", type: :request do
  let(:poll) { create(:poll) }
  let(:results_later) { I18n.t("custom.polls.detail.ended.results_later") }

  before do
    poll.projekt_phase.update_columns(start_date: 10.days.ago, end_date: 2.days.ago)
    poll.update_columns(starts_at: 10.days.ago, ends_at: 2.days.ago)
  end

  def card_body
    get poll_path(poll)

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find(".dt-poll-access.-ended > .dt-poll-access--body")
  end

  it "says when the result comes right below the period, in the same text, and the way on last" do
    body = card_body

    expect(body).to have_css("h2.dt-poll-access--title + p.dt-poll-access--text + p.dt-poll-access--text",
                             exact_text: results_later)
    expect(body).to have_css("p.dt-poll-access--text + .dt-poll-access--actions:last-child a.button.hollow",
                             text: I18n.t("custom.polls.detail.projekt.link"))
    expect(body).not_to have_css(".dt-poll-access--other")
  end

  it "offers the result first and leaves the line about later out for who may see it" do
    login_as(create(:administrator).user)

    body = card_body

    expect(body).to have_css(".dt-poll-access--actions:last-child > a.button:first-child:not(.hollow)",
                             text: I18n.t("custom.polls.detail.ended.results"))
    expect(body).to have_css("p.dt-poll-access--text", count: 1)
    expect(body).not_to have_text(results_later)
  end
end
