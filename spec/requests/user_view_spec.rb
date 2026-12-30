require "rails_helper"

# The "Nutzeransicht" of the admin bar shows a page as a citizen sees it (Tobias, 05.12.2026).
# What only staff rights show carries js-studio-hide-on-preview; what a citizen sees in its place
# js-studio-show-on-preview.
describe "What the user view of the admin bar leaves out", type: :request do
  let(:admin) { create(:administrator).user }

  def page
    Nokogiri::HTML(response.body)
  end

  def hidden_in_user_view?(node)
    node.ancestors.any? { |parent| parent["class"].to_s.split.include?("js-studio-hide-on-preview") } ||
      node["class"].to_s.split.include?("js-studio-hide-on-preview")
  end

  describe "offers" do
    let(:offer) { create(:offer, title: "Lesecafé") }

    before do
      allow(Setting).to receive(:[]).and_call_original
      allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    end

    it "hides adding and editing where only the rights of the administrator allow them" do
      login_as(admin)

      get offers_path

      add = page.css("main a[href='#{new_offer_path}']")
      expect(add).not_to be_empty
      expect(add).to all(satisfy { |link| hidden_in_user_view?(link) })

      get offer_path(offer)

      own = page.at_css(".dt-detail-own")
      expect(own).to be_present
      expect(hidden_in_user_view?(own)).to be true
    end

    it "keeps adding and editing for an administrator who also is a provider" do
      provider = create(:offer_provider)
      Offer::ProviderUser.create!(offer_provider_id: provider.id, user_id: admin.id)
      offer.update!(provider_id: provider.id)
      login_as(admin)

      get offers_path

      expect(page.css("main a[href='#{new_offer_path}']")).to all(satisfy { |link| !hidden_in_user_view?(link) })

      get offer_path(offer)

      expect(hidden_in_user_view?(page.at_css(".dt-detail-own"))).to be false
    end
  end

  describe "the profile of another person" do
    let(:person) { create(:user, :verified, username: "Berta Beispiel") }

    before { login_as(admin) }

    it "shows the administrator the private activity, the user view the card a citizen sees" do
      person.update_columns(public_activity: false)

      get user_path(person)

      activity = page.at_css(".new-public-activity")
      private_text = I18n.t("users.show.private_activity")
      staff_part = activity.at_css(".js-studio-hide-on-preview")
      citizen_part = activity.at_css(".js-studio-show-on-preview")

      expect(staff_part).to be_present
      expect(staff_part.text).not_to include(private_text)
      expect(citizen_part.text.squish).to include(private_text)
    end

    it "shows public activity once, the same in both views" do
      person.update_columns(public_activity: true)

      get user_path(person)

      activity = page.at_css(".new-public-activity")
      expect(activity.css(".js-studio-hide-on-preview, .js-studio-show-on-preview")).to be_empty
    end

    it "hides the e-mail address in the user view" do
      get user_path(person)

      email = page.at_css(".users-profile-banner--contact .-email")
      expect(email.text).to include(person.email)
      expect(hidden_in_user_view?(email)).to be true
    end
  end

  describe "the overview of the projekts" do
    let!(:open_projekt) { create(:projekt, name: "Stadtpark für alle") }
    let!(:group_projekt) do
      create(:projekt, name: "Jugendbeirat intern").tap do |projekt|
        group = create(:individual_group, kind: "hard")
        projekt.individual_group_values << create(:individual_group_value, individual_group: group)
      end
    end

    before do
      create(:projekt, :deactivated, name: "Marktplatz im Entwurf")
      login_as(admin)
    end

    def listed_titles
      main = page.at_css("main")
      main.css("aside").remove

      [open_projekt, group_projekt].map { it.page.title }.select { main.text.include?(it) }
    end

    it "lists, counts and filters what a citizen gets while the user view stays on" do
      get projekts_path

      expect(listed_titles).to contain_exactly(open_projekt.page.title, group_projekt.page.title)
      expect(page.css("main a[href*='index_order_drafts']")).not_to be_empty

      cookies[CustomNewHelper::STUDIO_USER_VIEW_COOKIE] = "1"
      get projekts_path

      expect(page.at_css("body")["class"].split).to include("-preview-mode")
      expect(page.at_css(".js-user-view-button")["aria-checked"]).to eq "true"
      expect(listed_titles).to contain_exactly(open_projekt.page.title)
      expect(page.at_css(".list-toolbar--count").text).to eq I18n.t("custom.list_toolbar.count.projekts", count: 1)
      expect(page.css("main a[href*='index_order_drafts']")).to be_empty
    end
  end

  describe "the counts of the homepage" do
    before do
      create(:projekt, name: "Stadtpark für alle")
      create(:projekt, name: "Jugendbeirat intern").tap do |projekt|
        group = create(:individual_group, kind: "hard")
        projekt.individual_group_values << create(:individual_group_value, individual_group: group)
      end
      create(:projekt, :deactivated, name: "Marktplatz im Entwurf")
      allow(Setting).to receive(:[]).and_call_original
      allow(Setting).to receive(:[]).with("welcomepage.platform_activity").and_return("active")
      login_as(admin)
    end

    def projekts_count
      get root_path

      page.at_css("a.home-activity--row[href='#{projekts_path}'] .home-activity--count").text.strip
    end

    it "counts the projekts a citizen gets while the user view is on" do
      expect(projekts_count).to eq "2"

      cookies[CustomNewHelper::STUDIO_USER_VIEW_COOKIE] = "1"

      expect(projekts_count).to eq "1"
    end
  end

  describe "the account menu" do
    it "hides the links into the administration in the user view" do
      login_as(admin)

      get root_path

      links = page.css("a[href='#{adm_root_path}'], a[href='#{adm_projekts_root_path}']")
      expect(links).not_to be_empty
      expect(links).to all(satisfy { |link| hidden_in_user_view?(link) })
    end
  end

  describe "the page of a proposal" do
    let(:projekt_phase) do
      create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
        phase.projekt.update!(activated: true)
        phase.settings.find_or_initialize_by(key: "feature.resource.allow_voting").update!(value: "active")
      end
    end
    let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

    before { login_as(admin) }

    it "hides the card of the author from a projekt manager who did not write the proposal" do
      manager = create(:projekt_manager_assignment, :manage, projekt: projekt_phase.projekt).projekt_manager
      login_as(manager.user)

      get proposal_path(proposal)

      own = page.at_css(".dt-detail-own")
      expect(own).to be_present
      expect(hidden_in_user_view?(own)).to be true
    end

    it "keeps the card of the author for an administrator who wrote the proposal" do
      proposal.update!(author: admin)

      get proposal_path(proposal)

      expect(hidden_in_user_view?(page.at_css(".dt-detail-own"))).to be false
    end

    it "gives the support of an ended phase the note a citizen gets in the user view" do
      projekt_phase.update!(start_date: 1.week.ago, end_date: 1.day.ago)

      get proposal_path(proposal)

      note = page.at_css(".js-studio-show-on-preview .participation-not-allowed")
      expect(note).to be_present
      expect(note.text).to include(
        I18n.t("custom.projekt_phases.permission_problem.votes_component.shared.phase_expired")
      )
    end

    it "adds no note of the user view while the phase is open" do
      get proposal_path(proposal)

      expect(page.css(".js-studio-show-on-preview .participation-not-allowed")).to be_empty
    end
  end

  describe "the writing line of the comments" do
    let(:projekt_phase) do
      create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
        phase.projekt.update!(activated: true)
        phase.settings.find_or_initialize_by(key: "feature.resource.show_comments").update!(value: "active")
      end
    end
    let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

    before { login_as(admin) }

    def writing_line
      get proposal_path(proposal)

      page.at_css("#proposal-comments .dt-comments--write")
    end

    it "hides commenting as administrator or moderator in the user view" do
      roles = writing_line.at_css(".comment-form-actions--roles")

      expect(roles.at_css("input[name='comment[as_administrator]']")).to be_present
      expect(hidden_in_user_view?(roles)).to be true
    end

    it "shows the user view of an ended phase the note a citizen gets instead of the form" do
      projekt_phase.update!(start_date: 1.week.ago, end_date: 1.day.ago)

      line = writing_line
      note = line.at_css(".dt-comment-note.js-studio-show-on-preview")

      expect(hidden_in_user_view?(line.at_css("textarea[name='comment[body]']"))).to be true
      expect(note.text).to include(I18n.t("custom.projekt_phases.permission_problem.commenting.shared.phase_expired"))
    end
  end
end
