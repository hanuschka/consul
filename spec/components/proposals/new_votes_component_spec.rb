require "rails_helper"

describe Proposals::NewVotesComponent, type: :component do
  let(:proposal) { create(:proposal) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
    allow_any_instance_of(Proposals::NewVotesComponent).to receive(:projekt_phase_feature?).and_return(true)
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(:not_logged_in)
  end

  it "offers SMS sign-in to signed-out visitors while the phase has SMS sign-in on" do
    ProjektPhaseSetting.find_or_initialize_by(projekt_phase: proposal.projekt_phase, key: "feature.general.sms_login")
                       .update!(value: "active")

    render_inline(Proposals::NewVotesComponent.new(proposal.reload))

    expect(page).to have_link(I18n.t("sms_sign_in.hint.link"),
                              href: "/users/sms_sign_in?projekt_phase_id=#{proposal.projekt_phase.id}")
  end

  it "marks the sign-in link of the note for the sign-in window and tells it the phase" do
    render_inline(Proposals::NewVotesComponent.new(proposal))

    expect(page).to have_css(
      "a.js-auth-window[href='/users/sign_in?projekt_phase_id=#{proposal.projekt_phase.id}']", visible: :all
    )
  end

  it "does not offer SMS sign-in while the phase has SMS sign-in off" do
    render_inline(Proposals::NewVotesComponent.new(proposal))

    expect(page).not_to have_link(I18n.t("sms_sign_in.hint.link"))
  end

  it "keeps the stacked look where it is not a card" do
    render_inline(Proposals::NewVotesComponent.new(proposal))

    expect(page).to have_css(".supports.text-center .votes")
    expect(page).not_to have_css(".supports.-counter")
  end

  it "offers a vote in favour and against as a rating on the detail page" do
    proposal = create(:proposal, projekt_phase: create(:proposal_phase))

    render_inline(Proposals::NewVotesComponent.new(proposal, counter: true))

    expect(page).to have_css(".supports.-counter.-rating button.dt-rate-button.js-support-button", count: 2)
    expect(page).to have_css("input[type='hidden'][name='counter'][value='true']", visible: :all, count: 2)
    expect(page).to have_css(".supports.-rating .participation-not-allowed[tabindex='-1']", visible: :all)
    expect(page).not_to have_css(".supports.text-center")
    expect(page).not_to have_css(".in-favor-against")
  end
end

describe Proposals::NewVotesComponent, "on a card", type: :component do
  let(:proposal) { create(:proposal, projekt_phase: create(:proposal_phase)) }
  let(:features) { { "resource.allow_voting" => true } }

  # The words of the support area are shared by all modules; only the two of the
  # button belong to the proposals.
  def text(key, **options)
    scope = key.in?(%w[support unsupport]) ? "custom.proposals.proposal" : "custom.shared.support"

    I18n.t("#{scope}.#{key}", **options)
  end

  def render_card(voted: false)
    render_inline(Proposals::NewVotesComponent.new(proposal, voted: voted, show_share_popup: true))
  end

  def render_detail(voted: false)
    render_inline(Proposals::NewVotesComponent.new(proposal, voted: voted, counter: true))
  end

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
    allow_any_instance_of(Proposals::NewVotesComponent).to receive(:projekt_phase_feature?) do |_, _, key|
      features.fetch(key, false)
    end
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
    proposal.update_column(:cached_votes_up, 12)
  end

  it "offers one button that carries the count" do
    render_card

    expect(page).to have_css(".supports.-counter:not(.-voted) form[data-remote='true']" \
                             "[action*='/vote'] button.dt-support-button.js-support-button", count: 1)
    expect(page).to have_css(".dt-support-button .dt-support-button--label i.fa-thumbs-up[aria-hidden='true']")
    expect(page).to have_css(".dt-support-button .dt-support-button--label", text: text("support"))
    expect(page).to have_css(".dt-support-button .dt-support-button--count[aria-hidden='true']", text: "12")
    expect(page).to have_css(".dt-support-button .dt-sr", text: text("supports_count", count: 12))
    expect(page).to have_css("input[type='hidden'][name='show_share_popup'][value='true']", visible: :all)
    expect(page).not_to have_css(".button-support")
    expect(page).not_to have_css(".dt-support-quorum")
    expect(page).not_to have_css(".dt-support-share")
  end

  it "uses the words the phase gives its button" do
    proposal.projekt_phase.update!(support_button_text: "Count me in")

    render_card

    expect(page).to have_css(".dt-support-button .dt-support-button--label", text: "Count me in")
  end

  it "shows the support as given and offers to withdraw it" do
    render_card(voted: true)

    expect(page).to have_css(".supports.-counter.-voted form[action*='/unvote'] button.dt-support-button.-voted")
    expect(page).to have_css(".dt-support-button--label.-state i.fa-check[aria-hidden='true']")
    expect(page).to have_css(".dt-support-button--label.-state", text: text("supported"))
    expect(page).to have_css(".dt-support-button--label.-undo[aria-hidden='true']", text: text("unsupport"))
    expect(page).to have_css(".dt-support-button .dt-sr", text: text("unsupport_title"))
    expect(page).to have_css(".dt-support-button--count", text: "12")
    expect(page).to have_css(".dt-support-row .dt-support-share button[aria-expanded='false']",
                             text: I18n.t("custom.proposals.vote_share.share_button"))
    expect(page).to have_css(".dt-support-share--panel[hidden] .ssb-icon", visible: :all, minimum: 5)
    expect(page).not_to have_css(".vote-share-popup-container")
  end

  it "carries what the script says and announces after the answer" do
    render_card(voted: true)

    live = text("supported_live", supports: text("supports_count", count: 12))

    expect(page).to have_css(".supports.-counter[data-support-live='#{live}']" \
                             "[data-support-error='#{text("support_failed")}']")

    render_card

    live = text("unsupported_live", supports: text("supports_count", count: 12))

    expect(page).to have_css(".supports.-counter[data-support-live='#{live}']")
  end

  describe "with a quorum" do
    let(:features) { { "resource.allow_voting" => true, "resource.quorum_for_proposals" => true } }

    before { allow(proposal).to receive(:custom_votes_needed_for_success).and_return(48) }

    it "says in words how far the support has come, above a bar" do
      render_card

      words = ActionController::Base.helpers.strip_tags(text("quorum_words_html", count: 12, needed: 48))

      expect(page).to have_css(".dt-support-quorum:not(.-reached) .dt-support-quorum--bar[role='progressbar']" \
                               "[aria-valuemin='0'][aria-valuemax='48'][aria-valuenow='12']" \
                               "[aria-label='#{text("quorum_label", count: 12, needed: 48)}']")
      expect(page).to have_css(".dt-support-quorum--fill.-started[style*='width: 25%']")
      expect(page).to have_css(".dt-support-quorum--words[aria-hidden='true']", text: words)
      expect(page).to have_css(".dt-support-quorum--words strong", text: "12")
      expect(page).not_to have_css(".dt-support-quorum--reached")
    end

    it "leaves the count to that line: none in the button, none below it" do
      render_card

      expect(page).to have_css(".dt-support-button .dt-support-button--label")
      expect(page).not_to have_css(".dt-support-button--count")
      expect(page).not_to have_css(".dt-support-total")
      expect(page).to have_css(".dt-support-button .dt-sr", text: text("supports_count", count: 12))
    end

    it "says in words and with a check that a quorum is reached" do
      proposal.update_column(:cached_votes_up, 60)

      render_card

      expect(page).to have_css(".dt-support-quorum.-reached .dt-support-quorum--bar[aria-valuenow='48']" \
                               "[aria-label='#{text("quorum_reached_label", count: 60, needed: 48)}']")
      expect(page).to have_css(".dt-support-quorum--fill[style*='width: 100%']")
      expect(page).to have_css(".dt-support-quorum--reached", text: text("quorum_reached"))
      expect(page).to have_css(".dt-support-quorum--reached i.fa-check[aria-hidden='true']")
      expect(page).to have_css(".dt-support-quorum--numbers", text: text("quorum_text", count: 60, needed: 48))
    end

    it "shows no start of the bar before the first support" do
      proposal.update_column(:cached_votes_up, 0)

      render_card

      expect(page).to have_css(".dt-support-quorum--fill[style*='width: 0%']")
      expect(page).not_to have_css(".dt-support-quorum--fill.-started")
    end
  end

  it "offers the same button on the detail page, where sharing stands below it" do
    render_detail(voted: true)

    expect(page).to have_css(".supports.-counter.-voted form[action*='/unvote'] button.dt-support-button.-voted")
    expect(page).to have_css("input[type='hidden'][name='counter'][value='true']", visible: :all)
    expect(page).not_to have_css("input[name='show_share_popup']", visible: :all)
    expect(page).not_to have_css(".dt-support-share")
  end

  describe "voted in favour and against" do
    let(:features) { { "resource.allow_voting" => true, "resource.enable_up_and_down_voting" => true } }

    def rating(key, **options)
      I18n.t("custom.shared.rating.#{key}", **options)
    end

    before { proposal.update_column(:cached_votes_down, 3) }

    it "offers two buttons of equal weight, each with its count" do
      render_card

      expect(page).to have_css(".supports.-counter.-rating .dt-support-row.-pair[role='group']" \
                               "[aria-label='#{rating("group")}']")
      expect(page).to have_css("form[data-remote='true'][action*='/vote'][action*='value=yes'] " \
                               "button.dt-rate-button.-agree.js-support-button[aria-pressed='false']" \
                               "[data-support-key='agree']")
      expect(page).to have_css("form[data-remote='true'][action*='/vote'][action*='value=no'] " \
                               "button.dt-rate-button.-disagree.js-support-button[aria-pressed='false']" \
                               "[data-support-key='disagree']")
      expect(page).to have_css(".dt-rate-button.-agree .dt-rate-button--count[aria-hidden='true']", text: "12")
      expect(page).to have_css(".dt-rate-button.-disagree .dt-rate-button--count[aria-hidden='true']", text: "3")
      expect(page).to have_css(".dt-rate-button.-disagree .dt-sr",
                               text: "#{I18n.t("votes.disagree")}. #{rating("disagree_count", count: 3)}.")
      expect(page).to have_css("input[type='hidden'][name='show_share_popup'][value='true']",
                               visible: :all, count: 2)
    end

    it "leaves out the look before the redesign, the one wide button and the way to share" do
      render_card

      expect(page).not_to have_css(".supports.text-center")
      expect(page).not_to have_css(".in-favor-against")
      expect(page).not_to have_css(".dt-support-button")
      expect(page).not_to have_css(".dt-support-share")
      expect(page).not_to have_css(".dt-support-quorum")
    end

    it "marks the side the visitor has taken" do
      user = create(:user)
      allow(vc_test_controller).to receive(:current_user).and_return(user)
      proposal.vote_by(voter: user, vote: "no")
      proposal.reload

      render_card

      expect(page).to have_css(".dt-rate-button.-disagree.-chosen[aria-pressed='true'] i.fas.fa-thumbs-down")
      expect(page).to have_css(".dt-rate-button.-agree:not(.-chosen)[aria-pressed='false'] i.far.fa-thumbs-up")
      expect(page).to have_css(".supports.-rating[data-support-live]")
    end

    it "keeps the look on the detail page" do
      render_detail

      expect(page).to have_css(".supports.-counter.-rating button.dt-rate-button", count: 2)
      expect(page).to have_css("input[type='hidden'][name='counter'][value='true']", visible: :all, count: 2)
      expect(page).not_to have_css("input[name='show_share_popup']", visible: :all)
    end

    it "keeps both buttons and the reason for whoever may not vote" do
      allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(:not_logged_in)

      render_card

      expect(page).to have_css(".supports.-rating button.dt-rate-button.js-support-button", count: 2)
      expect(page).to have_css(".supports.-rating .participation-not-allowed[tabindex='-1']", visible: :all)
    end

    it "shows the two counts alone where voting is switched off" do
      features["resource.allow_voting"] = false

      render_card

      expect(page).to have_css(".supports.-rating span.dt-rate-button.-static", count: 2)
      expect(page).to have_css("span.dt-rate-button.-agree .dt-rate-button--count", text: "12")
      expect(page).to have_css("span.dt-rate-button.-disagree .dt-sr", text: rating("disagree_count", count: 3))
      expect(page).not_to have_css("form")
      expect(page).not_to have_css("button")
    end
  end

  it "names the count and the reason for whoever may not support" do
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(:not_logged_in)

    render_card

    expect(page).to have_css(".supports.-counter .dt-support-total", text: text("supports_count", count: 12))
    expect(page).to have_css(".supports.-counter .participation-not-allowed[tabindex='-1']", visible: :all)
  end
end
