require "rails_helper"

# The start page of the Mitmachbox area /adm/mitmachbox: four figures, the
# running surveys of the whole organisation, their boxes and the answer trend,
# read from the platform, and every Mitmachbox phase of the instance.
# Administrators only; without a configured Mitmachbox the page says so and the
# icon rail leaves the area out.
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
  let(:alerts_page) { { "data" => [{ "id" => 1 }], "meta" => { "page" => 1, "per_page" => 1, "total_count" => 3, "total_pages" => 3 } } }
  let(:alerts) { instance_double(Mitmachbox::Resources::Alerts, list: alerts_page) }
  let(:summary) do
    { "next_return" => { "assignment_id" => 7, "serial" => "0042", "ends_at" => "2026-12-15T00:00:00+01:00",
                         "last_day" => "2026-12-14", "days_left" => 14 } }
  end
  let(:loan_summary) { instance_double(Mitmachbox::Resources::LoanSummary, find: summary) }
  let(:client) do
    instance_double(Mitmachbox::Client, running_surveys: running_surveys, response_activity: response_activity,
                                        alerts: alerts, loan_summary: loan_summary)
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

  def rail_link(page)
    page.first("nav.adm-icon-rail a[href='#{adm_mitmachbox_path}']", minimum: 0)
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

    it "is an area of its own in the icon rail, marked current on its pages" do
      link = rail_link(page_body)

      expect(link["aria-label"]).to eq "Mitmachbox"
      expect(link[:class]).to include("active")
    end

    it "shows the area in the icon rail and on the home page, but not in the main admin menu" do
      get adm_root_path
      page = Capybara.string(response.body)

      expect(rail_link(page)).to be_present
      expect(page).to have_css(".adm-module-bento a[href='#{adm_mitmachbox_path}']")
      expect(page.first("nav.adm-menu a[href='#{adm_mitmachbox_path}']", minimum: 0)).to be_nil
    end

    it "leaves the area out of the icon rail of a projekt manager" do
      login_as(create(:projekt_manager).user)

      get adm_projekts_root_path

      expect(rail_link(Capybara.string(response.body))).to be_nil
    end

    it "explains the page in the hint next to the title" do
      expect(page_body).to have_css(".adm-hint .adm-hint__text", text: t_page("intro"))
    end
  end

  describe "without a configured Mitmachbox" do
    let(:configured) { false }

    it "renders the hint with status 200, asks the platform nothing and hides the menu item" do
      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("not_connected"))
      expect(rail_link(page)).to be_nil
      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end

  describe "running surveys" do
    it "shows one table row per survey with title, today, last 7 days, total and the online share" do
      page = page_body
      row = page.find(".mmb-instance-surveys tbody tr.mmb-instance-survey")
      headers = page.all(".mmb-instance-surveys thead th").map { |cell| cell.text.squish }

      expect(page).to have_css("h2", text: t_page("overview.running"))
      expect(headers).to eq %w[survey today last_7_days total web].map { |key| t_page("overview.#{key}") }
      expect(row.find("th").text.squish).to eq "Neuer Marktplatz"
      expect(row.all("td").map { |cell| cell.text.squish }).to eq ["12", "1.234", "300", "40 %"]
    end

    it "lists the boxes of all running surveys in their own section, with the survey of each" do
      page = page_body
      row = page.find(".mmb-instance-boxes tbody tr")

      expect(page).to have_css("hr.kern-divider + section h2", text: t_page("overview.boxes"))
      expect(row.all("td").map { |cell| cell.text.squish }).to eq [
        "Neuer Marktplatz", "0042", "Rathaus", "5",
        "30.11.2026 09:15 #{t_page("overview.sync_states.ok")}", "76 %"
      ]
    end

    it "labels the box table columns" do
      headers = page_body.all(".mmb-instance-boxes thead th").map(&:text).map(&:squish)

      expect(headers).to eq t_page("overview.box_columns").split(" · ")
    end

    it "says so when no box counts for the running surveys" do
      survey["boxes"] = []

      page = page_body

      expect(page).to have_text(t_page("overview.no_boxes"))
      expect(page).not_to have_css(".mmb-instance-boxes")
    end

    it "reads an unknown sync state and missing values tolerantly" do
      box.merge!("sync_state" => "exploded", "last_synced_at" => nil, "battery_percent" => nil, "location" => nil)

      cells = page_body.all(".mmb-instance-boxes tbody td").map { |cell| cell.text.squish }

      expect(cells).to eq ["Neuer Marktplatz", "0042", "–", "5", "– #{t_page("overview.sync_states.unknown")}", "–"]
    end

    it "names every sync state of the platform" do
      %w[ok late missed silent outside_window unknown].each do |state|
        expect(I18n.t("adm.mitmachbox_instance.overview.sync_states.#{state}", locale: :de, default: nil)).to be_present
        expect(I18n.t("adm.mitmachbox_instance.overview.sync_states.#{state}", locale: :en, default: nil)).to be_present
      end
    end

    it "shows a dash for the online share without answers" do
      survey.merge!("total" => 0, "web_total" => 0)

      expect(page_body.all(".mmb-instance-surveys tbody td").last.text.squish).to eq "–"
    end

    it "says so when no survey runs" do
      running["surveys"] = []

      page = page_body

      expect(page).to have_text(t_page("overview.none"))
      expect(page).not_to have_css(".mmb-instance-boxes")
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
    it "names each day of the chart for screen readers" do
      page = page_body
      days = page.all(".mmb-instance-trend__day")

      expect(page).to have_css("h2", text: t_page("overview.trend"))
      expect(days.size).to eq 14
      expect(days.first.text.squish).to eq t_page("overview.trend_day", date: "17.11.2026", count: 1)
      expect(days.last.text.squish).to eq t_page("overview.trend_day", date: "30.11.2026", count: 14)
    end

    it "draws the days as the bar chart of the evaluation, in the backend blue" do
      chart = page_body.find(".mmb-instance-trend [data-controller='adm-charts'] [data-bar-chart]")
      labels = JSON.parse(chart["data-chart-labels"])
      values = JSON.parse(chart["data-chart-values"])

      expect(labels.size).to eq 14
      expect(labels.first).to eq "Di 17.11."
      expect(labels.last).to eq "Mo 30.11."
      expect(values.first).to eq 1
      expect(values.last).to eq 14
      expect(JSON.parse(chart["data-chart-colors"])).to eq "#1A3CA3"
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
      expect(page).to have_css(".mmb-instance-surveys th", text: "Neuer Marktplatz")
    end
  end

  describe "menu of the area" do
    it "lists the start page and the pages for the whole instance, the start page current" do
      page = page_body
      labels = page.all("nav.adm-menu > ul > li > a").map do |link|
        link.text.squish.delete_prefix(link.find(".material-symbols-outlined").text)
      end

      expect(labels.first(5)).to eq %w[overview alerts boxes dauertafel print_orders].map { |key| t_page("pages.#{key}") }
      expect(page).to have_css("nav.adm-menu li.active", text: t_page("pages.overview"))
      expect(page).to have_css("nav.adm-menu a[href='#{adm_mitmachbox_alerts_path}']", text: t_page("pages.alerts"))
      expect(page).not_to have_css(".adm-tab")
    end

    it "names the area in the header and explains it in the hint next to the title" do
      page = page_body

      expect(page).to have_css("h1", text: t_page("title"))
      expect(page).to have_css(".adm-hint .adm-hint__text", text: t_page("intro"))
    end
  end

  describe "figures" do
    def stats(page)
      page.all(".mmb-instance-stats .adm-stat-pill").map do |pill|
        "#{pill.find(".adm-stat-pill__value").text} #{pill.find(".adm-stat-pill__label").text}".squish
      end
    end

    it "shows answers today, boxes in use, open alerts and the next return" do
      expect(stats(page_body)).to eq [
        "12 #{t_page("overview.stats.answers_today")}",
        "1 #{t_page("overview.stats.boxes")}",
        "3 #{t_page("overview.stats.open_alerts")}",
        "14.12.2026 #{t_page("overview.stats.next_return_box", box: "0042")}"
      ]
      expect(alerts).to have_received(:list).with(page: 1, per_page: 1)
    end

    it "leads from open alerts to Hinweise and from the next return to Boxen & Leihe, the counts stay plain" do
      page = page_body
      links = page.all(".mmb-instance-stats a.adm-stat-pill").map { |pill| pill[:href] }

      expect(links).to eq [adm_mitmachbox_alerts_path, adm_mitmachbox_boxes_path]
      expect(page).to have_css(".mmb-instance-stats div.adm-stat-pill", count: 2)
      expect(page).to have_css(".mmb-instance-stats a.adm-stat-pill .adm-stat-pill__icon", text: "arrow_forward", count: 2)
    end

    it "says no return due when none is" do
      summary["next_return"] = nil

      expect(stats(page_body).last).to eq "keine Rückgabe fällig"
    end

    it "shows a dash for a figure whose read fails and keeps the others" do
      allow(alerts).to receive(:list).and_raise(Mitmachbox::ConnectionError, "down")
      allow(loan_summary).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 500))

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(stats(page)).to eq [
        "12 #{t_page("overview.stats.answers_today")}",
        "1 #{t_page("overview.stats.boxes")}",
        "– #{t_page("overview.stats.open_alerts")}",
        "– #{t_page("overview.stats.next_return")}"
      ]
    end

    it "shows a dash for open alerts when the platform sends no count" do
      alerts_page.delete("meta")

      expect(stats(page_body)[2]).to eq "– #{t_page("overview.stats.open_alerts")}"
    end
  end

  describe "all Mitmachbox phases" do
    def rows(page)
      page.all(".mmb-instance-phases tbody tr").map { |row| row.all("th, td").map { |cell| cell.text.squish } }
    end

    it "lists every Mitmachbox phase across projekts, running first, with projekt as link, period and state" do
      travel_to(Date.new(2026, 12, 2)) do
        finished = create(:mitmachbox_phase, active: true, start_date: Date.new(2026, 10, 1), end_date: Date.new(2026, 10, 31),
                                             projekt: create(:projekt, name: "Alter Markt"))
        running = create(:mitmachbox_phase, active: true, start_date: Date.new(2026, 11, 20), end_date: nil,
                                            phase_tab_name: "Marktfest", projekt: create(:projekt, name: "Neuer Marktplatz"))
        create(:mitmachbox_phase, active: true, start_date: Date.new(2027, 1, 10), end_date: Date.new(2027, 2, 10),
                                  projekt: create(:projekt, name: "Spielplatz"))
        create(:mitmachbox_phase, active: false, start_date: nil, end_date: nil, projekt: create(:projekt, name: "Radweg"))
        create(:proposal_phase, active: true)

        page = page_body
        states = "overview.phase_states"

        expect(page).to have_css("hr.kern-divider + section h2", text: t_page("overview.phases"))
        expect(rows(page)).to eq [
          ["Neuer Marktplatz Marktfest", "ab 20.11.2026", t_page("#{states}.running")],
          ["Spielplatz", "10.01.2027 bis 10.02.2027", t_page("#{states}.planned")],
          ["Radweg", "ohne Zeitraum", t_page("#{states}.inactive")],
          ["Alter Markt", "01.10.2026 bis 31.10.2026", t_page("#{states}.finished")]
        ]
        expect(page).to have_css(".mmb-instance-phases a.kern-link[href='#{mitmachbox_overview_adm_projekts_phase_path(running)}']",
                                 text: "Neuer Marktplatz")
        expect(page).to have_css(".mmb-instance-phases a.kern-link[href='#{mitmachbox_overview_adm_projekts_phase_path(finished)}']",
                                 text: "Alter Markt")
      end
    end

    it "links a running survey to the phase that carries it, in both tables, and leaves others plain" do
      phase = create(:mitmachbox_phase, mitmachbox_survey_id: "7")
      create(:mitmachbox_phase, mitmachbox_survey_id: "7")
      path = mitmachbox_overview_adm_projekts_phase_path(phase)

      page = page_body

      expect(page).to have_css("a.kern-link[href='#{path}']", text: "Neuer Marktplatz", minimum: 2)
    end

    it "shows the survey title without a link when no phase carries the survey" do
      create(:mitmachbox_phase, mitmachbox_survey_id: "99")

      page = page_body

      expect(page).to have_text("Neuer Marktplatz")
      expect(page).not_to have_css("a", text: "Neuer Marktplatz")
    end

    it "says so when the instance has no Mitmachbox phase" do
      page = page_body

      expect(page).to have_text(t_page("overview.no_phases"))
      expect(page).not_to have_css(".mmb-instance-phases")
    end
  end
end
