require "rails_helper"

describe "The detail page of a proposal" do
  let(:author) { create(:user, username: "Anna Example") }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end
  let(:proposal) do
    create(:proposal, title: "A drinking fountain at the north gate", author: author,
                      projekt_phase: projekt_phase)
  end

  def feature(key)
    projekt_phase.settings.find_or_initialize_by(key: "feature.#{key}").update!(value: "active")
  end

  def detail_page
    get proposal_path(proposal)

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("main.dt-detail")
  end

  it "shows title, author and text on one sheet" do
    main = detail_page

    expect(main).to have_css("article.dt-detail-sheet h1.dt-detail-title",
                             text: "A drinking fountain at the north gate", count: 1)
    expect(main).to have_css(".dt-detail-sheet .dt-detail-author.-in-side .resource-item--author.-dated",
                             text: "Anna Example")
    expect(main).to have_css(".dt-detail-author .resource-item--author-date",
                             text: I18n.t("custom.shared.author.submitted_on"))
    expect(main).to have_css(".dt-detail-sheet .dt-detail-text")
  end

  it "names the project in the link back to it" do
    link = detail_page.find("a.back.dt-back-link", exact_text: I18n.t(
      "custom.user_resources.sheet.back_to_projekt", name: projekt_phase.projekt.name
    ))

    expect(link[:href]).to start_with(page_path(projekt_phase.projekt.page.slug))
    expect(link[:href]).to include("projekt_phase_id=#{projekt_phase.id}")
    expect(link).to have_css("span.icon-angle-left[aria-hidden='true']", visible: :all)
  end

  it "names the author on top of the card in the side column" do
    feature("resource.allow_voting")

    main = detail_page

    expect(main).to have_css(".sidebar .dt-detail-action > .dt-detail-who:first-child " \
                             ".resource-item--author.-dated", text: "Anna Example")
    expect(main).to have_css(".dt-detail-action > .dt-detail-who + .dt-detail-support")
  end

  it "names the author in the side column where nothing else is offered there" do
    expect(detail_page).to have_css(".sidebar .dt-detail-action > .dt-detail-who", count: 1)
  end

  it "closes the sheet with the map where the entry has a place" do
    feature("form.show_map")
    create(:map_location, mappable: proposal)

    main = detail_page

    expect(main).to have_css("article.dt-detail-sheet > .dt-detail-body + .dt-detail-place " \
                             "h2.dt-sr", text: I18n.t("custom.shared.detail.place"))
    expect(main).to have_css(".dt-detail-place .map_location", visible: :all)
    expect(main).to have_css(".map_location", count: 1, visible: :all)
  end

  it "leaves the buttons of the map within reach of the keyboard and names the larger view" do
    feature("form.show_map")
    create(:map_location, mappable: proposal)

    main = detail_page

    expect(main).to have_css(".dt-detail-place .map-accessibility-hidden:not([aria-hidden]) " \
                             ".map_location[role='group'][data-keyboard-controls='true']" \
                             "[data-expand-label='#{I18n.t("custom.map.expand")}']" \
                             "[data-collapse-label='#{I18n.t("custom.map.collapse")}']", visible: :all)
    expect(main).to have_css(".dt-detail-place p.dt-detail-place-label[aria-hidden='true']",
                             text: proposal.title, visible: :all)
  end

  describe "with a video" do
    before { proposal.update!(video_url: "https://www.youtube.com/watch?v=aqz-KE-bpKQ") }

    it "keeps the video in the text of the sheet and loads nothing before the consent" do
      Setting["extended_feature.gdpr.two_click_iframe_solution"] = "active"

      main = detail_page

      expect(main).to have_css(".dt-detail-sheet .dt-detail-text .dt-detail-video " \
                               ".dt-video.iframe-wrapper", count: 1)
      expect(main).to have_css(".dt-video-consent.js-iframe-consent-explainer .dt-video-name",
                               text: I18n.t("custom.shared.external_video.from", provider: "YouTube"))
      expect(main).to have_css(".dt-video-consent .dt-video-text",
                               text: I18n.t("shared.two_click_iframes.explainer_text"))
      expect(main).to have_css(".dt-video-consent button[type='button'].js-iframe-consent-button",
                               text: I18n.t("custom.shared.external_video.load"))
      expect(main).to have_css(".dt-video-consent + iframe.external-video-player[src='']" \
                               "[data-src*='aqz-KE-bpKQ'][title]", visible: :all)
      expect(main).to have_no_css("iframe[src*='youtu']", visible: :all)
      expect(main).to have_css("iframe", count: 1, visible: :all)
    end

    it "shows the video right away where the instance asks for no consent" do
      Setting["extended_feature.gdpr.two_click_iframe_solution"] = ""

      main = detail_page

      expect(main).to have_css(".dt-detail-text .dt-video > iframe.external-video-player" \
                               "[src*='aqz-KE-bpKQ']", visible: :all)
      expect(main).to have_no_css(".dt-video-consent")
      expect(main).to have_no_css(".dt-video.iframe-wrapper")
    end

    it "has no video field where the phase shows the video as a link" do
      feature("resource.show_video_as_link")

      main = detail_page

      expect(main).to have_no_css(".dt-video", visible: :all)
      expect(main).to have_no_css("iframe", visible: :all)
    end
  end

  it "has no strip for a place where the entry has none" do
    feature("form.show_map")

    expect(detail_page).not_to have_css(".dt-detail-place")
  end

  it "has no author box of its own and leads to the comments with a chip instead of tabs" do
    feature("resource.show_comments")

    main = detail_page

    expect(main).not_to have_css(".sidebar-resource-author")
    expect(main).not_to have_css("#proposal-author")
    expect(main).not_to have_css(".custom-fixed-tabs")
    expect(main).to have_css(".dt-detail-sheet a.dt-detail-comments-chip[href='#comments']",
                             text: I18n.t("custom.shared.detail.comment_first"))
    expect(main).to have_css("#comments.jump-target[tabindex='-1'] .dt-comments")
  end

  it "offers the support with the button of the card" do
    feature("resource.allow_voting")

    main = detail_page

    expect(main).to have_css(".sidebar .dt-detail-action #proposal_#{proposal.id}_votes .supports.-counter")
    expect(main).not_to have_css(".dt-detail-action .dt-support-share")
  end

  it "offers a vote in favour and against as the rating of the card" do
    feature("resource.allow_voting")
    feature("resource.enable_up_and_down_voting")

    main = detail_page

    expect(main).to have_css(".dt-detail-action #proposal_#{proposal.id}_votes .supports.-counter.-rating " \
                             ".dt-rate-button", count: 2)
    expect(main).not_to have_css(".dt-detail-action .supports.text-center")
    expect(main).not_to have_css(".dt-detail-action .in-favor-against")
  end

  it "answers a vote against with the rating in its new state" do
    feature("resource.allow_voting")
    feature("resource.enable_up_and_down_voting")
    login_as(create(:user, :verified))

    post vote_proposal_path(proposal, value: "no"), params: { counter: "true" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("proposal_#{proposal.id}_votes")
    expect(response.body).to include("supports -counter -rating")
    expect(response.body).to include("dt-rate-button -disagree -chosen")
    expect(response.body).not_to include("in-favor-against")
    expect(proposal.reload.cached_votes_down).to eq 1
    expect(proposal.cached_votes_up).to eq 0
  end

  it "puts the answer to a vote into the lists of similar entries of the form as well" do
    feature("resource.allow_voting")
    login_as(create(:user, :verified))

    post vote_proposal_path(proposal, value: "yes"), params: { counter: "true" }, xhr: true

    holder = "proposal_#{proposal.id}_votes"

    expect(response).to have_http_status(:ok)
    expect(Proposals::NewVotesComponent.holders_selector(proposal)).to eq "##{holder}, [id$=_#{holder}]"
    # As it stands in the script: no quote, which the view would turn into an entity.
    expect(response.body).to include("$(\"##{holder}, [id\\$=_#{holder}]\").html(")
    expect(proposal.reload.cached_votes_up).to eq 1
  end

  it "puts sharing below the support, in the same card" do
    feature("resource.allow_voting")
    feature("resource.show_social_share_buttons")

    main = detail_page

    # Between the two stands who can take part, where the phase says so.
    expect(main).to have_css(".dt-detail-action > .dt-detail-support ~ .dt-detail-share .ssb-icon", minimum: 3)
    expect(main).to have_css(".dt-detail-share--title", text: I18n.t("proposals.show.share"))
  end

  it "offers the author what they may do with their entry" do
    login_as(author)

    main = detail_page

    expect(main).to have_css(".dt-detail-own .dt-detail-card--title", text: I18n.t("custom.shared.detail.own_entry"))
    # The edit page opens in the same tab: it leads back here when it is done.
    expect(main).to have_css(".dt-detail-own a.dt-detail-row:not([target])",
                             text: I18n.t("custom.shared.detail.edit"))
    expect(main).to have_css(".dt-detail-own li:last-child a.dt-detail-row.-danger",
                             text: I18n.t("custom.shared.detail.retire"))
  end

  it "gives the administration its actions as buttons of the detail page" do
    login_as(create(:administrator).user)

    main = detail_page

    expect(main).to have_css(".js-moderator-proposal-actions a.dt-detail-button", count: 2)
    expect(main).not_to have_css(".js-moderator-proposal-actions a.button")
  end

  it "shows nobody else those buttons" do
    login_as(create(:user))

    expect(detail_page).not_to have_css(".dt-detail-own")
  end

  it "marks the image with the sign of the full view" do
    proposal.image = Image.new(imageable: proposal, title: "A fountain", user: author,
                               credits: "Photo: City of Example",
                               attachment: fixture_file_upload("clippy.jpg"))
    proposal.save!

    main = detail_page

    expect(main).to have_css(".dt-detail-hero a.dt-detail-hero--link .image-maximize-button[aria-hidden='true'] i.fa-expand")
    expect(main).to have_css(".dt-detail-hero .image-credit-label", text: "Photo: City of Example")
  end

  it "lets the link to copy say that it copied" do
    feature("resource.allow_voting")
    feature("resource.show_social_share_buttons")

    main = detail_page
    copied = I18n.t("custom.accessibility.share-links.link-copied")

    expect(main).to have_css(".dt-detail-share .js-copy-data-url[data-copied-text='#{copied}']")
    expect(main).to have_css(".dt-detail-share .js-copy-data-url + .js-copy-data-url-status[role='status']",
                             visible: :all)
  end

  it "offers to follow with a button that shows where it stands" do
    feature("resource.show_follow_button_in_proposal_sidebar")
    user = create(:user)
    login_as(user)

    main = detail_page

    expect(main).to have_css(".sidebar .js-follow form.dt-follow-form[data-remote='true'] " \
                             "button.dt-follow-button", text: I18n.t("shared.follow"))
    expect(main).not_to have_css(".js-follow a.button")

    Follow.create!(user: user, followable: proposal)
    main = detail_page

    expect(main).to have_css(".js-follow button.dt-follow-button.-following .dt-follow-button--label.-state",
                             text: I18n.t("custom.shared.detail.following"))
    expect(main).to have_css(".js-follow button.-following .dt-follow-button--label.-undo[aria-hidden='true']",
                             text: I18n.t("shared.following"))
  end

  it "answers the click on follow with the button in its new state" do
    user = create(:user)
    login_as(user)

    post follows_path, params: { followable_id: proposal.id, followable_type: "Proposal" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(Follow.where(user: user, followable: proposal)).to exist
    expect(response.body).to include("dt-follow-button -following")
  end

  it "offers to report in a card with one heading and one button" do
    feature("resource.show_report_button_in_sidebar")
    login_as(create(:user))

    main = detail_page

    expect(main).to have_css(".sidebar .sidebar-card h2", text: I18n.t("custom.shared.show.report_title"), count: 1)
    expect(main).to have_css(".sidebar .js-detail-flag form[data-remote='true'] button.dt-detail-button",
                             text: I18n.t("shared.flag"))
    expect(main).not_to have_css(".sidebar .js-detail-flag h2")
    expect(main).not_to have_css(".sidebar .sidebar-divider")
  end

  it "says so where somebody has reported the entry and offers the way back" do
    feature("resource.show_report_button_in_sidebar")
    user = create(:user)
    Flag.flag(user, proposal)
    login_as(user)

    main = detail_page

    expect(main).to have_css(".js-detail-flag .dt-detail-flag--done#flagged_proposal_#{proposal.id}",
                             text: I18n.t("custom.shared.detail.flagged"))
    expect(main).to have_css(".js-detail-flag button.dt-detail-button.-quiet" \
                             "[aria-describedby='flagged_proposal_#{proposal.id}']", text: I18n.t("shared.unflag"))
  end

  it "swaps the block when somebody reports by script and sends a plain request back to the page" do
    user = create(:user)
    login_as(user)

    put flag_proposal_path(proposal), xhr: true

    expect(response).to have_http_status(:ok)
    expect(Flag.flagged?(user, proposal)).to be true
    expect(response.body).to include("js-detail-flag")
    expect(response.body).to include(I18n.t("custom.shared.detail.flagged"))

    put unflag_proposal_path(proposal), xhr: true

    expect(response).to have_http_status(:ok)
    expect(Flag.flagged?(user, proposal)).to be false
    expect(response.body).to include(flag_proposal_path(proposal))

    put flag_proposal_path(proposal)

    expect(response).to redirect_to(proposal_path(proposal))
  end
end
