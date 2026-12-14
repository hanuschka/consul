require "rails_helper"

describe Proposals::ListItemComponent, type: :component do
  let(:proposal) { create(:proposal) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  it "shows the sentiment as a pill that carries the sentiment's colour" do
    sentiment = Sentiment.create!(projekt_phase: proposal.projekt_phase, name: "Idea", color: "#2e7d32")
    proposal.update_column(:sentiment_id, sentiment.id)

    render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

    expect(page).to have_css(".resource-item--header .resource-item--sentiment-pill[style*='#2e7d32']",
                             text: "Idea")
  end

  it "says below the name of the author when the proposal came in" do
    proposal.update_columns(published_at: Time.zone.local(2026, 12, 2, 10))

    render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

    expect(page).to have_css(".resource-item--author.-dated .resource-item--author-date",
                             text: I18n.t("custom.shared.author.submitted_on"))
    expect(page).to have_css(".resource-item--author-date time[datetime='2026-12-02']")
    expect(page).not_to have_css(".resource-item--date")
  end

  it "renders no header for a proposal without sentiment" do
    render_inline(Proposals::ListItemComponent.new(proposal: proposal))

    expect(page).to have_css(".resource-item.proposal-list-item")
    expect(page).not_to have_css(".resource-item--header")
    expect(page).not_to have_css(".resource-item--sentiment-pill")
    expect(page).not_to have_css(".resource-item--follow")
  end

  describe "the way to follow" do
    before do
      allow(vc_test_controller).to receive(:current_user).and_return(create(:user))
      allow_any_instance_of(Proposals::ListItemComponent).to receive(:show_follow_icon?).and_return(true)
    end

    it "stands in the foot of the card, after the title and the support, and not in the header" do
      render_inline(Proposals::ListItemComponent.new(proposal: proposal))

      expect(page).to have_css(".resource-item--body-and-author ~ .resource-item--footer > " \
                               ".resource-item--follow:last-child", count: 1)
      expect(page).not_to have_css(".resource-item--header")
    end

    it "is a link with a name of its own, its symbol is hidden from screen readers" do
      render_inline(Proposals::ListItemComponent.new(proposal: proposal))

      name = I18n.t("shared.follow_entity", entity: I18n.t("activerecord.models.proposal.one").downcase)
      expect(page).to have_css(".resource-item--follow a[aria-label='#{name}'][title='#{name}']")
      expect(page).to have_css(".resource-item--follow a i[aria-hidden='true']")
    end
  end

  it "names the topics in the text of the card and keeps them off the image" do
    proposal.projekt_phase.settings.find_or_initialize_by(key: "feature.form.labels").update!(value: "active")
    %w[Parks Paths Benches].each do |name|
      proposal.projekt_labels << ProjektLabel.create!(projekt_phase: proposal.projekt_phase, name: name,
                                                      icon: "tree")
    end

    render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

    expect(page).to have_css(".resource-item--body .resource-item--topics .resource-topic", count: 3)
    expect(page).to have_css(".resource-item--topics .resource-topic.-more", text: "+1")
    expect(page).not_to have_css(".resource-item--image-overlay-item")
  end

  it "keeps the row of topics away from a proposal without topics" do
    render_inline(Proposals::ListItemComponent.new(proposal: proposal))

    expect(page).not_to have_css(".resource-item--topics")
  end

  describe "the support in the foot of the card" do
    def phase_setting(key, value)
      proposal.projekt_phase.settings.find_or_initialize_by(key: key).update!(value: value)
    end

    before do
      allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
    end

    it "leaves no empty foot behind where the phase offers no support" do
      phase_setting("feature.resource.allow_voting", "")
      phase_setting(Proposal::VOTES_FOR_SUCCESS_KEY, "0")

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(proposal).to be_successful
      expect(page).to have_css(".resource-item.proposal-list-item .resource-item--author")
      expect(page).not_to have_css(".resource-item--footer")
      expect(page).not_to have_css(".supports-container", visible: :all)
    end

    it "offers the support where the phase allows it" do
      phase_setting("feature.resource.allow_voting", "active")

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(page).to have_css(".resource-item--footer-section #proposal_#{proposal.id}_votes" \
                               ".supports-container .supports.-counter button.dt-support-button", count: 1)
    end

    it "keeps the count and the note of an archived proposal" do
      phase_setting("feature.resource.allow_voting", "")
      proposal.update_columns(created_at: (Setting["months_to_archive_proposals"].to_i + 1).months.ago)

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(page).to have_css(".resource-item--footer-section #proposal_#{proposal.id}_votes" \
                               ".supports-container", text: I18n.t("proposals.proposal.archived"))
    end
  end

  describe "image area" do
    let(:map_location) { create(:map_location, mappable: proposal) }

    def attach_map
      map_location.card_image.attach(io: File.open(file_fixture("clippy.jpg")), filename: "map.jpg",
                                     content_type: "image/jpeg",
                                     metadata: {
                                       attribution: "© OpenStreetMap contributors",
                                       attribution_html: '© <a href="https://www.openstreetmap.org/copyright" ' \
                                                         'onclick="alert(1)">OpenStreetMap</a> contributors'
                                     })
    end

    before do
      proposal.projekt_phase.settings.find_or_initialize_by(key: "feature.form.allow_attached_image")
              .update!(value: "active")
    end

    it "shows the map with the place when the proposal has no photo" do
      attach_map

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(page).to have_css(".resource-image.-map img.resource-image--main" \
                               "[alt='Map section showing the place of the contribution']")
      expect(page).to have_css(".resource-image.-map .map-marker.resource-image--map-pin" \
                               "[aria-hidden='true'] .map-icon.icon-circle:not([style])", visible: :all)
      expect(page).not_to have_css(".image-credit-label")
      expect(page).to have_css("li.resource-item[data-map-credit='© OpenStreetMap contributors']" \
                               "[data-map-credit-label='Map sections:']")
      expect(page.find("li.resource-item")["data-map-credit-html"])
        .to eq '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
      expect(page).not_to have_css(".resource-image--missing-image-placeholder")
      expect(page).not_to have_css(".resource-image--map-toggle", visible: :all)
    end

    it "draws the marker in the colour of the sentiment and with the symbol of the label" do
      attach_map
      sentiment = Sentiment.create!(projekt_phase: proposal.projekt_phase, name: "Idea", color: "#2e7d32")
      proposal.update_column(:sentiment_id, sentiment.id)
      proposal.projekt_labels << ProjektLabel.create!(projekt_phase: proposal.projekt_phase, name: "Parks",
                                                      icon: "tree")

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(page).to have_css(".resource-image--map-pin .map-icon.icon-tree[style*='#2e7d32']",
                               visible: :all)
    end

    it "draws the marker of several labels with the tags symbol" do
      attach_map
      %w[tree bicycle].each do |icon|
        proposal.projekt_labels << ProjektLabel.create!(projekt_phase: proposal.projekt_phase, name: icon,
                                                        icon: icon)
      end

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(page).to have_css(".resource-image--map-pin .map-icon.icon-tags", visible: :all)
    end

    describe "with a photo" do
      before do
        image = proposal.build_image(user: proposal.author)
        image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
        image.credits = "Photo: Jane Doe"
        image.save!(validate: false)
      end

      it "keeps the map behind the photo and offers it through the map button" do
        attach_map

        render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

        expect(page).to have_css(".resource-image.-with-map img.resource-image--main")
        expect(page).not_to have_css(".resource-image.-map")
        expect(page).to have_css(".resource-image--map-layer " \
                                 "img.resource-image--map-image[data-src]:not([src])", visible: :all)
        expect(page).to have_css(".resource-image--map-layer .map-marker.resource-image--map-pin",
                                 visible: :all)
        expect(page).to have_css(".resource-item--image-container > button.resource-image--map-toggle" \
                                 "[type='button'][aria-pressed='false']" \
                                 "[aria-label='Show the place on the map']")
        expect(page).to have_css(".image-credit-label", count: 1, text: "Photo: Jane Doe", visible: :all)
        expect(page).to have_css("li.resource-item[data-map-credit='© OpenStreetMap contributors']")
      end

      it "shows no map button for a proposal without a map" do
        map_location

        render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

        expect(page).to have_css(".resource-image img.resource-image--main")
        expect(page).not_to have_css(".resource-image.-with-map")
        expect(page).not_to have_css(".resource-image--map-toggle", visible: :all)
        expect(page).not_to have_css(".resource-image--map-layer", visible: :all)
      end
    end

    it "keeps the calm surface for a proposal without photo and without map" do
      map_location

      render_inline(Proposals::ListItemComponent.new(proposal: proposal.reload))

      expect(page).to have_css(".resource-image--missing-image-placeholder")
      expect(page).not_to have_css(".resource-image.-map")
    end
  end
end
