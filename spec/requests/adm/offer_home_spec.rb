require "rails_helper"

describe "Angebote home in /adm", type: :request do
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["offers.feature_name"] = nil
    Setting["adm.offers.notice_active"] = nil
  end

  def stat(label_key)
    controller.instance_variable_get(:@stats)
              .find { |entry| entry[:label] == I18n.t("adm.offers.home.stats.#{label_key}") }[:value]
  end

  it "shows the welcome page with the offers table loaded from the list" do
    login_as(admin)

    get adm_offers_root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("adm.offers.home.title", feature: I18n.t("custom.offers.index.title")))
    expect(response.body).to include(adm_offers_offers_list_path)
  end

  it "names the area after the module name" do
    Setting["offers.feature_name"] = "Angebotslandkarte"
    login_as(admin)

    get adm_offers_root_path

    expect(response.body).to include(I18n.t("adm.offers.home.title", feature: "Angebotslandkarte"))
  end

  it "shows the notice once it is switched on" do
    Setting["adm.offers.notice_message"] = "Bitte alle Sommerangebote bis Freitag prüfen"
    Setting["adm.offers.notice_active"] = true
    login_as(admin)

    get adm_offers_root_path

    expect(response.body).to include("Bitte alle Sommerangebote bis Freitag prüfen")
  end

  it "counts all, new, to be reviewed and visible offers" do
    create(:offer, review_status: :added)
    create(:offer, review_status: :changed)
    create(:offer, review_status: :checked, suspended_at: Time.current)
    old_offer = create(:offer, review_status: :checked)
    old_offer.update_column(:created_at, 2.weeks.ago)
    login_as(admin)

    get adm_offers_root_path

    expect(stat(:total)).to eq 4
    expect(stat(:new_this_week)).to eq 3
    expect(stat(:to_review)).to eq 2
    expect(stat(:visible)).to eq 3
  end

  it "lists the latest changes to offers" do
    offer = create(:offer, title: "Töpfern am Nachmittag")
    offer.update!(title: "Töpfern am Abend")
    login_as(admin)

    get adm_offers_root_path

    expect(response.body).to include("Töpfern am Nachmittag")
  end

  it "is open to an Angebote-Administrator, who appears in the team" do
    manager = create(:offer_manager)
    login_as(manager.user)

    get adm_offers_root_path

    expect(response).to have_http_status(:ok)
    expect(controller.instance_variable_get(:@team_members)).to eq [manager]
  end

  it "keeps the offers table on the list page" do
    create(:offer, title: "Lesecafé")
    login_as(admin)

    get adm_offers_offers_list_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Lesecafé")
  end

  it "turns away users without access" do
    login_as(create(:user))

    get adm_offers_root_path

    expect(response).to redirect_to(adm_root_path)
  end
end
