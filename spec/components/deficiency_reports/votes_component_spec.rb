require "rails_helper"

describe DeficiencyReports::VotesComponent, type: :component do
  let(:report) { create(:deficiency_report) }
  let(:user) { create(:user) }

  def text(key, **options)
    I18n.t("custom.shared.rating.#{key}", **options)
  end

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(user)
    report.update_columns(cached_votes_up: 5, cached_votes_down: 2)
  end

  it "keeps its own look on the page of a report" do
    render_inline(described_class.new(report))

    expect(page).to have_css(".votes .in-favor-against")
    expect(page).not_to have_css(".supports.-counter")
  end

  describe "on a card" do
    def render_card
      render_inline(described_class.new(report, card: true))
    end

    it "offers two buttons of equal weight, each with its count" do
      render_card

      expect(page).to have_css("#rating_deficiency_report_#{report.id}.supports.-counter.-rating " \
                               ".dt-support-row.-pair[role='group'][aria-label='#{text("group")}']")
      expect(page).to have_css("form[data-remote='true'][action*='/vote'][action*='value=yes'] " \
                               "button.dt-rate-button.-agree.js-support-button[aria-pressed='false']" \
                               "[data-support-key='agree'] i.far.fa-thumbs-up[aria-hidden='true']")
      expect(page).to have_css("form[data-remote='true'][action*='/vote'][action*='value=no'] " \
                               "button.dt-rate-button.-disagree.js-support-button[aria-pressed='false']" \
                               "[data-support-key='disagree'] i.far.fa-thumbs-down[aria-hidden='true']")
      expect(page).to have_css(".dt-rate-button.-agree .dt-rate-button--count[aria-hidden='true']", text: "5")
      expect(page).to have_css(".dt-rate-button.-disagree .dt-rate-button--count[aria-hidden='true']", text: "2")
      expect(page).to have_css("input[type='hidden'][name='card'][value='true']", visible: :all, count: 2)
      expect(page).not_to have_css(".dt-rate-button.-chosen")
    end

    it "says for screen readers what each button does and how many took that side" do
      render_card

      expect(page).to have_css(".dt-rate-button.-agree .dt-sr",
                               text: "#{I18n.t("votes.agree")}. #{text("agree_count", count: 5)}.")
      expect(page).to have_css(".dt-rate-button.-disagree .dt-sr",
                               text: "#{I18n.t("votes.disagree")}. #{text("disagree_count", count: 2)}.")
    end

    it "leaves out the old thumbs, the percentages and the score" do
      render_card

      expect(page).not_to have_css(".in-favor-against")
      expect(page).not_to have_css(".total-votes")
      expect(page).not_to have_css(".percentage")
    end

    it "marks the side the visitor has taken" do
      report.vote_by(voter: user, vote: "no")

      render_inline(described_class.new(report.reload, card: true))

      live = text("disagree_live", agree: text("agree_count", count: report.cached_votes_up),
                                   disagree: text("disagree_count", count: report.cached_votes_down))

      expect(page).to have_css(".dt-rate-button.-disagree.-chosen[aria-pressed='true'] i.fas.fa-thumbs-down")
      expect(page).to have_css(".dt-rate-button.-agree:not(.-chosen)[aria-pressed='false'] i.far.fa-thumbs-up")
      expect(page).to have_css(".supports.-rating[data-support-live='#{live}']")
    end

    it "leads to the sign-in when nobody is signed in" do
      allow(vc_test_controller).to receive(:current_user).and_return(nil)

      render_card

      expect(page).to have_css("a.dt-rate-button[href='/users/sign_in']", count: 2)
      expect(page).to have_css("a.dt-rate-button.-agree .dt-rate-button--count", text: "5")
      expect(page).not_to have_css("form")
      expect(page).not_to have_css(".js-support-button")
    end
  end
end
