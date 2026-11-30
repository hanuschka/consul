require "rails_helper"

# The instance page /adm/mitmachbox, tab Übersicht: the running surveys of the
# whole organisation with their boxes and the answer trend, read from the
# platform. Administrators only; without a configured Mitmachbox the page says
# so and the menu leaves it out.
describe "Adm Mitmachbox instance overview", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:box) do
    { "device_id" => 3, "serial" => "0042", "location" => "Rathaus", "total" => 40, "today" => 5,
      "last_synced_at" => "2026-11-30T08:15:00Z", "sync_state" => "ok", "battery_percent" => 76.4 }
  end
  let(:survey) do
    { "survey_id" => 7, "title" => "Neuer Marktplatz", "today" => 12, "last_7_days" => 1234,
      "total" => 300, "web_total" => 120, "boxes" => [box] }
  end
  let(:running) { { "time_zone" => "Europe/Berlin", "surveys" => [survey] } }
  let(:activity) do
    { "from" => "2026-11-17", "to" => "2026-11-30",
      "surveys" => [{ "survey_id" => 7, "counts" => (0..13).to_a },
                    { "survey_id" => 8, "counts" => [1] * 14 }],
      "total" => 999 }
  end
  let(:running_surveys) { instance_double(Mitmachbox::Resources::RunningSurveys, find: running) }
  let(:response_activity) { instance_double(Mitmachbox::Resources::ResponseActivity, find: activity) }
  let(:client) do
    instance_double(Mitmachbox::Client, running_surveys: running_surveys, response_activity: response_activity)
  end
  let(:configured) { true }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def page_body
    get adm_mitmachbox_path
    Capybara.string(response.body)
  end

  def t_page(key, **options)
    I18n.t("adm.mitmachbox_instance.#{key}", locale: :de, **options)
  end

  def menu_link(page)
    page.first("nav.adm-menu a[href='#{adm_mitmachbox_path}']", minimum: 0)
  end

  describe "rights" do
    it "renders for an administrator with a client acting as the admin" do
      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("h1", text: t_page("title"))
      expect(Mitmachbox::Client).to have_received(:new).with(acting_user: admin)
    end

    it "redirects a projekt manager like other admin-only pages and asks the platform nothing" do
      login_as(create(:projekt_manager).user)

      get adm_mitmachbox_path

      expect(response).to redirect_to(root_path)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "redirects a moderator" do
      login_as(create(:moderator).user)

      get adm_mitmachbox_path

      expect(response).to redirect_to(root_path)
    end

    it "shows the menu item to an administrator" do
      page = page_body

      expect(menu_link(page)&.text).to include(I18n.t("adm.menu.items.mitmachbox", locale: :de))
    end
  end

  describe "without a configured Mitmachbox" do
    let(:configured) { false }

    it "renders the hint with status 200, asks the platform nothing and hides the menu item" do
      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("not_connected"))
      expect(menu_link(page)).to be_nil
      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end

  describe "running surveys" do
    it "shows title, today, last 7 days, total and the online share" do
      page = page_body
      card = page.find(".mmb-instance-survey")

      expect(page).to have_css("h2", text: t_page("overview.running"))
      expect(card).to have_css("h3", text: "Neuer Marktplatz")
      expect(card).to have_css(".mmb-instance-stat", text: "#{t_page("overview.today")} 12", normalize_ws: true)
      expect(card).to have_css(".mmb-instance-stat", text: "#{t_page("overview.last_7_days")} 1.234", normalize_ws: true)
      expect(card).to have_css(".mmb-instance-stat", text: "#{t_page("overview.total")} 300", normalize_ws: true)
      expect(card).to have_css(".mmb-instance-stat", text: "#{t_page("overview.web")} 40 %", normalize_ws: true)
    end

    it "shows a box row with serial, location, today, last sync, sync state and battery" do
      row = page_body.find(".mmb-instance-survey tbody tr")

      expect(row.all("td").map { |cell| cell.text.squish }).to eq [
        "0042", "Rathaus", "5",
        "30.11.2026 09:15 #{t_page("overview.sync_states.ok")}", "76 %"
      ]
    end

    it "labels the box table columns" do
      headers = page_body.all(".mmb-instance-survey thead th").map(&:text).map(&:squish)

      expect(headers).to eq t_page("overview.box_columns").split(" · ")
    end

    it "reads an unknown sync state and missing values tolerantly" do
      box.merge!("sync_state" => "exploded", "last_synced_at" => nil, "battery_percent" => nil, "location" => nil)

      cells = page_body.all(".mmb-instance-survey tbody td").map { |cell| cell.text.squish }

      expect(cells).to eq ["0042", "–", "5", "– #{t_page("overview.sync_states.unknown")}", "–"]
    end

    it "names every sync state of the platform" do
      %w[ok late missed silent outside_window unknown].each do |state|
        expect(I18n.t("adm.mitmachbox_instance.overview.sync_states.#{state}", locale: :de, default: nil)).to be_present
        expect(I18n.t("adm.mitmachbox_instance.overview.sync_states.#{state}", locale: :en, default: nil)).to be_present
      end
    end

    it "shows a dash for the online share without answers" do
      survey.merge!("total" => 0, "web_total" => 0)

      expect(page_body).to have_css(".mmb-instance-stat", text: "#{t_page("overview.web")} –", normalize_ws: true)
    end

    it "says so when no survey runs" do
      running["surveys"] = []

      expect(page_body).to have_text(t_page("overview.none"))
    end

    it "escapes a title and a location from the platform" do
      survey["title"] = "<script>alert(1)</script>"
      box["location"] = "<b>Rathaus</b>"

      get adm_mitmachbox_path

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(response.body).not_to include("<b>Rathaus</b>")
    end

    it "shows unavailable with status 200 when the platform is down" do
      allow(running_surveys).to receive(:find).and_raise(Mitmachbox::ConnectionError, "down")

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("unavailable"))
      expect(page).to have_css(".mmb-instance-trend")
    end
  end

  describe "trend" do
    it "renders one bar per day with an accessible label" do
      page = page_body
      days = page.all(".mmb-instance-trend__day")

      expect(page).to have_css("h2", text: t_page("overview.trend"))
      expect(days.size).to eq 14
      expect(days.first.text.squish).to eq t_page("overview.trend_day", date: "17.11.2026", count: 1)
      expect(days.last.text.squish).to eq t_page("overview.trend_day", date: "30.11.2026", count: 14)
    end

    it "scales the bars to the busiest day" do
      bars = page_body.all(".mmb-instance-trend__bar")

      expect(bars.last[:style]).to include("height: 100%")
      expect(bars.first[:style]).to include("height: 7%")
    end

    it "reads a count that is an object or a list as 0 instead of failing" do
      activity["surveys"] = [{ "survey_id" => 7, "counts" => [{ "n" => 5 }, [3], "x", nil, 4] + [1] * 9 },
                             { "survey_id" => 8, "counts" => [2] * 14 }]

      page = page_body
      days = page.all(".mmb-instance-trend__day")

      expect(response).to have_http_status(:ok)
      expect(days.size).to eq 14
      expect(days[0].text.squish).to eq t_page("overview.trend_day", date: "17.11.2026", count: 2)
      expect(days[1].text.squish).to eq t_page("overview.trend_day", date: "18.11.2026", count: 2)
      expect(days[4].text.squish).to eq t_page("overview.trend_day", date: "21.11.2026", count: 6)
    end

    it "reads a count entry in the series itself that is not a list as no counts" do
      activity["surveys"] = [{ "survey_id" => 7, "counts" => { "a" => 1 } }, { "survey_id" => 8, "counts" => [1] * 14 }]

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page.all(".mmb-instance-trend__day").size).to eq 14
    end

    it "shows unavailable for the trend alone when its read fails" do
      allow(response_activity).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 500))

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("unavailable"))
      expect(page).to have_css("h3", text: "Neuer Marktplatz")
    end
  end

  describe "tabs" do
    it "marks Übersicht current and links Hinweise" do
      page = page_body

      expect(page).to have_css(".adm-tab.active", text: t_page("tabs.overview"))
      expect(page).to have_link(t_page("tabs.alerts"), href: adm_mitmachbox_alerts_path)
    end
  end
end
